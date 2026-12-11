import 'package:flutter_test/flutter_test.dart';
import 'package:usta/geo.dart';
import 'package:usta/demo_backend.dart';
import 'package:usta/models.dart';
import 'package:usta/order_logic.dart';
import 'package:usta/profile_logic.dart';
import 'package:usta/response_logic.dart';

Future<void> _tick([int ms = 20]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  test('заказчик: по уведомлению на каждый отклик, сигнал приходит сразу', () async {
    final b = DemoBackend();
    b.orders.delay = Duration.zero;
    var signals = 0;
    b.notices.watch('me', () => signals++);
    await b.auth.verifyCode('+996555123456', '123456');
    final o = await b.orders.save(OrderDraft(categoryId: 2, description: 'Течёт смеситель на кухне', districtId: 1));
    await _tick();

    final list = await b.notices.list();
    final responses = await b.orders.responses(o.id);
    expect(list, hasLength(responses.length));
    expect(list.every((n) => n.kind == NoticeKind.newResponse && n.orderId == o.id && !n.isRead), isTrue);
    expect(list.first.title, startsWith('Новый отклик: '));
    expect(list.first.isAboutMyOrder, isTrue);
    expect(signals, list.length);

    await b.notices.markRead(list.first.id);
    expect((await b.notices.list()).every((n) => n.isRead), isTrue);

    b.notices.watch(null, () => signals++); // вышел — сигналов больше нет
    b.notices.add(NoticeKind.newOrder, null, 'x', 'y');
    expect(signals, list.length);
  });

  test('мастер: «Вас выбрали»; после удаления аккаунта уведомлений нет', () async {
    final b = DemoBackend();
    b.orders.delay = Duration.zero;
    await b.auth.verifyCode('+996555123456', '123456');
    await b.executors.saveMine(ExecutorDraft(categoryIds: {2}, area: const Area(cities: {1})));
    final id = (await b.responses.feed()).first.order.id;
    await b.responses.send(ResponseDraft(orderId: id, price: 1000, message: 'Могу сегодня'));
    await _tick(400);

    final list = await b.notices.list();
    // Сначала «Вас выбрали», потом выдуманный заказчик закрывает заказ и оставляет отзыв.
    expect([for (final n in list.reversed) n.kind], [NoticeKind.selected, NoticeKind.newReview]);
    final n = list.last;
    expect(n.orderId, id);
    expect(n.isAboutMyOrder, isFalse);

    await b.auth.deleteAccount();
    expect(await b.notices.list(), isEmpty);
  });
}
