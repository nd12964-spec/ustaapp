import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:usta/backend.dart';
import 'package:usta/demo_backend.dart';
import 'package:usta/photo_logic.dart';
import 'package:usta/photos.dart';
import 'package:usta/models.dart';
import 'package:usta/order_logic.dart';

OrderDraft _ok() => OrderDraft(categoryId: 2, description: 'Течёт смеситель на кухне', districtId: 1);

void main() {
  group('проверка шагов', () {
    test('готовый заказ проходит', () {
      expect(validateOrderDraft(_ok()), isEmpty);
    });

    test('короткое описание и без категории', () {
      final d = _ok()
        ..description = '  кран   '
        ..categoryId = null;
      expect(validateOrderWhat(d), hasLength(2));
    });

    test('бюджет: точная сумма и вилка', () {
      final d = _ok()..budgetKind = BudgetKind.fixed;
      expect(validateOrderWhereBudget(d), ['Укажите бюджет']);
      d.budgetMin = 5000;
      expect(validateOrderWhereBudget(d), isEmpty);

      d
        ..budgetKind = BudgetKind.range
        ..budgetMax = 3000;
      expect(validateOrderWhereBudget(d), ['Бюджет «до» должен быть больше, чем «от»']);
      d.budgetMax = 8000;
      expect(validateOrderWhereBudget(d), isEmpty);
      d.budgetMax = maxBudget + 1;
      expect(validateOrderWhereBudget(d), ['Слишком большой бюджет']);
    });

    test('«предложите цену» не требует суммы и не отправляет старую', () {
      final d = _ok()
        ..budgetKind = BudgetKind.offer
        ..budgetMin = 100
        ..budgetMax = 50;
      expect(validateOrderWhereBudget(d), isEmpty);
      final j = d.toJson();
      expect(j['budget_min'], isNull);
      expect(j['budget_max'], isNull);
    });

    test('мастер-адресат уходит только при создании', () {
      final d = _ok()..targetExecutorId = 'm1';
      expect(d.toJson()['target_executor_id'], 'm1');
      d.id = 5;
      expect(d.toJson().containsKey('target_executor_id'), isFalse);
    });
  });

  test('подписи бюджета', () {
    expect(formatBudget(const Budget.fixed(5000)), '5 000 сом');
    expect(formatBudget(const Budget.range(1500, 120000)), '1 500–120 000 сом');
    expect(formatBudget(const Budget.offer()), 'Предложите цену');
    expect(formatSom(999), '999');
    expect(formatSom(1000000), '1 000 000');
  });

  test('когда создан', () {
    final now = DateTime(2026, 12, 6, 15, 0);
    expect(formatWhen(now.subtract(const Duration(seconds: 20)), now), 'только что');
    expect(formatWhen(now.subtract(const Duration(minutes: 15)), now), '15 мин назад');
    expect(formatWhen(DateTime(2026, 12, 6, 9, 30), now), '5 ч назад');
    expect(formatWhen(DateTime(2026, 12, 5, 23, 50), now), 'вчера');
    expect(formatWhen(DateTime(2026, 11, 28, 10), now), '28 ноя');
    expect(formatWhen(DateTime(2025, 3, 1, 10), now), '1 мар 2025');
  });

  group('демо-сервер заказов', () {
    test('создать, поправить, отменить; чужие и после удаления аккаунта не видны', () async {
      final b = DemoBackend();
      await expectLater(b.orders.save(_ok()), throwsA(isA<BackendFailure>()));
      await b.auth.verifyCode('+996555123456', '123456');

      final o = await b.orders.save(_ok()..isUrgent = true);
      expect(o.isOpen, isTrue);
      expect(o.isUrgent, isTrue);
      final edited = await b.orders.save(OrderDraft.from(o)..description = 'Течёт смеситель, нужен новый');
      expect(edited.id, o.id);
      expect((await b.orders.mine()).single.description, 'Течёт смеситель, нужен новый');

      await b.orders.cancel(o.id);
      await expectLater(b.orders.cancel(o.id), throwsA(isA<BackendFailure>()));
      await expectLater(b.orders.save(OrderDraft.from(edited)), throwsA(isA<BackendFailure>()));

      await b.auth.deleteAccount();
      await b.auth.verifyCode('+996555123456', '123456');
      expect(await b.orders.mine(), isEmpty);
    });

    test('не больше 10 открытых заказов', () async {
      final b = DemoBackend();
      await b.auth.verifyCode('+996555123456', '123456');
      for (var i = 0; i < 10; i++) {
        await b.orders.save(_ok());
      }
      await expectLater(b.orders.save(_ok()), throwsA(isA<BackendFailure>()));
    });

    test('фото заказа: порядок сохраняется, удалённое уходит с сервера, предел 6', () async {
      final b = DemoBackend();
      await b.auth.verifyCode('+996555123456', '123456');
      final o = await b.orders.save(_ok());
      PreparedPhoto photo(int n) => PreparedPhoto(Uint8List.fromList([n]), Uint8List.fromList([n]));

      final draft = PhotoDraft(const [], max: maxOrderPhotos)..add([for (var i = 1; i <= 8; i++) photo(i)]);
      expect(draft.photos.length, maxOrderPhotos);
      var progress = 0;
      await draft.sync(
        add: (p, after) => b.orders.addPhoto(o.id, p, after: after),
        remove: b.orders.removePhoto,
        onProgress: () => progress++,
      );
      expect(progress, maxOrderPhotos);
      expect(draft.hasChanges, isFalse);
      var saved = (await b.orders.mine()).single.photos;
      expect([for (final p in saved) p.bytes!.single], [1, 2, 3, 4, 5, 6]);

      final again = PhotoDraft(saved, max: maxOrderPhotos)..removeAt(0);
      await again.sync(add: (p, after) => b.orders.addPhoto(o.id, p, after: after), remove: b.orders.removePhoto);
      saved = (await b.orders.mine()).single.photos;
      expect([for (final p in saved) p.bytes!.single], [2, 3, 4, 5, 6]);
    });
  });
}
