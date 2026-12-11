// Логика разделов «Стройматериалы» и «Аренда»: подкатегории, поиск магазинов по месту, подписи.

import 'geo.dart';
import 'l10n.dart';
import 'models.dart';
import 'profile_logic.dart' show normalizeKgPhone;
import 'shop_data.dart';
import 'widgets.dart' show plural;

List<ShopGroup> shopGroupsOf(ShopSection s) => [
      for (final g in shopGroups)
        if (g.section == s) g
    ];

List<ShopCategory> shopCategoriesOf(String groupId) => [
      for (final c in shopCategories)
        if (c.groupId == groupId) c
    ];

ShopCategory? shopCategoryById(int id) => shopCategories.where((c) => c.id == id).firstOrNull;

/// Все подкатегории раздела.
Set<int> shopSectionCategoryIds(ShopSection s) => {
      for (final g in shopGroupsOf(s))
        for (final c in shopCategoriesOf(g.id)) c.id,
    };

/// Магазин в выбранном месте: в городе, в области или где угодно.
bool shopInPlace(Shop s, {int? regionId, int? placeId}) {
  if (placeId != null) return s.districtId == placeId;
  if (regionId != null) return placeById(s.districtId)?.regionId == regionId;
  return true;
}

/// Магазины подкатегории (или всего раздела, если [categoryId] нет) в выбранном месте.
/// [query] ищет по названию, адресу и описанию. Порядок: с доставкой выше, дальше по названию.
List<Shop> findShops(
  List<Shop> shops, {
  int? categoryId,
  ShopSection? section,
  int? regionId,
  int? placeId,
  String query = '',
}) {
  final inSection = section == null ? null : shopSectionCategoryIds(section);
  final q = query.trim().toLowerCase();
  final found = [
    for (final s in shops)
      if ((categoryId == null || s.categoryIds.contains(categoryId)) &&
          (inSection == null || s.categoryIds.any(inSection.contains)) &&
          shopInPlace(s, regionId: regionId, placeId: placeId) &&
          (q.isEmpty || '${s.name} ${s.address} ${s.about}'.toLowerCase().contains(q)))
        s,
  ];
  found.sort((a, b) {
    if (a.delivery != b.delivery) return a.delivery ? -1 : 1;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return found;
}

/// Сколько магазинов в каждой подкатегории в выбранном месте.
Map<int, int> shopCounts(List<Shop> shops, {int? regionId, int? placeId}) {
  final counts = <int, int>{};
  for (final s in shops) {
    if (!shopInPlace(s, regionId: regionId, placeId: placeId)) continue;
    for (final id in s.categoryIds.toSet()) {
      counts[id] = (counts[id] ?? 0) + 1;
    }
  }
  return counts;
}

String shopSectionTitle(ShopSection s) => switch (s) {
      ShopSection.materials => t('Стройматериалы', 'Курулуш материалдары'),
      ShopSection.rental => t('Аренда инструментов и техники', 'Шайман жана техника ижарасы'),
    };

/// «3 магазина» / «2 компании».
String shopsCount(ShopSection s, int n) => switch (s) {
      ShopSection.materials =>
        '$n ${plural(n, t('магазин', 'дүкөн'), t('магазина', 'дүкөн'), t('магазинов', 'дүкөн'))}',
      ShopSection.rental =>
        '$n ${plural(n, t('компания', 'компания'), t('компании', 'компания'), t('компаний', 'компания'))}',
    };

/// Подкатегории магазина через точку: в самих названиях есть запятые.
String shopCategoryNames(Shop s) =>
    [for (final id in s.categoryIds) shopCategoryById(id)?.name].whereType<String>().join(' · ');

/// Раздел магазина по его подкатегориям (первая известная).
ShopSection shopSectionOf(Shop s) {
  for (final id in s.categoryIds) {
    final c = shopCategoryById(id);
    if (c == null) continue;
    return shopGroups.firstWhere((g) => g.id == c.groupId).section;
  }
  return ShopSection.materials;
}

/// Место по умолчанию в разделе: мой город, если там кто-то есть; иначе его область; иначе вся страна.
/// [myPlaceId] — город из шапки главной (null, если человек его не выбирал).
({int? regionId, int? placeId}) defaultShopPlace(List<Shop> shops, ShopSection section, int? myPlaceId) {
  const country = (regionId: null, placeId: null);
  if (myPlaceId == null) return country;
  if (findShops(shops, section: section, placeId: myPlaceId).isNotEmpty) return (regionId: null, placeId: myPlaceId);
  final regionId = placeById(myPlaceId)?.regionId;
  if (regionId != null && findShops(shops, section: section, regionId: regionId).isNotEmpty) {
    return (regionId: regionId, placeId: null);
  }
  return country;
}

// ───────────── Черновик магазина (админка) ─────────────

/// Что администратор вводит в форме магазина. Те же проверки держит база (admin_save_shop).
class ShopDraft {
  const ShopDraft({
    this.id,
    this.name = '',
    this.categoryIds = const {},
    this.districtId,
    this.address = '',
    this.point,
    this.phone = '',
    this.whatsapp = '',
    this.hours = '',
    this.about = '',
    this.delivery = false,
  });

  factory ShopDraft.of(Shop s) => ShopDraft(
        id: s.id,
        name: s.name,
        categoryIds: s.categoryIds.toSet(),
        districtId: s.districtId,
        address: s.address,
        point: s.point,
        phone: s.phone,
        whatsapp: s.whatsapp,
        hours: s.hours,
        about: s.about,
        delivery: s.delivery,
      );

  /// null — новый магазин.
  final int? id;
  final String name;
  final Set<int> categoryIds;
  final int? districtId;
  final String address;
  final GeoPoint? point;
  final String phone;

  /// Пусто — WhatsApp на основной номер.
  final String whatsapp;
  final String hours;
  final String about;
  final bool delivery;

  static const maxName = 80;
  static const maxAddress = 200;
  static const maxHours = 100;
  static const maxAbout = 1000;

  ShopDraft copyWith({
    String? name,
    Set<int>? categoryIds,
    int? districtId,
    String? address,
    GeoPoint? Function()? point,
    String? phone,
    String? whatsapp,
    String? hours,
    String? about,
    bool? delivery,
  }) =>
      ShopDraft(
        id: id,
        name: name ?? this.name,
        categoryIds: categoryIds ?? this.categoryIds,
        districtId: districtId ?? this.districtId,
        address: address ?? this.address,
        point: point == null ? this.point : point(),
        phone: phone ?? this.phone,
        whatsapp: whatsapp ?? this.whatsapp,
        hours: hours ?? this.hours,
        about: about ?? this.about,
        delivery: delivery ?? this.delivery,
      );

  /// Первая ошибка, которую надо исправить, или null.
  String? get problem {
    final n = name.trim();
    if (n.length < 2) return t('Напишите название', 'Аталышын жазыңыз');
    if (n.length > maxName) return t('Название длиннее $maxName знаков', 'Аталышы $maxName белгиден узун');
    if (categoryIds.isEmpty) return t('Выберите хотя бы одну подкатегорию', 'Жок дегенде бир бөлүмчөнү тандаңыз');
    if (districtId == null) return t('Выберите город', 'Шаарды тандаңыз');
    if (normalizeKgPhone(phone) == null) {
      return t(
          'Телефон: 9 цифр после +996, например 555 123 456', 'Телефон: +996дан кийин 9 цифра, мисалы 555 123 456');
    }
    if (whatsapp.trim().isNotEmpty && normalizeKgPhone(whatsapp) == null) {
      return t('WhatsApp: 9 цифр после +996 или оставьте пустым', 'WhatsApp: +996дан кийин 9 цифра же бош калтырыңыз');
    }
    final p = point;
    if (p != null && !insideKg(p)) return t('Точка на карте вне Кыргызстана', 'Картадагы чекит Кыргызстандан тышкары');
    if (address.trim().length > maxAddress) return t('Адрес слишком длинный', 'Дарек өтө узун');
    if (hours.trim().length > maxHours) return t('Часы работы слишком длинные', 'Иш убактысы өтө узун');
    if (about.trim().length > maxAbout)
      return t('Описание длиннее $maxAbout знаков', 'Сүрөттөмө $maxAbout белгиден узун');
    return null;
  }

  /// Для функции базы admin_save_shop. Вызывать, когда [problem] == null.
  Map<String, Object?> toJson() {
    final p = point;
    final wa = whatsapp.trim().isEmpty ? '' : normalizeKgPhone(whatsapp) ?? '';
    return {
      if (id != null) 'id': id,
      'name': name.trim(),
      'category_ids': (categoryIds.toList()..sort()),
      'district_id': districtId,
      'address': address.trim(),
      'lat': p?.lat,
      'lng': p?.lng,
      'phone': normalizeKgPhone(phone),
      // Тот же номер, что основной, не храним отдельно.
      'whatsapp': wa == normalizeKgPhone(phone) ? '' : wa,
      'hours': hours.trim(),
      'about': about.trim(),
      'delivery': delivery,
    };
  }

  /// Магазин из черновика — для демо.
  Shop toShop(int newId, {bool isActive = true}) {
    final j = toJson();
    return Shop(
      id: id ?? newId,
      name: j['name']! as String,
      categoryIds: j['category_ids']! as List<int>,
      districtId: districtId!,
      address: j['address']! as String,
      point: point,
      phone: j['phone']! as String,
      whatsapp: j['whatsapp']! as String,
      hours: j['hours']! as String,
      about: j['about']! as String,
      delivery: delivery,
      isActive: isActive,
    );
  }
}

/// Магазин из ответа базы (shop_json).
Shop shopFromJson(Map<String, dynamic> j) {
  final lat = (j['lat'] as num?)?.toDouble(), lng = (j['lng'] as num?)?.toDouble();
  return Shop(
    id: (j['id'] as num).toInt(),
    name: j['name'] as String,
    categoryIds: [for (final c in (j['category_ids'] as List? ?? const [])) (c as num).toInt()],
    districtId: (j['district_id'] as num).toInt(),
    address: (j['address'] as String?) ?? '',
    point: lat == null || lng == null ? null : (lat: lat, lng: lng),
    phone: (j['phone'] as String?) ?? '',
    whatsapp: (j['whatsapp'] as String?) ?? '',
    hours: (j['hours'] as String?) ?? '',
    about: (j['about'] as String?) ?? '',
    delivery: j['delivery'] as bool? ?? false,
    isActive: j['is_active'] as bool? ?? true,
  );
}
