import 'package:flutter_test/flutter_test.dart';
import 'package:usta/geo.dart';
import 'package:usta/backend.dart';
import 'package:usta/demo_backend.dart';
import 'package:usta/models.dart';
import 'package:usta/order_logic.dart';
import 'package:usta/profile_logic.dart';
import 'package:usta/response_logic.dart';
import 'package:usta/review_logic.dart';

Review _r(int rating) => Review(id: rating, orderId: 1, executorId: 'x', rating: rating, createdAt: DateTime(2026));

Future<void> _tick([int ms = 20]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('проверка и сводка', () {
    test('оценка обязательна, текст по желанию', () {
      expect(validateReview(null, ''), ['Поставьте оценку: от 1 до 5 звёзд']);
      expect(validateReview(6, ''), hasLength(1));
      expect(validateReview(5, ''), isEmpty);
      expect(validateReview(5, 'а' * (maxReviewText + 1)), ['Отзыв длиннее $maxReviewText знаков']);
      expect(validateReply('  '), ['Напишите ответ']);
      expect(validateReply('Спасибо'), isEmpty);
    });

    test('средняя и разбивка по звёздам', () {
      final s = reviewSummary([_r(5), _r(5), _r(4), _r(1)]);
      expect(s.average, 3.8);
      expect(s.counts, [2, 1, 0, 0, 1]);
      expect(reviewSummary(const []).average, isNull);
    });

    test('подписи', () {
      expect(reviewsLabel(1), '1 отзыв');
      expect(reviewsLabel(4), '4 отзыва');
      expect(reviewsLabel(11), '11 отзывов');
      expect(ratingWords[5], 'Отлично');
    });
  });

  group('демо', () {
    test('заказчик: отзыв только после закрытия, правка до ответа мастера', () async {
      final b = DemoBackend();
      b.orders.delay = Duration.zero;
      await b.auth.verifyCode('+996555123456', '123456');
      await b.auth.saveName(firstName: 'Айгуль', lastName: 'Сыдыкова', giveConsent: true);
      final o = await b.orders.save(OrderDraft(categoryId: 2, description: 'Течёт смеситель на кухне', districtId: 1));
      await _tick();
      final ex = (await b.orders.responses(o.id)).first.$2;
      await b.orders.select(o.id, ex.id);
      await expectLater(b.reviews.leave(o.id, 5, ''), throwsA(isA<BackendFailure>()));
      await b.orders.close(o.id);

      final r = await b.reviews.leave(o.id, 4, 'Хорошо');
      expect(r.author, 'Айгуль С.');
      final edited = await b.reviews.leave(o.id, 5, 'Отлично');
      expect(edited.id, r.id);
      expect((await b.orders.mine()).single.review?.rating, 5);
      expect((await b.reviews.forExecutor(ex.id)).first.text, 'Отлично');
      expect((await b.reviews.forExecutor(ex.id)).first.isMine, isTrue);

      await b.reviews.report(r.id, ReportReason.insult);
      expect(b.reviews.reported, contains(r.id));
    });

    test('мастер: заказчик закрыл и оценил, рейтинг пересчитан, ответ', () async {
      final b = DemoBackend();
      b.orders.delay = Duration.zero;
      await b.auth.verifyCode('+996555123456', '123456');
      await b.executors.saveMine(ExecutorDraft(categoryIds: {2}, area: const Area(cities: {1})));
      final id = (await b.responses.feed()).first.order.id;
      await b.responses.send(ResponseDraft(orderId: id, price: 1000, message: 'Могу сегодня'));
      await _tick(400);

      final reviews = await b.reviews.forExecutor('me');
      expect(reviews, hasLength(1));
      expect(reviews.single.rating, 5);
      final me = await b.executors.mine();
      expect(me?.rating, 5.0);
      expect(me?.reviewsCount, 1);
      expect((await b.notices.list()).any((n) => n.kind == NoticeKind.newReview), isTrue);

      final replied = await b.reviews.reply(reviews.single.id, 'Спасибо!');
      expect(replied.reply, 'Спасибо!');
      expect((await b.reviews.forExecutor('me')).single.reply, 'Спасибо!');
      await expectLater(b.reviews.reply(9201, 'чужой'), throwsA(isA<BackendFailure>()));
    });
  });
}
