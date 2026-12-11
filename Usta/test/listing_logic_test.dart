import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:usta/geo.dart';
import 'package:usta/backend.dart';
import 'package:usta/catalog_logic.dart';
import 'package:usta/demo_backend.dart';
import 'package:usta/demo_data.dart';
import 'package:usta/listing_logic.dart';
import 'package:usta/models.dart';
import 'package:usta/photo_logic.dart';
import 'package:usta/profile_logic.dart';

Executor _ex(
  String id, {
  List<int> cats = const [2],
  List<int> districts = const [1],
  bool verified = false,
  double? rating,
  int reviews = 0,
  bool active = true,
}) =>
    Executor(
      id: id,
      firstName: 'Мастер',
      lastName: id,
      kind: ExecutorKind.master,
      categoryIds: cats,
      districtIds: districts,
      isVerified: verified,
      rating: rating,
      reviewsCount: reviews,
      isActive: active,
    );

Listing _l(
  int id,
  String executor, {
  int cat = 2,
  String title = 'Установка унитаза',
  String description = '',
  int? price,
  bool active = true,
  bool photo = false,
  int day = 1,
}) =>
    Listing(
      id: id,
      executorId: executor,
      categoryId: cat,
      title: title,
      description: description,
      priceFrom: price,
      isActive: active,
      photos: photo ? const [WorkPhoto(id: 1)] : const [],
      createdAt: DateTime(2026, 12, day),
    );

List<int> _ids(List<ListingHit> hits) => [for (final h in hits) h.listing.id];

ListingDraft _draft() => ListingDraft(categoryId: 2, title: 'Замена смесителя', priceFrom: 600);

