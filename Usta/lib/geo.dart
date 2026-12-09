// География: вся страна → область → город. Зона работы мастера, фильтр поиска, подписи.
// Чистая логика без экранов, тесты в test/geo_test.dart.

import 'dart:math' as math;

import 'geo_data.dart';
import 'l10n.dart';
import 'models.dart';

final Map<int, Region> _regions = {for (final r in kgRegions) r.id: r};
final Map<int, District> _places = {for (final p in kgPlaces) p.id: p};

Region? regionById(int id) => _regions[id];
District? placeById(int id) => _places[id];

/// Населённые пункты области: сначала города (как в справочнике), «село области» — последним.
List<District> placesIn(int regionId) => [
      for (final p in kgPlaces)
        if (p.regionId == regionId && p.isCity) p,
      for (final p in kgPlaces)
        if (p.regionId == regionId && !p.isCity) p,
    ];

/// Название пункта в списке внутри области: у «села области» — просто «Село или посёлок».
String placeShortName(District p) => p.isCity ? p.name : t('Село или посёлок', 'Айыл же кыштак');

/// Название пункта с областью: «Токмок, Чуйская область». Бишкек и Ош — без области.
String placeFullName(District p) {
  final r = regionById(p.regionId);
  if (!p.isCity || r == null || r.isCity) return p.name;
  return '${p.name}, ${r.name}';
}

/// Где работает мастер: вся страна, целые области и/или отдельные города.
class Area {
  const Area({this.country = false, this.regions = const {}, this.cities = const {}});

  factory Area.of(Executor e) =>
      Area(country: e.coversCountry, regions: e.regionIds.toSet(), cities: e.districtIds.toSet());

  final bool country;
  final Set<int> regions;
  final Set<int> cities;

  bool get isEmpty => !country && regions.isEmpty && cities.isEmpty;

  /// Все населённые пункты зоны (для карты).
  List<District> get places => [
        for (final p in kgPlaces)
          if (covers(p.id)) p,
      ];

  /// Работает ли мастер в этом населённом пункте.
  bool covers(int placeId) {
    if (country || cities.contains(placeId)) return true;
    final p = placeById(placeId);
    return p != null && regions.contains(p.regionId);
  }

  /// Работает ли мастер хоть где-то в области.
  bool touchesRegion(int regionId) =>
      country || regions.contains(regionId) || cities.any((c) => placeById(c)?.regionId == regionId);

  /// Без лишнего: при «всей стране» области и города не нужны, город внутри выбранной области — тоже.
  Area normalized() {
    if (country) return const Area(country: true);
    return Area(
      regions: {...regions},
      cities: {
        for (final c in cities)
          if (!regions.contains(placeById(c)?.regionId)) c,
      },
    );
  }

  /// «Весь Кыргызстан», «Чуйская область, Бишкек и ещё 2».
  String label({int? limit}) {
    if (country) return t('Весь Кыргызстан', 'Бүт Кыргызстан');
    final n = normalized();
    final names = [
      for (final r in kgRegions)
        if (n.regions.contains(r.id)) r.name,
      for (final p in kgPlaces)
        if (n.cities.contains(p.id)) p.name,
    ];
    if (limit != null && names.length > limit) {
      final shown = names.take(limit).join(', ');
      final more = names.length - limit;
      return t('$shown и ещё $more', '$shown жана дагы $more');
    }
    return names.join(', ');
  }

  Map<String, dynamic> toJson() {
    final n = normalized();
    return {
      'covers_country': n.country,
      'region_ids': n.regions.toList()..sort(),
      'district_ids': n.cities.toList()..sort(),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is Area &&
      other.country == country &&
      other.regions.length == regions.length &&
      other.regions.containsAll(regions) &&
      other.cities.length == cities.length &&
      other.cities.containsAll(cities);

  @override
  int get hashCode => Object.hash(country, Object.hashAllUnordered(regions), Object.hashAllUnordered(cities));
}

/// Подходит ли зона мастера под выбор в поиске: ничего не выбрано — вся страна; область — мастер
/// работает хоть где-то в ней; город — мастер приезжает в этот город.
bool areaMatches(Area a, {int? regionId, int? placeId}) {
  if (placeId != null) return a.covers(placeId);
  if (regionId != null) return a.touchesRegion(regionId);
  return true;
}

/// Подпись выбора в поиске: «Весь Кыргызстан», «Чуйская область», «Токмок».
String placeFilterLabel({int? regionId, int? placeId}) {
  if (placeId != null) return placeById(placeId)?.name ?? '';
  if (regionId != null) return regionById(regionId)?.name ?? '';
  return t('Весь Кыргызстан', 'Бүт Кыргызстан');
}

/// Лежит ли точка в Кыргызстане (по прямоугольнику, как проверяет сервер в set_order_point).
bool insideKg(GeoPoint p) => p.lat >= 39.0 && p.lat <= 43.5 && p.lng >= 69.0 && p.lng <= 80.5;

/// Расстояние по поверхности Земли, км.
double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) + math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// Ближайший город к точке. Если до него дальше [cityRadiusKm] — «село» той же области.
/// null — точка вне Кыргызстана (дальше 150 км от любого города).
District? nearestPlace(double lat, double lng, {double cityRadiusKm = 15}) {
  District? best;
  var bestKm = double.infinity;
  for (final p in kgPlaces) {
    final plat = p.lat, plng = p.lng;
    if (plat == null || plng == null) continue;
    final km = distanceKm(lat, lng, plat, plng);
    if (km < bestKm) {
      bestKm = km;
      best = p;
    }
  }
  if (best == null || bestKm > 150) return null;
  if (bestKm <= cityRadiusKm) return best;
  final region = regionById(best.regionId);
  if (region == null || region.isCity) return best;
  return placesIn(region.id).where((p) => !p.isCity).firstOrNull ?? best;
}
