// Области и населённые пункты Кыргызстана. Копия справочника из
// supabase/migrations/20261214000000_geo.sql (тест test/geo_test.dart следит, чтобы они совпадали).
// Хранится в приложении: выбор города работает сразу, даже без интернета.

import 'l10n.dart';
import 'models.dart';

class Region {
  const Region(this.id, this.nameRu, this.nameKy, {this.isCity = false});

  final int id;
  final String nameRu;
  final String nameKy;

  /// Бишкек и Ош: город республиканского значения, регион из одного города.
  final bool isCity;

  String get name => pickName(nameRu, nameKy);
}

const kgRegions = <Region>[
  Region(1, 'Бишкек', 'Бишкек', isCity: true),
  Region(2, 'Ош', 'Ош', isCity: true),
  Region(3, 'Чуйская область', 'Чүй облусу'),
  Region(4, 'Иссык-Кульская область', 'Ысык-Көл облусу'),
  Region(5, 'Нарынская область', 'Нарын облусу'),
  Region(6, 'Таласская область', 'Талас облусу'),
  Region(7, 'Джалал-Абадская область', 'Жалал-Абад облусу'),
  Region(8, 'Ошская область', 'Ош облусу'),
  Region(9, 'Баткенская область', 'Баткен облусу'),
];

/// Населённые пункты: города и по одному «селу» на область (всё, что не город).
const kgPlaces = <District>[
  District(1, 'Бишкек', 'Бишкек', regionId: 1, lat: 42.8761, lng: 74.6037),
  District(15, 'Ош', 'Ош', regionId: 2, lat: 40.5173, lng: 72.805),
  District(16, 'Токмок', 'Токмок', regionId: 3, lat: 42.8377, lng: 75.2952),
  District(17, 'Кара-Балта', 'Кара-Балта', regionId: 3, lat: 42.8011, lng: 73.8523),
  District(18, 'Кант', 'Кант', regionId: 3, lat: 42.8918, lng: 74.8546),
  District(19, 'Шопоков', 'Шопоков', regionId: 3, lat: 42.8575, lng: 74.342),
  District(20, 'Каинды', 'Кайыңды', regionId: 3, lat: 42.8271, lng: 73.6784),
  District(21, 'Кемин', 'Кемин', regionId: 3, lat: 42.7821, lng: 75.6895),
  District(22, 'Орловка', 'Орловка', regionId: 3, lat: 42.7427, lng: 75.5888),
  District(23, 'Каракол', 'Каракол', regionId: 4, lat: 42.4917, lng: 78.3969),
  District(24, 'Балыкчы', 'Балыкчы', regionId: 4, lat: 42.4571, lng: 76.1962),
  District(25, 'Чолпон-Ата', 'Чолпон-Ата', regionId: 4, lat: 42.6417, lng: 77.0665),
  District(26, 'Нарын', 'Нарын', regionId: 5, lat: 41.4286, lng: 75.9976),
  District(27, 'Талас', 'Талас', regionId: 6, lat: 42.522, lng: 72.2477),
  District(28, 'Джалал-Абад (Манас)', 'Жалал-Абад (Манас)', regionId: 7, lat: 40.9298, lng: 73.0012),
  District(29, 'Базар-Коргон', 'Базар-Коргон', regionId: 7, lat: 41.0349, lng: 72.7429),
  District(30, 'Кербен', 'Кербен', regionId: 7, lat: 41.4896, lng: 71.7546),
  District(31, 'Токтогул', 'Токтогул', regionId: 7, lat: 41.8719, lng: 72.9378),
  District(32, 'Кара-Куль', 'Кара-Көл', regionId: 7, lat: 41.6316, lng: 72.6717),
  District(33, 'Майлуу-Суу', 'Майлуу-Суу', regionId: 7, lat: 41.2457, lng: 72.4508),
  District(34, 'Таш-Кумыр', 'Таш-Көмүр', regionId: 7, lat: 41.3453, lng: 72.2215),
  District(35, 'Кочкор-Ата', 'Кочкор-Ата', regionId: 7, lat: 41.0354, lng: 72.4834),
  District(36, 'Кок-Жангак', 'Көк-Жаңгак', regionId: 7, lat: 41.0309, lng: 73.1978),
  District(37, 'Шамалды-Сай', 'Шамалды-Сай', regionId: 7, lat: 41.1987, lng: 72.1802),
  District(38, 'Узген', 'Өзгөн', regionId: 8, lat: 40.7688, lng: 73.2987),
  District(39, 'Кара-Суу', 'Кара-Суу', regionId: 8, lat: 40.7069, lng: 72.8799),
  District(40, 'Ноокат', 'Ноокат', regionId: 8, lat: 40.2657, lng: 72.6178),
  District(41, 'Гульча', 'Гүлчө', regionId: 8, lat: 40.3216, lng: 73.431),
  District(42, 'Баткен', 'Баткен', regionId: 9, lat: 40.0612, lng: 70.8201),
  District(43, 'Кызыл-Кия', 'Кызыл-Кыя', regionId: 9, lat: 40.26, lng: 72.1312),
  District(44, 'Раззаков', 'Раззаков', regionId: 9, lat: 39.8361, lng: 69.5312),
  District(45, 'Сулюкта', 'Сүлүктү', regionId: 9, lat: 39.9407, lng: 69.5712),
  District(46, 'Кадамжай', 'Кадамжай', regionId: 9, lat: 40.1302, lng: 71.7288),
  District(47, 'Айдаркен', 'Айдаркен', regionId: 9, lat: 39.9464, lng: 71.3424),
  District(48, 'Чуйская обл., село', 'Чүй облусу, айыл', regionId: 3, isCity: false),
  District(49, 'Иссык-Кульская обл., село', 'Ысык-Көл облусу, айыл', regionId: 4, isCity: false),
  District(50, 'Нарынская обл., село', 'Нарын облусу, айыл', regionId: 5, isCity: false),
  District(51, 'Таласская обл., село', 'Талас облусу, айыл', regionId: 6, isCity: false),
  District(52, 'Джалал-Абадская обл., село', 'Жалал-Абад облусу, айыл', regionId: 7, isCity: false),
  District(53, 'Ошская обл., село', 'Ош облусу, айыл', regionId: 8, isCity: false),
  District(54, 'Баткенская обл., село', 'Баткен облусу, айыл', regionId: 9, isCity: false),
];