void main() {
  group('проверка объявления', () {
    test('готовое проходит', () {
      expect(validateListingDraft(_draft(), allowedCategories: [2]), isEmpty);
    });

    test('без цены — «договорная», это не ошибка', () {
      final d = _draft()..priceFrom = null;
      expect(validateListingDraft(d, allowedCategories: [2]), isEmpty);
      expect(d.toJson()['unit'], '');
    });

    test('чужая специальность, короткое название, плохая цена', () {
      final d = _draft()
        ..categoryId = 5
        ..title = ' кран '
        ..priceFrom = 0;
      expect(validateListingDraft(d, allowedCategories: [2]), [
        'Выберите специальность',
        'Название слишком короткое: хотя бы $minListingTitle букв',
        'Проверьте цену',
      ]);
      d
        ..categoryId = 2
        ..title = 'а' * (maxListingTitle + 1)
        ..priceFrom = maxListingPrice + 1
        ..description = 'б' * (maxListingDescription + 1);
      expect(validateListingDraft(d, allowedCategories: [2]), hasLength(3));
    });
  });

  group('поиск объявлений', () {
    final executors = [
      _ex('a', cats: [2, 10], districts: [1, 2]),
      _ex('b', districts: [3], verified: true, rating: 4.2, reviews: 5),
      _ex('off', active: false),
    ];
    final listings = [
      _l(1, 'a', price: 1500, day: 1),
      _l(2, 'a', cat: 10, title: 'Повесить люстру', price: 800, day: 5),
      _l(3, 'b', title: 'Разводка труб ППР', description: 'Пайка, коллектор', day: 2),
      _l(4, 'b', active: false),
      _l(5, 'off', price: 100),
      _l(6, 'a', cat: 6, title: 'Плитка', price: 500), // специальности 6 нет в анкете
      _l(7, 'gone', price: 100), // исполнителя нет в каталоге
    ];

    List<ListingHit> run(CatalogFilter f, {int? maxPrice, ListingSort sort = ListingSort.best}) =>
        searchListings(listings, executors, f, categories: demoCategories, maxPrice: maxPrice, sort: sort);

    test('скрытые, чужие и без исполнителя не попадают', () {
      expect(_ids(run(const CatalogFilter())).toSet(), {1, 2, 3});
    });

    test('категория, район, проверенные', () {
      expect(_ids(run(const CatalogFilter(categoryId: 10))), [2]);
      expect(_ids(run(const CatalogFilter(districtId: 3))), [3]);
      expect(_ids(run(const CatalogFilter(verifiedOnly: true))), [3]);
      expect(_ids(run(const CatalogFilter(minRating: 4.0))), [3]);
    });

    test('поиск по названию, описанию и категории, без учёта ё и регистра', () {
      expect(_ids(run(const CatalogFilter(query: 'ЛЮСТРУ'))), [2]);
      expect(_ids(run(const CatalogFilter(query: 'коллектор'))), [3]);
      expect(_ids(run(const CatalogFilter(query: 'сантехника'))).toSet(), {1, 3});
    });

    test('цена до: без цены не проходят', () {
      expect(_ids(run(const CatalogFilter(), maxPrice: 1000)), [2]);
      expect(_ids(run(const CatalogFilter(), maxPrice: 1500)).toSet(), {1, 2});
    });

    test('лучшие: проверенный выше, потом с фото, потом новее', () {
      expect(_ids(run(const CatalogFilter())), [3, 2, 1]);
      final withPhoto = [...listings]..[0] = _l(1, 'a', price: 1500, photo: true);
      final hits = searchListings(withPhoto, executors, const CatalogFilter(), categories: demoCategories);
      expect(_ids(hits), [3, 1, 2]);
    });

    test('дешевле: без цены в конце; новые: по дате', () {
      expect(_ids(run(const CatalogFilter(), sort: ListingSort.cheap)), [2, 1, 3]);
      expect(_ids(run(const CatalogFilter(), sort: ListingSort.fresh)), [2, 3, 1]);
    });

    test('мастера находятся по тексту своих включённых объявлений', () {
      List<String> who(String q) => [
            for (final e
                in searchExecutors(executors, CatalogFilter(query: q), categories: demoCategories, listings: listings))
              e.id,
          ];
      expect(who('люстру'), ['a']);
      expect(who('коллектор'), ['b']);
      expect(who('абракадабра'), isEmpty);
    });

    test('у каждого демо-объявления есть исполнитель с этой специальностью', () {
      final hits = searchListings(demoListings, demoExecutors, const CatalogFilter(), categories: demoCategories);
      expect(hits, hasLength(demoListings.length));
    });
  });

  group('подписи', () {
    test('цена и число объявлений', () {
      expect(formatListingPrice(_l(1, 'a')), 'Цена договорная');
      expect(formatListingPrice(_l(1, 'a', price: 1500)).replaceAll('\u00a0', ' '), 'от 1 500 сом');
      expect(listingsCount(1), '1 объявление');
      expect(listingsCount(3), '3 объявления');
      expect(listingsCount(11), '11 объявлений');
      expect(listingsCount(22), '22 объявления');
    });
  });

  group('демо-сервер объявлений', () {
    final photo = PreparedPhoto(Uint8List.fromList([1]), Uint8List.fromList([2]));

    test('без анкеты нельзя; создать, поправить, фото, удалить; предел 10', () async {
      final b = DemoBackend();
      await b.auth.verifyCode('+996555123456', '123456');
      await expectLater(b.listings.save(_draft()), throwsA(isA<BackendFailure>()));
      await b.executors.saveMine(ExecutorDraft(categoryIds: {2}, area: const Area(cities: {1})));

      final l = await b.listings.save(_draft());
      final edited = await b.listings.save(ListingDraft.from(l)
        ..priceFrom = null
        ..isActive = false);
      expect(edited.id, l.id);
      expect(edited.priceFrom, isNull);
      expect(edited.isActive, isFalse);

      final p = await b.listings.addPhoto(l.id, photo);
      expect((await b.listings.mine()).single.photos, hasLength(1));
      await b.listings.removePhoto(p);
      expect((await b.listings.mine()).single.photos, isEmpty);

      // В каталоге только включённые.
      final cat = await b.catalog.listings();
      expect(cat.where((x) => x.id == l.id).single.isActive, isFalse);

      for (var i = 1; i < maxListings; i++) {
        await b.listings.save(_draft());
      }
      await expectLater(b.listings.save(_draft()), throwsA(isA<BackendFailure>()));

      await b.listings.delete(l);
      expect(await b.listings.mine(), hasLength(maxListings - 1));

      await b.auth.deleteAccount();
      await b.auth.verifyCode('+996555123456', '123456');
      expect(await b.listings.mine(), isEmpty);
    });
  });
}
