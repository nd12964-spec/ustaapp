import 'package:flutter_test/flutter_test.dart';
import 'package:usta/geo.dart';
import 'package:usta/admin_logic.dart';
import 'package:usta/backend.dart';
import 'package:usta/demo_backend.dart';
import 'package:usta/models.dart';
import 'package:usta/order_logic.dart';
import 'package:usta/profile_logic.dart';

Future<void> _tick([int ms = 20]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  test('подписи', () {
    expect(reasonLabel('personal_data'), 'Личные данные: телефон, адрес');
    expect(reasonLabel('что-то'), 'что-то');
    expect(percent(2, 3), '67%');
    expect(percent(0, 0), '—');
    final r = AdminReport(
        targetKind: 'message',
        targetId: 1,
        count: 1,
        reasons: const [],
        status: 'new',
        lastAt: DateTime(2026),
        hasPhoto: true);
    expect(reportPreview(r), 'Фото без текста');
    expect(reportKindLabel(r), 'Сообщение в чате');
  });

  group('демо-админка', () {
    test('без входа и не админу нельзя', () async {
      final b = DemoBackend();
      await expectLater(b.admin.stats(), throwsA(isA<BackendFailure>()));
    });

    test('жалоба на отзыв: скрыть и заблокировать; блок убирает мастера из каталога', () async {
      final b = DemoBackend();
      b.orders.delay = Duration.zero;
      await b.auth.verifyCode('+996555123456', '123456');
      expect(b.auth.account!.isAdmin, isTrue);

      // Жалоба на чужой отзыв о мастере d1.
      final review = (await b.reviews.forExecutor('d1')).first;
      await b.reviews.report(review.id, ReportReason.insult);
      expect((await b.admin.stats())['reports_new'], 1);
      final reports = await b.admin.reports();
      expect(reports.single.reasons, ['insult']);
      await b.admin.resolve(reports.single, hide: true);
      expect((await b.reviews.forExecutor('d1')).any((r) => r.id == review.id), isFalse);
      expect(await b.admin.reports(), isEmpty);
      expect((await b.admin.reports(onlyNew: false)).single.status, 'accepted');

      await b.admin.setBlocked('d1', true);
      expect((await b.catalog.executors()).any((e) => e.id == 'd1'), isFalse);
      expect((await b.admin.users('Нурлан')).single.isBlocked, isTrue);
      await expectLater(b.admin.setBlocked('me', true), throwsA(isA<BackendFailure>()));
    });

    test('скрытый заказ пропадает из ленты; выключенная категория — из каталога', () async {
      final b = DemoBackend();
      b.orders.delay = Duration.zero;
      await b.auth.verifyCode('+996555123456', '123456');
      await b.executors.saveMine(ExecutorDraft(categoryIds: {2}, area: const Area(cities: {1})));
      final first = (await b.responses.feed()).first.order;
      await b.admin.setOrderHidden(first.id, true);
      expect((await b.responses.feed()).any((i) => i.order.id == first.id), isFalse);
      expect((await b.admin.orders(onlyHidden: true)).single.order.id, first.id);

      await b.admin.setCategoryActive(2, false);
      expect((await b.catalog.categories()).any((c) => c.id == 2), isFalse);
      expect((await b.admin.categories()).firstWhere((c) => c.id == 2).isActive, isFalse);

      final o = await b.orders.save(OrderDraft(categoryId: 1, description: 'Повесить люстру в зале', districtId: 1));
      await _tick();
      final s = await b.admin.stats();
      expect(s['orders_open'], greaterThan(0));
      expect(s['responses'], greaterThan(0));
      expect(o.id, isPositive);
    });
  });
}
