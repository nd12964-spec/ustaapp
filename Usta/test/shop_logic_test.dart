import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:usta/backend.dart';
import 'package:usta/demo_backend.dart';
import 'package:usta/demo_data.dart';
import 'package:usta/icons.dart';
import 'package:usta/models.dart';
import 'package:usta/shop_data.dart';
import 'package:usta/shop_logic.dart';

void main() {
  group('справочник', () {
    test('номера подкатегорий не повторяются, у каждой есть группа и иконка', () {
      final ids = shopCategories.map((c) => c.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final c in shopCategories) {
        expect(shopGroups.any((g) => g.id == c.groupId), isTrue, reason: c.nameRu);
        expect(hasIcon(c.icon), isTrue, reason: '${c.nameRu}: нет иконки ${c.icon}');
        expect(c.nameKy, isNotEmpty);
      }
    });

    test('стройматериалы — 15 видов, аренда — инструмент и техника', () {
      expect(shopSectionCategoryIds(ShopSection.materials).length, 15);
      expect(shopGroupsOf(ShopSection.rental).map((g) => g.id), ['tools', 'machinery']);
      expect(shopCategoriesOf('tools').length, 9);
      expect(shopCategoriesOf('machinery').length, 6);
    });

    test('демо-магазины ссылаются только на существующие подкатегории', () {
      for (final s in demoShops) {
        for (final id in s.categoryIds) {
          expect(shopCategoryById(id), isNotNull, reason: '${s.name}: $id');
        }
      }
    });
  });

  group('поиск', () {
    const a = Shop(id: 1, name: 'Б-магазин', categoryIds: [101, 102], districtId: 1);
    const b = Shop(id: 2, name: 'А-магазин', categoryIds: [101], districtId: 16, about: 'газоблок');
    const c = Shop(id: 3, name: 'Я-магазин', categoryIds: [101], districtId: 1, delivery: true);
    const r = Shop(id: 4, name: 'Прокат', categoryIds: [201], districtId: 1);
    const all = [a, b, c, r];

    test('по подкатегории и городу; доставка выше, дальше по алфавиту', () {
      expect(findShops(all, categoryId: 101).map((s) => s.id), [3, 2, 1]);
      expect(findShops(all, categoryId: 101, placeId: 1).map((s) => s.id), [3, 1]);
    });

    test('по области: Токмок в Чуйской области', () {
      expect(findShops(all, categoryId: 101, regionId: 3).map((s) => s.id), [2]);
      expect(findShops(all, categoryId: 101, regionId: 4), isEmpty);
    });

    test('весь раздел без подкатегории не смешивает материалы и аренду', () {
      expect(findShops(all, section: ShopSection.materials).map((s) => s.id), [3, 2, 1]);
      expect(findShops(all, section: ShopSection.rental).map((s) => s.id), [4]);
    });

    test('поиск по тексту', () {
      expect(findShops(all, query: 'ГАЗОблок').map((s) => s.id), [2]);
    });

    test('счётчики по подкатегориям в выбранном месте', () {
      expect(shopCounts(all), {101: 3, 102: 1, 201: 1});
      expect(shopCounts(all, placeId: 16), {101: 1});
    });

    test('раздел магазина и подпись числа', () {
      expect(shopSectionOf(r), ShopSection.rental);
      expect(shopSectionOf(a), ShopSection.materials);
      expect(shopsCount(ShopSection.materials, 3), '3 магазина');
      expect(shopsCount(ShopSection.rental, 5), '5 компаний');
    });
  });

  test('место по умолчанию: мой город, иначе область, иначе вся страна', () {
    const kant = Shop(id: 1, name: 'К', categoryIds: [101], districtId: 18);
    const rent = Shop(id: 2, name: 'Р', categoryIds: [201], districtId: 1);
    const shops = [kant, rent];
    // Кант — есть магазин в самом городе.
    expect(defaultShopPlace(shops, ShopSection.materials, 18), (regionId: null, placeId: 18));
    // Токмок (Чуйская) — в городе пусто, в области есть Кант.
    expect(defaultShopPlace(shops, ShopSection.materials, 16), (regionId: 3, placeId: null));
    // Каракол — ни в городе, ни в области.
    expect(defaultShopPlace(shops, ShopSection.materials, 23), (regionId: null, placeId: null));
    // Город не выбран.
    expect(defaultShopPlace(shops, ShopSection.rental, null), (regionId: null, placeId: null));
  });

  group('черновик магазина', () {
    const ok = ShopDraft(name: 'СтройДвор', categoryIds: {101}, districtId: 1, phone: '0555 123 456');

    test('проверки по порядку', () {
      expect(ok.problem, isNull);
      expect(ok.copyWith(name: ' x ').problem, contains('название'));
      expect(ok.copyWith(categoryIds: {}).problem, contains('подкатегорию'));
      expect(const ShopDraft(name: 'Аб', categoryIds: {101}, phone: '555123456').problem, contains('город'));
      expect(ok.copyWith(phone: '12345').problem, startsWith('Телефон'));
      expect(ok.copyWith(whatsapp: '777').problem, startsWith('WhatsApp'));
      expect(ok.copyWith(point: () => (lat: 55.75, lng: 37.62)).problem, contains('вне Кыргызстана'));
      expect(ok.copyWith(about: 'а' * 1001).problem, contains('1000'));
    });

    test('для базы: номера в +996, одинаковый WhatsApp не хранится, подкатегории по порядку', () {
      final j = ok.copyWith(whatsapp: '+996 555 123 456', categoryIds: {102, 101}, name: '  СтройДвор ').toJson();
      expect(j['phone'], '+996555123456');
      expect(j['whatsapp'], '');
      expect(j['category_ids'], [101, 102]);
      expect(j['name'], 'СтройДвор');
      expect(j.containsKey('id'), isFalse);
      expect(ok.copyWith(whatsapp: '700 111 222').toJson()['whatsapp'], '+996700111222');
    });

    test('из ответа базы и обратно в черновик', () {
      final s = shopFromJson({
        'id': 7,
        'name': 'Кран Сервис',
        'district_id': 1,
        'category_ids': [223, 226],
        'lat': 42.87,
        'lng': 74.6,
        'phone': '+996700300022',
        'whatsapp': '',
        'delivery': true,
        'is_active': false,
      });
      expect(s.point, (lat: 42.87, lng: 74.6));
      expect(s.isActive, isFalse);
      final d = ShopDraft.of(s);
      expect(d.id, 7);
      expect(d.problem, isNull);
      expect(d.toJson()['id'], 7);
    });
  });

  test('справочник в базе совпадает с приложением', () {
    final sql = File('../supabase/migrations/20261216000000_shops.sql').readAsStringSync();
    final rows = RegExp(r"\((\d+), '(\w+)', '([^']+)', '([^']+)', '(\w+)', \d+\)").allMatches(sql).toList();
    expect(rows.length, shopCategories.length);
    for (final m in rows) {
      final c = shopCategoryById(int.parse(m[1]!));
      expect(c, isNotNull, reason: m[3]);
      expect([c!.groupId, c.nameRu, c.nameKy, c.icon], [m[2], m[3], m[4], m[5]]);
    }
  });

  test('демо: админ добавляет, скрывает и удаляет магазин', () async {
    final b = DemoBackend();
    await expectLater(b.shops.adminShops(), throwsA(isA<BackendFailure>()));
    await b.auth.verifyCode('+996555000111', '123456');
    final before = (await b.shops.shops()).length;
    final id =
        await b.shops.save(const ShopDraft(name: 'Новый', categoryIds: {201}, districtId: 15, phone: '555 000 222'));
    expect((await b.shops.shops()).length, before + 1);
    await b.shops.setActive(id, false);
    expect((await b.shops.shops()).any((s) => s.id == id), isFalse);
    expect((await b.shops.adminShops()).firstWhere((s) => s.id == id).isActive, isFalse);
    await b.shops.delete(id);
    expect((await b.shops.adminShops()).any((s) => s.id == id), isFalse);
  });
}
