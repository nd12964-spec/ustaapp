import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:usta/catalog_logic.dart';
import 'package:usta/geo.dart';
import 'package:usta/geo_data.dart';
import 'package:usta/models.dart';
import 'package:usta/profile_logic.dart';

Executor _ex(String id, {bool country = false, List<int> regions = const [], List<int> cities = const []}) => Executor(
      id: id,
      firstName: id,
      lastName: '',
      kind: ExecutorKind.master,
      categoryIds: const [1],
      coversCountry: country,
      regionIds: regions,
      districtIds: cities,
    );

void main() {
  test('справочник в приложении совпадает с миграцией базы', () {
    final sql = File('../supabase/migrations/20261214000000_geo.sql').readAsStringSync();
    final rows = RegExp(r"\((\d+), '([^']+)', '([^']+)', (\d+), ([\d.]+|null), ([\d.]+|null), (true|false), \d+\)")
        .allMatches(sql)
        .map((m) => (int.parse(m[1]!), m[2]!, m[3]!, int.parse(m[4]!), m[7] == 'true'))
        .toList();
    // Бишкек (id 1) в миграции переименовывается update-ом, остальные вставляются.
    expect(kgPlaces.length, rows.length + 1);
    for (final r in rows) {
      final p = placeById(r.$1)!;
      expect((p.nameRu, p.nameKy, p.regionId, p.isCity), (r.$2, r.$3, r.$4, r.$5), reason: '${r.$1}');
    }
    expect(kgRegions.length, 9);
    expect(kgPlaces.where((p) => p.isCity).length, 34, reason: '34 города по данным Википедии на 2026 год');
    // У каждой области есть «село», у Бишкека и Оша — нет.
    for (final r in kgRegions) {
      expect(placesIn(r.id).where((p) => !p.isCity).length, r.isCity ? 0 : 1, reason: r.nameRu);
    }
  });

  test('зона мастера: страна, область, город', () {
    const tokmok = 16, bishkek = 1, karakol = 23, chuy = 3, issykKul = 4;
    expect(const Area(country: true).covers(karakol), isTrue);
    expect(const Area(regions: {chuy}).covers(tokmok), isTrue);
    expect(const Area(regions: {chuy}).covers(bishkek), isFalse, reason: 'Бишкек — отдельный регион');
    expect(const Area(cities: {bishkek}).covers(tokmok), isFalse);
    expect(const Area(cities: {tokmok}).touchesRegion(chuy), isTrue);
    expect(const Area(cities: {tokmok}).touchesRegion(issykKul), isFalse);
    expect(const Area().isEmpty, isTrue);
  });

  test('лишнее убирается: город внутри выбранной области, всё при «всей стране»', () {
    expect(const Area(regions: {3}, cities: {16, 1}).normalized(), const Area(regions: {3}, cities: {1}));
    expect(const Area(country: true, regions: {3}, cities: {1}).normalized(), const Area(country: true));
    expect(const Area(regions: {3}, cities: {16, 1}).toJson(), {
      'covers_country': false,
      'region_ids': [3],
      'district_ids': [1]
    });
  });

  test('подписи', () {
    expect(const Area(country: true).label(), 'Весь Кыргызстан');
    expect(const Area(regions: {3}, cities: {1, 23}).label(limit: 2), 'Чуйская область, Бишкек и ещё 1');
    expect(placeFullName(placeById(16)!), 'Токмок, Чуйская область');
    expect(placeFullName(placeById(1)!), 'Бишкек');
    expect(placeFilterLabel(), 'Весь Кыргызстан');
    expect(placeFilterLabel(regionId: 4), 'Иссык-Кульская область');
  });

  test('поиск: страна, область, город', () {
    final everywhere = _ex('a', country: true);
    final chuy = _ex('b', regions: [3]);
    final bishkek = _ex('c', cities: [1]);
    final karakol = _ex('d', cities: [23]);
    final all = [everywhere, chuy, bishkek, karakol];
    List<String> ids(CatalogFilter f) => [for (final e in searchExecutors(all, f, categories: const [])) e.id]..sort();

    expect(ids(const CatalogFilter()), ['a', 'b', 'c', 'd']);
    expect(ids(const CatalogFilter(regionId: 4)), ['a', 'd']);
    expect(ids(const CatalogFilter(districtId: 16)), ['a', 'b']);
    expect(ids(const CatalogFilter(districtId: 1)), ['a', 'c']);
  });

  test('ближайший населённый пункт по координатам', () {
    expect(nearestPlace(42.87, 74.59)?.nameRu, 'Бишкек');
    expect(nearestPlace(42.49, 78.40)?.nameRu, 'Каракол');
    // Между Бишкеком и Токмоком, далеко от обоих — село Чуйской области.
    expect(nearestPlace(42.65, 75.0)?.nameRu, 'Чуйская обл., село');
    // Москва — не Кыргызстан.
    expect(nearestPlace(55.75, 37.62), isNull);
  });

  test('анкета без зоны не сохраняется', () {
    final d = ExecutorDraft(categoryIds: {1});
    expect(validateExecutorDraft(d), contains('Выберите, где вы работаете'));
    d.area = const Area(regions: {5});
    expect(validateExecutorDraft(d), isEmpty);
  });
}
