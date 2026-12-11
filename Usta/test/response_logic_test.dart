import 'package:flutter_test/flutter_test.dart';
import 'package:usta/geo.dart';
import 'package:usta/backend.dart';
import 'package:usta/demo_backend.dart';
import 'package:usta/models.dart';
import 'package:usta/order_logic.dart';
import 'package:usta/profile_logic.dart';
import 'package:usta/response_logic.dart';

Order _order(
  int id, {
  OrderStatus status = OrderStatus.open,
  String? selected,
  DateTime? selectedAt,
  int district = 1,
  bool urgent = false,
  bool direct = false,
  int minutesAgo = 0,
}) =>
    Order(
      id: id,
      customerId: 'c',
      categoryId: 2,
      description: 'Заказ номер $id',
      districtId: district,
      budget: const Budget.offer(),
      isUrgent: urgent,
      isDirect: direct,
      status: status,
      selectedExecutorId: selected,
      selectedAt: selectedAt,
      createdAt: DateTime(2026, 12, 8, 12).subtract(Duration(minutes: minutesAgo)),
    );

const _me = Executor(
  id: 'me',
  firstName: 'Я',
  lastName: '',
  kind: ExecutorKind.master,
  categoryIds: [2],
  districtIds: [1, 2],
);

/// Дать выдуманным людям в демо время ответить.
Future<void> _tick([int ms = 20]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('отклик', () {
    test('цена и сообщение обязательны', () {
      expect(validateResponse(ResponseDraft(orderId: 1)), ['Укажите цену', 'Напишите пару слов заказчику']);
      expect(validateResponse(ResponseDraft(orderId: 1, price: 1500, message: 'Сделаю завтра')), isEmpty);
      expect(
        validateResponse(ResponseDraft(orderId: 1, price: maxBudget + 1, message: 'а' * (maxResponseMessage + 1))),
        ['Слишком большая цена', 'Сообщение длиннее $maxResponseMessage знаков'],
      );
    });
  });

  group('лента мастера', () {
    final items = <FeedItem>[
      (order: _order(1, district: 1, minutesAgo: 30), mine: null),
      (order: _order(2, district: 9, urgent: true, minutesAgo: 10), mine: null),
      (order: _order(3, district: 9, direct: true, minutesAgo: 60), mine: null),
    ];

    test('прямые заказы сверху, остальные новые выше', () {
      expect([for (final i in filterFeed(items, _me)) i.order.id], [3, 2, 1]);
    });

    test('мои районы: прямой заказ остаётся; срочные', () {
      expect([for (final i in filterFeed(items, _me, myDistricts: true)) i.order.id], [3, 1]);
      expect([for (final i in filterFeed(items, _me, urgentOnly: true)) i.order.id], [2]);
    });
  });

  group('статусы', () {
    test('что стало с откликом', () {
      expect(responseState(_order(1), 'me'), ResponseState.waiting);
      expect(responseState(_order(1, status: OrderStatus.assigned, selected: 'me'), 'me'), ResponseState.chosen);
      expect(responseState(_order(1, status: OrderStatus.assigned, selected: 'x'), 'me'), ResponseState.other);
      expect(responseState(_order(1, status: OrderStatus.closed, selected: 'me'), 'me'), ResponseState.done);
      expect(responseState(_order(1, status: OrderStatus.cancelled), 'me'), ResponseState.cancelled);
    });

    test('напоминание «Работа выполнена?» через 3 дня после выбора', () {
      final now = DateTime(2026, 12, 10);
      final o =
          _order(1, status: OrderStatus.assigned, selected: 'x', selectedAt: now.subtract(const Duration(days: 2)));
      expect(needsCloseReminder(o, now), isFalse);
      expect(needsCloseReminder(o, now.add(const Duration(days: 1))), isTrue);
      expect(needsCloseReminder(_order(1), now), isFalse);
    });
  });

  group('подписи и номера', () {
    test('число откликов', () {
      expect(responsesLabel(1), '1 отклик');
      expect(responsesLabel(3), '3 отклика');
      expect(responsesLabel(5), '5 откликов');
      expect(responsesLabel(12), '12 откликов');
      expect(responsesLabel(21), '21 отклик');
    });

    test('номер, звонок и WhatsApp', () {
      expect(normalizeContactPhone('996555123456'), '+996555123456');
      expect(formatPhone('+996555123456'), '+996 555 123 456');
      expect(callUri('+996555123456').toString(), 'tel:+996555123456');
      expect(whatsappUri('+996 555 123 456').toString(), 'https://wa.me/996555123456');
      expect(whatsappUri('+996555123456', text: 'Здравствуйте').queryParameters['text'], 'Здравствуйте');
      expect(const Contact(firstName: 'Эрмек', lastName: 'Садыков', phone: '').name, 'Эрмек С.');
      expect(const Contact(firstName: 'Бакыт', lastName: '', phone: '').name, 'Бакыт');
    });
  });

  group('демо: вся петля', () {
    test('заказчик: отклики приходят, выбор, номер мастера, закрытие', () async {
      final b = DemoBackend();
      b.orders.delay = Duration.zero;
      await b.auth.verifyCode('+996555123456', '123456');
      final o = await b.orders.save(OrderDraft(categoryId: 2, description: 'Течёт смеситель на кухне', districtId: 1));
      await expectLater(b.orders.contact(o.id), throwsA(isA<BackendFailure>()));
      await _tick();

      final rs = await b.orders.responses(o.id);
      expect(rs, isNotEmpty);
      expect((await b.orders.mine()).single.responsesCount, rs.length);

      await expectLater(b.orders.close(o.id), throwsA(isA<BackendFailure>()));
      final chosen = rs.first.$2;
      final assigned = await b.orders.select(o.id, chosen.id);
      expect(assigned.status, OrderStatus.assigned);
      expect(assigned.selectedExecutorId, chosen.id);
      await expectLater(b.orders.select(o.id, rs.last.$2.id), throwsA(isA<BackendFailure>()));

      final c = await b.orders.contact(o.id);
      expect(c.firstName, chosen.firstName);
      expect(c.phone, startsWith('+996'));

      expect((await b.orders.close(o.id)).status, OrderStatus.closed);
      await expectLater(b.orders.cancel(o.id), throwsA(isA<BackendFailure>()));
    });

    test('мастер: лента, отклик, правка, выбор, номер заказчика', () async {
      final b = DemoBackend();
      b.orders.delay = const Duration(seconds: 1);
      await b.auth.verifyCode('+996555123456', '123456');
      expect(await b.responses.feed(), isEmpty); // без анкеты ленты нет
      await b.executors.saveMine(ExecutorDraft(categoryIds: {2}, area: const Area(cities: {1})));

      final feed = await b.responses.feed();
      expect(feed, isNotEmpty);
      expect(feed.every((i) => i.order.categoryId == 2), isTrue);
      final target = feed.first.order;

      await expectLater(b.responses.send(ResponseDraft(orderId: target.id)), throwsA(isA<BackendFailure>()));
      await b.responses.send(ResponseDraft(orderId: target.id, price: 1500, message: 'Сделаю завтра'));
      await b.responses.send(ResponseDraft(orderId: target.id, price: 1400, message: 'Сделаю сегодня'));
      final mine = await b.responses.mine();
      expect(mine, hasLength(1));
      expect(mine.single.$1.price, 1400);

      await _tick(1100); // выдуманный заказчик выбирает
      final after = (await b.responses.mine()).single.$2;
      expect(responseState(after, 'me'), ResponseState.chosen);
      expect((await b.orders.contact(target.id)).phone, startsWith('+996'));
      await expectLater(b.responses.withdraw(target.id), throwsA(isA<BackendFailure>()));
      expect((await b.responses.feed()).any((i) => i.order.id == target.id), isFalse);
    });

    test('мастер: отозвать отклик; на свой заказ откликнуться нельзя', () async {
      final b = DemoBackend();
      b.orders.delay = const Duration(hours: 1); // заказчик не успеет выбрать
      await b.auth.verifyCode('+996555123456', '123456');
      await b.executors.saveMine(ExecutorDraft(categoryIds: {2}, area: const Area(cities: {1})));
      final id = (await b.responses.feed()).first.order.id;
      await b.responses.send(ResponseDraft(orderId: id, price: 900, message: 'Могу сегодня'));
      await b.responses.withdraw(id);
      expect(await b.responses.mine(), isEmpty);

      final own = await b.orders.save(OrderDraft(categoryId: 2, description: 'Мой собственный заказ', districtId: 1));
      expect((await b.responses.feed()).any((i) => i.order.id == own.id), isFalse);
      await expectLater(
        b.responses.send(ResponseDraft(orderId: own.id, price: 100, message: 'Сам себе')),
        throwsA(isA<BackendFailure>()),
      );
    });
  });
}
