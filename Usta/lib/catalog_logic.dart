// Правила каталога: какие категории видны, кто попадает в выдачу и в каком порядке.
// Чистая логика без экранов, покрыта тестами в test/catalog_logic_test.dart.

import 'l10n.dart';
import 'geo.dart';
import 'models.dart';

/// Видимые категории: только те, где есть хотя бы один активный исполнитель.
/// Возвращает категорию и число исполнителей в ней, порядок как в справочнике.
List<(WorkCategory, int)> visibleCategories(List<WorkCategory> all, List<Executor> executors) {
  final counts = <int, int>{};
  for (final e in executors) {
    if (!e.isActive) continue;
    for (final id in e.categoryIds.toSet()) {
      counts[id] = (counts[id] ?? 0) + 1;
    }
  }
  return [
    for (final c in all)
      if ((counts[c.id] ?? 0) > 0) (c, counts[c.id]!),
  ];
}

class CatalogFilter {
  const CatalogFilter({
    this.categoryId,
    this.regionId,
    this.districtId,
    this.minRating,
    this.verifiedOnly = false,
    this.favoritesOnly = false,
    this.query = '',
  });

  final int? categoryId;

  /// Где искать: ничего — весь Кыргызстан; [regionId] — область; [districtId] — город.
  final int? regionId;
  final int? districtId;

  /// Например 4.5: только исполнители с оценкой не ниже. Без отзывов не проходят.
  final double? minRating;
  final bool verifiedOnly;
  final bool favoritesOnly;
  final String query;

  bool get hasExtraFilters => regionId != null || districtId != null || minRating != null || verifiedOnly;

  CatalogFilter copyWith({
    int? Function()? categoryId,
    int? Function()? regionId,
    int? Function()? districtId,
    double? Function()? minRating,
    bool? verifiedOnly,
    bool? favoritesOnly,
    String? query,
  }) {
    return CatalogFilter(
      categoryId: categoryId != null ? categoryId() : this.categoryId,
      regionId: regionId != null ? regionId() : this.regionId,
      districtId: districtId != null ? districtId() : this.districtId,
      minRating: minRating != null ? minRating() : this.minRating,
      verifiedOnly: verifiedOnly ?? this.verifiedOnly,
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
      query: query ?? this.query,
    );
  }
}

/// Приводит текст к виду для поиска: нижний регистр, ё → е, лишние пробелы убраны.
String normalizeForSearch(String s) =>
    s.toLowerCase().replaceAll('ё', 'е').replaceAll(RegExp(r'\s+'), ' ').trim(); // ru-only

/// Отбирает и сортирует исполнителей.
///
/// Порядок: сначала проверенные, внутри — по рейтингу (без отзывов в конце),
/// при равном рейтинге — у кого больше отзывов, потом по имени.
List<Executor> searchExecutors(
  List<Executor> executors,
  CatalogFilter f, {
  required List<WorkCategory> categories,
  Set<String> favorites = const {},
  List<Listing> listings = const [],
}) {
  final words = normalizeForSearch(f.query).split(' ').where((w) => w.isNotEmpty).toList();
  final catNames = {for (final c in categories) c.id: normalizeForSearch('${c.nameRu} ${c.nameKy}')};
  // Мастера находятся и по тексту своих включённых объявлений: «бойлер» найдёт того, кто их ставит.
  final listingText = <String, String>{};
  if (words.isNotEmpty) {
    for (final l in listings) {
      if (l.isActive) listingText[l.executorId] = '${listingText[l.executorId] ?? ''} ${l.title} ${l.description}';
    }
  }

  bool matches(Executor e) {
    if (!e.isActive) return false;
    if (f.categoryId != null && !e.categoryIds.contains(f.categoryId)) return false;
    if (!areaMatches(Area.of(e), regionId: f.regionId, placeId: f.districtId)) return false;
    if (f.verifiedOnly && !e.isVerified) return false;
    if (f.favoritesOnly && !favorites.contains(e.id)) return false;
    final min = f.minRating;
    if (min != null && (e.rating == null || e.rating! < min)) return false;
    if (words.isNotEmpty) {
      final hay = normalizeForSearch([
        e.firstName,
        e.lastName,
        e.about,
        for (final p in e.prices) p.title,
        for (final id in e.categoryIds) catNames[id] ?? '',
        listingText[e.id] ?? '',
      ].join(' '));
      if (!words.every(hay.contains)) return false;
    }
    return true;
  }

  final result = executors.where(matches).toList()..sort(compareExecutors);
  return result;
}

int compareExecutors(Executor a, Executor b) {
  final byRank = compareExecutorRank(a, b);
  if (byRank != 0) return byRank;
  return a.displayName.compareTo(b.displayName);
}

/// Кто выше в выдаче: проверенные, потом по рейтингу (без отзывов в конце), потом у кого больше отзывов.
/// 0 — равны. Тем же правилом упорядочены объявления.
int compareExecutorRank(Executor a, Executor b) {
  if (a.isVerified != b.isVerified) return a.isVerified ? -1 : 1;
  final ra = a.rating, rb = b.rating;
  if (ra != rb) {
    if (ra == null) return 1;
    if (rb == null) return -1;
    return rb.compareTo(ra);
  }
  return b.reviewsCount.compareTo(a.reviewsCount);
}

/// «от 700 сом/м²». Тысячи отделяются неразрывным пробелом, чтобы цена не разрывалась.
String formatPriceFrom(PriceFrom p) {
  final digits = p.amountSom.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(' ');
    buf.write(digits[i]);
  }
  final unit = p.unit.isEmpty ? '' : '/${unitLabel(p.unit)}';
  return t('от $buf сом$unit', '$buf сомдон$unit');
}

/// «5 лет опыта», «1 год опыта».
String formatExperience(int years) {
  final n10 = years % 10, n100 = years % 100;
  final word = (n10 == 1 && n100 != 11)
      ? t('год', 'жылдык')
      : (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14))
          ? t('года', 'жылдык')
          : t('лет', 'жылдык');
  return t('$years $word опыта', '$years $word тажрыйба');
}

/// Единица цены для показа. В базе она хранится по-русски («шт», «час»), здесь — на языке интерфейса.
String unitLabel(String unit) => switch (unit) {
      'точка' => t('точка', 'чекит'), // ru-only: слева значение из базы
      'шт' => t('шт', 'даана'), // ru-only
      'час' => t('час', 'саат'), // ru-only
      'день' => t('день', 'күн'), // ru-only
      _ => unit,
    };
