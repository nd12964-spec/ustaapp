import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:usta/backend.dart';
import 'package:usta/chat_logic.dart';
import 'package:usta/demo_backend.dart';
import 'package:usta/models.dart';
import 'package:usta/order_logic.dart';
import 'package:usta/photo_logic.dart';

ChatMessage _m(int id, DateTime at, {String from = 'a', String text = 'привет'}) =>
    ChatMessage(id: id, orderId: 1, senderId: from, text: text, createdAt: at);

Future<void> _tick([int ms = 20]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('логика', () {
    test('пустое сообщение нельзя, фото без текста можно', () {
      expect(validateMessage('  '), ['Напишите сообщение']);
      expect(validateMessage('', hasPhoto: true), isEmpty);
      expect(validateMessage('а' * (maxMessageText + 1)), hasLength(1));
    });

    test('дни и время', () {
      final now = DateTime(2026, 12, 7, 15);
      expect(formatDay(DateTime(2026, 12, 7, 9), now), 'Сегодня');
      expect(formatDay(DateTime(2026, 12, 6, 23), now), 'Вчера');
      expect(formatDay(DateTime(2026, 12, 1), now), '1 декабря');
      expect(formatDay(DateTime(2025, 3, 8), now), '8 марта 2025');
      expect(formatClock(DateTime(2026, 12, 7, 9, 5)), '09:05');
      final list = [_m(1, DateTime(2026, 12, 6, 23)), _m(2, DateTime(2026, 12, 7, 1)), _m(3, DateTime(2026, 12, 7, 2))];
      expect([for (var i = 0; i < 3; i++) startsNewDay(list, i)], [true, true, false]);
    });

    test('строка в списке чатов и значок', () {
      ChatSummary c(ChatMessage? last, int unread) => ChatSummary(
            orderId: 1,
            categoryId: 2,
            description: 'x',
            status: OrderStatus.assigned,
            iAmCustomer: true,
            otherName: 'Эрмек С.',
            sortAt: DateTime(2026),
            last: last,
            unread: unread,
          );
      expect(lastLine(c(null, 0), 'me'), 'Сообщений пока нет. Напишите первым');
      expect(lastLine(c(_m(1, DateTime(2026), from: 'me', text: 'Жду  вас'), 0), 'me'), 'Вы: Жду вас');
      expect(lastLine(c(_m(1, DateTime(2026), text: ''), 0), 'me'), 'Фото');
      expect(unreadChats([c(null, 0), c(null, 3), c(null, 1)]), 2);
    });
  });

  group('демо', () {
    Future<(DemoBackend, int)> assigned() async {
      final b = DemoBackend();
      b.orders.delay = Duration.zero;
      await b.auth.verifyCode('+996555123456', '123456');
      final o = await b.orders.save(OrderDraft(categoryId: 2, description: 'Течёт смеситель на кухне', districtId: 1));
      await _tick();
      expect(await b.chats.chats(), isEmpty); // до выбора чата нет
      await b.orders.select(o.id, (await b.orders.responses(o.id)).first.$2.id);
      return (b, o.id);
    }

    test('чат после выбора: отправка, фото, ответ, прочтение, уведомление', () async {
      final (b, id) = await assigned();
      final chats = await b.chats.chats();
      expect(chats.single.otherName, 'Эрмек С.');
      expect(chats.single.iAmCustomer, isTrue);

      await expectLater(b.chats.send(id, '  '), throwsA(isA<BackendFailure>()));
      await b.chats.send(id, 'Здравствуйте! Когда сможете?');
      await b.chats.send(id, '', photo: PreparedPhoto(Uint8List.fromList([1]), Uint8List.fromList([2])));
      await _tick();

      final msgs = await b.chats.messages(id);
      expect(msgs.where((m) => m.senderId == 'me'), hasLength(2));
      expect(msgs.where((m) => m.senderId == 'me').every((m) => m.readAt != null), isTrue);
      expect(msgs.last.senderId, isNot('me'));
      expect((await b.chats.chats()).single.unread, 2);
      expect((await b.notices.list()).where((n) => n.kind == NoticeKind.newMessage), isNotEmpty);

      await b.chats.markRead(id);
      expect((await b.chats.chats()).single.unread, 0);

      await expectLater(b.chats.report(msgs.first.id, ReportReason.spam), throwsA(isA<BackendFailure>()));
      await b.chats.report(msgs.last.id, ReportReason.spam);
      expect(b.chats.reported, contains(msgs.last.id));
    });

    test('открытый чат не шлёт уведомление; после отмены писать нельзя', () async {
      final (b, id) = await assigned();
      var changed = 0;
      b.chats.watch(id, () => changed++);
      await b.chats.send(id, 'Адрес: Центр, дом 5');
      await _tick();
      expect(changed, 1);
      expect((await b.notices.list()).where((n) => n.kind == NoticeKind.newMessage), isEmpty);

      await b.orders.cancel(id);
      expect((await b.chats.chats()).single.canWrite, isFalse);
      await expectLater(b.chats.send(id, 'ещё'), throwsA(isA<BackendFailure>()));
      expect(await b.chats.messages(id), hasLength(2));
    });
  });
}
