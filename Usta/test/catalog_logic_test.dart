import 'package:flutter_test/flutter_test.dart';
import 'package:usta/catalog_logic.dart';
import 'package:usta/demo_data.dart';
import 'package:usta/models.dart';

const _cats = [
  WorkCategory(1, 'repair', 'Электрика', 'Электр иштери', 'zap'),
  WorkCategory(2, 'repair', 'Плитка', 'Плитка', 'tile'),
  WorkCategory(3, 'build', 'Кровля', 'Чатыр', 'roof'),
];

Executor _e(
  String id, {
  List<int> cats = const [1],
  List<int> districts = const [1],
  bool active = true,
  bool verified = false,
  double? rating,
  int reviews = 0,
  String about = '',
  String name = 'Иван',
}) =>
    Executor(
      id: id,
      firstName: name,
      lastName: 'Петров',
      kind: ExecutorKind.master,
      categoryIds: cats,
      districtIds: districts,
      isActive: active,
      isVerified: verified,
      rating: rating,
      reviewsCount: reviews,
      about: about,
    );

List<String> _ids(List<Executor> l) => [for (final e in l) e.id];

void main() {
  group('visibleCategories', () {
    test('скрывает пустые и категории только с отключёнными мастерами', () {
      final v = visibleCategories(_cats, [
        _e('a', cats: [1, 2]),
        _e('b', cats: [1]),
        _e('c', cats: [3], active: false),
      ]);
      expect([for (final (c, n) in v) '${c.id}:$n'], ['1:2', '2:1']);
    });

    test('повтор категории у одного мастера считается один раз', () {
      final v = visibleCategories(_cats, [
        _e('a', cats: [1, 1])
      ]);
      expect(v.single.$2, 1);
    });
  });

  group('searchExecutors', () {
    final all = [
      _e('new', rating: null),
      _e('low', rating: 4.2, reviews: 10),
      _e('top', rating: 4.9, reviews: 5),
      _e('topMore', rating: 4.9, reviews: 50),
      _e('ver', verified: true, rating: 4.0, reviews: 3),
      _e('off', active: false, rating: 5.0, reviews: 99),
    ];

    test('проверенные первыми, потом по рейтингу, без отзывов в конце', () {
      final r = searchExecutors(all, const CatalogFilter(), categories: _cats);
      expect(_ids(r), ['ver', 'topMore', 'top', 'low', 'new']);
    });

    test('отключённые профили не показываются', () {
      final r = searchExecutors(all, const CatalogFilter(), categories: _cats);
      expect(_ids(r), isNot(contains('off')));
    });

    test('фильтр по рейтингу отсекает мастеров без отзывов', () {
      final r = searchExecutors(all, const CatalogFilter(minRating: 4.5), categories: _cats);
      expect(_ids(r), ['topMore', 'top']);
    });

    test('фильтры по категории, району, значку и избранному', () {
      final list = [
        _e('a', cats: [1], districts: [1, 2]),
        _e('b', cats: [2], districts: [2], verified: true),
        _e('c', cats: [2], districts: [3]),
      ];
      expect(_ids(searchExecutors(list, const CatalogFilter(categoryId: 2), categories: _cats)), ['b', 'c']);
      expect(_ids(searchExecutors(list, const CatalogFilter(districtId: 2), categories: _cats)), ['b', 'a']);
      expect(_ids(searchExecutors(list, const CatalogFilter(verifiedOnly: true), categories: _cats)), ['b']);
      expect(
        _ids(searchExecutors(list, const CatalogFilter(favoritesOnly: true), categories: _cats, favorites: {'c'})),
        ['c'],
      );
    });

    test('поиск по категории, описанию и имени, без учёта регистра и буквы ё', () {
      final list = [
        _e('a', cats: [2], about: 'Укладка керамогранита'),
        _e('b', cats: [3], name: 'Тимур'),
        _e('c', cats: [1], about: 'Шпаклёвка стен'),
      ];
      expect(_ids(searchExecutors(list, const CatalogFilter(query: 'ПЛИТКА'), categories: _cats)), ['a']);
      expect(_ids(searchExecutors(list, const CatalogFilter(query: 'чатыр'), categories: _cats)), ['b']);
      expect(_ids(searchExecutors(list, const CatalogFilter(query: 'шпаклевка'), categories: _cats)), ['c']);
      expect(_ids(searchExecutors(list, const CatalogFilter(query: 'тимур кровля'), categories: _cats)), ['b']);
      expect(searchExecutors(list, const CatalogFilter(query: 'сварка'), categories: _cats), isEmpty);
    });
  });

  test('formatPriceFrom', () {
    expect(formatPriceFrom(const PriceFrom('x', 700, 'м²')), 'от 700 сом/м²');
    expect(formatPriceFrom(const PriceFrom('x', 25000)), 'от 25 000 сом');
    expect(formatPriceFrom(const PriceFrom('x', 1200000)), 'от 1 200 000 сом');
  });

  test('formatExperience', () {
    expect(formatExperience(1), '1 год опыта');
    expect(formatExperience(3), '3 года опыта');
    expect(formatExperience(11), '11 лет опыта');
    expect(formatExperience(21), '21 год опыта');
    expect(formatExperience(12), '12 лет опыта');
  });

  test('displayName сокращает фамилию', () {
    expect(_e('a', name: 'Азамат').displayName, 'Азамат П.');
  });

  test('демо-данные: у каждого мастера есть существующие категории и районы', () {
    final catIds = {for (final c in demoCategories) c.id};
    final distIds = {for (final d in demoDistricts) d.id};
    for (final e in demoExecutors) {
      expect(e.categoryIds.every(catIds.contains), isTrue, reason: e.id);
      expect(e.districtIds.every(distIds.contains), isTrue, reason: e.id);
    }
  });
}
