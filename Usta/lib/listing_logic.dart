// Объявления мастеров: черновик, проверка, поиск и порядок в выдаче.
// Чистая логика без экранов, тесты в test/listing_logic_test.dart.

import 'catalog_logic.dart';
import 'l10n.dart';
import 'geo.dart';
import 'models.dart';

const maxListings = 10;
const maxListingPhotos = 6;
const minListingTitle = 5;
const maxListingTitle = 80;
const maxListingDescription = 1000;
const maxListingPrice = 100000000;

/// Единицы цены, те же, что в анкете. Пустая — «за работу».
const priceUnits = ['', 'м²', 'м', 'м³', 'точка', 'шт', 'час', 'день']; // ru-only

/// Объявление в форме, пока его заполняют.
class ListingDraft {
  ListingDraft({
    this.id,
    this.categoryId,
    this.title = '',
    this.description = '',
    this.priceFrom,
    this.unit = '',
    this.isActive = true,
  });

  factory ListingDraft.from(Listing l) => ListingDraft(
        id: l.id,
        categoryId: l.categoryId,
        title: l.title,
        description: l.description,
        priceFrom: l.priceFrom,
        unit: l.unit,
        isActive: l.isActive,
      );

  /// null — новое объявление.
  int? id;
  int? categoryId;
  String title;
  String description;

  /// null — «цена договорная».
  int? priceFrom;
  String unit;
  bool isActive;

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'category_id': categoryId,
        'title': title.trim(),
        'description': description.trim(),
        'price_from': priceFrom,
        'unit': priceFrom == null ? '' : unit,
        'is_active': isActive,
      };
}

/// Пустой список — всё в порядке. [allowedCategories] — специальности из анкеты.
List<String> validateListingDraft(ListingDraft d, {required List<int> allowedCategories}) {
  final errors = <String>[];
  final cat = d.categoryId;
  if (cat == null || !allowedCategories.contains(cat)) errors.add(t('Выберите специальность', 'Адистикти тандаңыз'));
  final title = d.title.trim();
  if (title.length < minListingTitle) {
    errors.add(t('Название слишком короткое: хотя бы $minListingTitle букв',
        'Аталышы өтө кыска: жок дегенде $minListingTitle тамга'));
  } else if (title.length > maxListingTitle) {
    errors.add(t('Название длиннее $maxListingTitle знаков', 'Аталышы $maxListingTitle белгиден ашпасын'));
  }
  if (d.description.trim().length > maxListingDescription) {
    errors
        .add(t('Описание длиннее $maxListingDescription знаков', 'Сүрөттөмө $maxListingDescription белгиден ашпасын'));
  }
  final p = d.priceFrom;
  if (p != null && (p <= 0 || p > maxListingPrice)) errors.add(t('Проверьте цену', 'Бааны текшериңиз'));
  if (!priceUnits.contains(d.unit)) errors.add(t('Проверьте единицу цены', 'Баанын бирдигин текшериңиз'));
  return errors;
}

/// Порядок выдачи объявлений.
enum ListingSort {
  /// Сначала проверенные, потом по рейтингу, с фото выше, новые выше.
  best,

  /// Дешевле выше. Без цены — в конце.
  cheap,

  /// Новые выше.
  fresh,
}

Map<ListingSort, String> get listingSortLabels => {
      ListingSort.best: t('Сначала лучшие', 'Адегенде мыктылары'),
      ListingSort.cheap: t('Сначала дешевле', 'Адегенде арзандары'),
      ListingSort.fresh: t('Сначала новые', 'Адегенде жаңылары'),
    };

/// Объявление вместе с исполнителем: так его показывают в выдаче.
typedef ListingHit = ({Listing listing, Executor executor});

/// Отбирает и сортирует объявления. Фильтры те же, что у мастеров, плюс «цена до» и порядок.
///
/// В выдачу попадают только включённые объявления включённых исполнителей, и только
/// в специальностях, которые есть в анкете (убрал специальность — объявления по ней спрятались).
List<ListingHit> searchListings(
  List<Listing> listings,
  List<Executor> executors,
  CatalogFilter f, {
  required List<WorkCategory> categories,
  int? maxPrice,
  ListingSort sort = ListingSort.best,
  Set<String> favorites = const {},
}) {
  final byId = {for (final e in executors) e.id: e};
  final words = normalizeForSearch(f.query).split(' ').where((w) => w.isNotEmpty).toList();
  final catNames = {for (final c in categories) c.id: normalizeForSearch('${c.nameRu} ${c.nameKy}')};

  bool matches(Listing l, Executor e) {
    if (!l.isActive || !e.isActive) return false;
    if (!e.categoryIds.contains(l.categoryId)) return false;
    if (f.categoryId != null && l.categoryId != f.categoryId) return false;
    if (!areaMatches(Area.of(e), regionId: f.regionId, placeId: f.districtId)) return false;
    if (f.verifiedOnly && !e.isVerified) return false;
    if (f.favoritesOnly && !favorites.contains(e.id)) return false;
    final min = f.minRating;
    if (min != null && (e.rating == null || e.rating! < min)) return false;
    if (maxPrice != null && (l.priceFrom == null || l.priceFrom! > maxPrice)) return false;
    if (words.isNotEmpty) {
      final hay = normalizeForSearch([
        l.title,
        l.description,
        catNames[l.categoryId] ?? '',
        e.firstName,
        e.lastName,
      ].join(' '));
      if (!words.every(hay.contains)) return false;
    }
    return true;
  }

  final hits = <ListingHit>[
    for (final l in listings)
      if (byId[l.executorId] case final e? when matches(l, e)) (listing: l, executor: e),
  ];
  hits.sort((a, b) => compareListings(a, b, sort));
  return hits;
}

int _byBest(ListingHit a, ListingHit b) {
  final byExecutor = compareExecutorRank(a.executor, b.executor);
  if (byExecutor != 0) return byExecutor;
  final pa = a.listing.photos.isNotEmpty, pb = b.listing.photos.isNotEmpty;
  if (pa != pb) return pa ? -1 : 1;
  return b.listing.updatedAt.compareTo(a.listing.updatedAt);
}

int compareListings(ListingHit a, ListingHit b, ListingSort sort) {
  switch (sort) {
    case ListingSort.best:
      break;
    case ListingSort.cheap:
      final pa = a.listing.priceFrom, pb = b.listing.priceFrom;
      if (pa != pb) {
        if (pa == null) return 1;
        if (pb == null) return -1;
        return pa.compareTo(pb);
      }
    case ListingSort.fresh:
      final byDate = b.listing.createdAt.compareTo(a.listing.createdAt);
      if (byDate != 0) return byDate;
  }
  final best = _byBest(a, b);
  if (best != 0) return best;
  return a.listing.id.compareTo(b.listing.id);
}

/// «от 1 500 сом/шт» или «Цена договорная».
String formatListingPrice(Listing l) {
  final p = l.price;
  return p == null ? t('Цена договорная', 'Келишим баа') : formatPriceFrom(p);
}

/// «2 объявления».
String listingsCount(int n) {
  final n10 = n % 10, n100 = n % 100;
  final word = (n10 == 1 && n100 != 11)
      ? t('объявление', 'жарыя')
      : (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14))
          ? t('объявления', 'жарыя')
          : t('объявлений', 'жарыя');
  return '$n $word';
}
