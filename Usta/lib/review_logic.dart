// Отзывы: проверка, подписи, сводка по оценкам. Чистая логика, тесты в test/review_logic_test.dart.

import 'l10n.dart';
import 'models.dart';

const maxReviewText = 1000;
const maxReplyText = 1000;

/// Пустой список — всё в порядке. Текст по желанию, оценка обязательна.
List<String> validateReview(int? rating, String text) => [
      if (rating == null || rating < 1 || rating > 5)
        t('Поставьте оценку: от 1 до 5 звёзд', 'Баа коюңуз: 1ден 5 жылдызга чейин'),
      if (text.trim().length > maxReviewText)
        t('Отзыв длиннее $maxReviewText знаков', 'Пикир $maxReviewText белгиден ашпасын'),
    ];

List<String> validateReply(String text) {
  final s = text.trim();
  return [
    if (s.isEmpty) t('Напишите ответ', 'Жооп жазыңыз'),
    if (s.length > maxReplyText) t('Ответ длиннее $maxReplyText знаков', 'Жооп $maxReplyText белгиден ашпасын'),
  ];
}

/// Подпись под звёздами, пока человек выбирает оценку.
Map<int, String> get ratingWords => {
      1: t('Плохо', 'Начар'),
      2: t('Так себе', 'Анча эмес'),
      3: t('Нормально', 'Орточо'),
      4: t('Хорошо', 'Жакшы'),
      5: t('Отлично', 'Мыкты')
    };

/// Сколько отзывов с каждой оценкой: [5→n, 4→n, …, 1→n] и средняя с одним знаком.
({List<int> counts, double? average}) reviewSummary(List<Review> reviews) {
  final counts = List<int>.filled(5, 0);
  for (final r in reviews) {
    if (r.rating >= 1 && r.rating <= 5) counts[5 - r.rating]++;
  }
  if (reviews.isEmpty) return (counts: counts, average: null);
  final avg = reviews.fold<int>(0, (s, r) => s + r.rating) / reviews.length;
  return (counts: counts, average: (avg * 10).round() / 10);
}

/// «1 отзыв», «3 отзыва», «5 отзывов».
String reviewsLabel(int n) {
  final n10 = n % 10, n100 = n % 100;
  final word = (n10 == 1 && n100 != 11)
      ? t('отзыв', 'пикир')
      : (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14))
          ? t('отзыва', 'пикир')
          : t('отзывов', 'пикир');
  return '$n $word';
}
