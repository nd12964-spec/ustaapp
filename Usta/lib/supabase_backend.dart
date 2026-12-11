// Настоящий сервер: Supabase. Включается, когда приложение собрано с ключами (см. lib/backend.dart).

import 'dart:async';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'backend.dart';
import 'admin_logic.dart';
import 'chat_logic.dart';
import 'l10n.dart';
import 'geo_data.dart';
import 'listing_logic.dart';
import 'models.dart';
import 'order_logic.dart';
import 'photo_logic.dart';
import 'profile_logic.dart';
import 'response_logic.dart';
import 'review_logic.dart';
import 'shop_logic.dart';

class SupabaseBackend {
  SupabaseBackend._(SupabaseClient c)
      : auth = SupabaseAuthService(c),
        catalog = SupabaseCatalogRepo(c),
        executors = SupabaseExecutorRepo(c),
        orders = SupabaseOrderRepo(c),
        listings = SupabaseListingRepo(c),
        notices = SupabaseNoticeRepo(c),
        reviews = SupabaseReviewRepo(c),
        chats = SupabaseChatRepo(c),
        admin = SupabaseAdminRepo(c),
        shops = SupabaseShopRepo(c) {
    responses = SupabaseResponseRepo(c, orders);
  }

  final SupabaseAuthService auth;
  final SupabaseCatalogRepo catalog;
  final SupabaseExecutorRepo executors;
  final SupabaseOrderRepo orders;
  final SupabaseListingRepo listings;
  late final SupabaseResponseRepo responses;
  final SupabaseNoticeRepo notices;
  final SupabaseReviewRepo reviews;
  final SupabaseChatRepo chats;
  final SupabaseAdminRepo admin;
  final SupabaseShopRepo shops;

  static Future<SupabaseBackend> init({required String url, required String key}) async {
    final s = await Supabase.initialize(url: url, publishableKey: key);
    final b = SupabaseBackend._(s.client);
    await b.auth._start();
    return b;
  }
}

/// Переводит ошибки сервера в понятные человеку.
BackendFailure _failure(Object e) {
  if (e is BackendFailure) return e;
  if (e is AuthException) {
    final m = e.message.toLowerCase();
    if (e.statusCode == '429' || m.contains('rate limit') || m.contains('security purposes')) {
      return BackendFailure(t('Слишком много попыток. Подождите минуту и попробуйте снова',
          'Өтө көп аракет. Бир мүнөт күтүп, кайра аракет кылыңыз'));
    }
    if (m.contains('expired') || m.contains('invalid') || m.contains('token')) {
      return BackendFailure(
          t('Неверный или устаревший код. Запросите новый', 'Код туура эмес же эскирген. Жаңысын сураңыз'));
    }
    if (m.contains('sms') || m.contains('hook') || m.contains('send')) {
      return BackendFailure(t('Не получилось отправить код. Попробуйте ещё раз через минуту',
          'Код жөнөтүлгөн жок. Бир мүнөттөн кийин кайра аракет кылыңыз'));
    }
    return BackendFailure(t('Ошибка входа: ${e.message}', 'Кирүү катасы: ${e.message}'));
  }
  if (e is PostgrestException) {
    // Сообщения из save_my_executor уже по-русски.
    if (e.code == '22023') return BackendFailure(e.message);
    if (e.code == '28000' || e.code == '42501') return BackendFailure(t('Нужно войти заново', 'Кайра кирүү керек'));
    return BackendFailure(
        t('Сервер не принял данные. Попробуйте ещё раз', 'Сервер маалыматты кабыл алган жок. Кайра аракет кылыңыз'));
  }
  if (e is StorageException) {
    if (e.statusCode == '413') return BackendFailure(t('Фото слишком большое', 'Сүрөт өтө чоң'));
    if (e.statusCode == '401' || e.statusCode == '403') {
      return BackendFailure(t('Сервер не разрешил загрузить фото. Войдите заново и попробуйте ещё раз',
          'Сервер сүрөттү жүктөөгө уруксат берген жок. Кайра кирип, дагы аракет кылыңыз'));
    }
    return BackendFailure(
        t('Не получилось сохранить фото. Попробуйте ещё раз', 'Сүрөт сакталган жок. Кайра аракет кылыңыз'));
  }
  if (e is FunctionException) {
    return BackendFailure(t('Сервер не ответил. Попробуйте ещё раз', 'Сервер жооп берген жок. Кайра аракет кылыңыз'));
  }
  return BackendFailure(
      t('Нет связи с сервером. Проверьте интернет', 'Сервер менен байланыш жок. Интернетти текшериңиз'));
}

Future<T> _guard<T>(Future<T> Function() f) async {
  try {
    return await f();
  } catch (e) {
    throw _failure(e);
  }
}

class SupabaseAuthService extends AuthService {
  SupabaseAuthService(this._c);

  final SupabaseClient _c;
  Account? _account;
  StreamSubscription<AuthState>? _sub;

  @override
  Account? get account => _account;

  Future<void> _start() async {
    _sub = _c.auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedOut) {
        _account = null;
        notifyListeners();
      }
    });
    if (_c.auth.currentUser != null) {
      try {
        await _loadProfile();
      } catch (_) {
        // Нет интернета при запуске: покажем то, что знаем из сохранённой сессии.
        final u = _c.auth.currentUser!;
        _account = Account(id: u.id, phone: _phoneOf(u));
      }
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  static String _phoneOf(User u) => normalizeKgPhone(u.phone ?? '') ?? (u.phone ?? '');

  Future<void> _loadProfile() async {
    final u = _c.auth.currentUser;
    if (u == null) {
      _account = null;
    } else {
      final row =
          await _c.from('profiles').select('first_name, last_name, consent_at, is_admin').eq('id', u.id).maybeSingle();
      _account = Account(
        id: u.id,
        phone: _phoneOf(u),
        firstName: (row?['first_name'] as String?) ?? '',
        lastName: (row?['last_name'] as String?) ?? '',
        hasConsent: row?['consent_at'] != null,
        isAdmin: row?['is_admin'] as bool? ?? false,
      );
    }
    notifyListeners();
  }

  @override
  Future<void> sendCode(String phone) => _guard(() => _c.auth.signInWithOtp(phone: phone));

  @override
  Future<void> verifyCode(String phone, String code) => _guard(() async {
        await _c.auth.verifyOTP(phone: phone, token: code.trim(), type: OtpType.sms);
        await _loadProfile();
      });

  @override
  Future<void> saveName({required String firstName, required String lastName, bool giveConsent = false}) =>
      _guard(() async {
        final u = _c.auth.currentUser;
        if (u == null) throw BackendFailure(t('Нужно войти', 'Кирүү керек'));
        await _c.from('profiles').update({
          'first_name': firstName.trim(),
          'last_name': lastName.trim(),
          if (giveConsent && !(_account?.hasConsent ?? false)) 'consent_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', u.id);
        await _loadProfile();
        catalogRevision.value++;
      });

  @override
  Future<void> signOut() => _guard(() async {
        try {
          await beforeSignOut?.call();
        } catch (_) {
          // Не помешает выйти: пуши на этот телефон отсеются, когда Firebase скажет, что он чужой.
        }
        await _c.auth.signOut();
        _account = null;
        notifyListeners();
      });

  @override
  Future<void> deleteAccount() => _guard(() async {
        await _c.functions.invoke('delete-account');
        // Сессия уже недействительна: аккаунта нет. Чистим её только на телефоне.
        await _c.auth.signOut(scope: SignOutScope.local);
        _account = null;
        notifyListeners();
        catalogRevision.value++;
      });
}

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);

OrderResponse _responseFromJson(Map<String, dynamic> j) => OrderResponse(
      id: (j['id'] as num).toInt(),
      orderId: (j['order_id'] as num).toInt(),
      executorId: j['executor_id'] as String,
      price: (j['price'] as num).toInt(),
      message: j['message'] as String,
      createdAt: DateTime.parse(j['created_at'] as String),
    );

Review _reviewFromJson(Map<String, dynamic> j) => Review(
      id: (j['id'] as num).toInt(),
      orderId: (j['order_id'] as num).toInt(),
      executorId: j['executor_id'] as String,
      rating: (j['rating'] as num).toInt(),
      text: (j['text'] as String?) ?? '',
      author: (j['author'] as String?) ?? '',
      reply: j['reply'] as String?,
      repliedAt: _date(j['replied_at']),
      createdAt: DateTime.parse(j['created_at'] as String),
      isMine: j['is_mine'] as bool? ?? false,
    );

const _photoBucket = 'work-photos';
const _orderPhotoBucket = 'order-photos';
const _listingPhotoBucket = 'listing-photos';
const _chatPhotoBucket = 'chat-photos';

/// Имя файла, которое нельзя угадать: 32 случайных шестнадцатеричных знака.
String _randomName() {
  final rnd = Random.secure();
  return [for (var i = 0; i < 16; i++) rnd.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
}

WorkPhoto _photo(SupabaseClient c, int id, String path) {
  final b = c.storage.from(_photoBucket);
  return WorkPhoto(id: id, path: path, url: b.getPublicUrl(path), thumbUrl: b.getPublicUrl(thumbPath(path)));
}

Executor _executorFromJson(SupabaseClient c, Map<String, dynamic> j) {
  List<int> ints(Object? v) => [for (final x in (v as List? ?? const [])) (x as num).toInt()];
  return Executor(
    id: j['id'] as String,
    firstName: (j['first_name'] as String?) ?? '',
    lastName: (j['last_name'] as String?) ?? '',
    kind: j['kind'] == 'brigade' ? ExecutorKind.brigade : ExecutorKind.master,
    brigadeSize: (j['brigade_size'] as num?)?.toInt(),
    about: (j['about'] as String?) ?? '',
    experienceYears: (j['experience_years'] as num?)?.toInt(),
    categoryIds: ints(j['category_ids']),
    coversCountry: j['covers_country'] == true,
    regionIds: ints(j['region_ids']),
    districtIds: ints(j['district_ids']),
    prices: [
      for (final p in (j['prices'] as List? ?? const []))
        PriceFrom(
          (p as Map)['title'] as String,
          (p['amount_som'] as num).toInt(),
          (p['unit'] as String?) ?? '',
        ),
    ],
    photoCount: (j['photo_count'] as num?)?.toInt() ?? 0,
    photos: [
      for (final p in (j['photos'] as List? ?? const []))
        _photo(c, ((p as Map)['id'] as num).toInt(), p['path'] as String),
    ],
    isActive: j['is_active'] as bool? ?? true,
    isVerified: j['is_verified'] as bool? ?? false,
    rating: (j['rating'] as num?)?.toDouble(),
    reviewsCount: (j['reviews_count'] as num?)?.toInt() ?? 0,
  );
}

class SupabaseCatalogRepo implements CatalogRepo {
  SupabaseCatalogRepo(this._c);

  final SupabaseClient _c;

  @override
  Future<List<CategoryGroup>> groups() => _guard(() async {
        final rows = await _c.from('category_groups').select().order('sort', ascending: true);
        return [for (final r in rows) CategoryGroup(r['id'] as String, r['name_ru'] as String, r['name_ky'] as String)];
      });

  @override
  Future<List<WorkCategory>> categories() => _guard(() async {
        final rows = await _c.from('categories').select().eq('is_active', true).order('sort', ascending: true);
        return [
          for (final r in rows)
            WorkCategory(
              (r['id'] as num).toInt(),
              r['group_id'] as String,
              r['name_ru'] as String,
              r['name_ky'] as String,
              r['icon'] as String,
            ),
        ];
      });

  @override
  // Справочник городов один и тот же на сервере и в приложении (lib/geo_data.dart): не качаем его.
  Future<List<District>> districts() async => kgPlaces;

  @override
  Future<List<Executor>> executors() => _guard(() async {
        final list = await _c.rpc<List<dynamic>>('catalog_list');
        return [for (final j in list) _executorFromJson(_c, Map<String, dynamic>.from(j as Map))];
      });

  @override
  Future<List<Listing>> listings() => _guard(() async {
        final list = await _c.rpc<List<dynamic>>('listings_list');
        return [for (final j in list) _listingFromJson(_c, Map<String, dynamic>.from(j as Map))];
      });
}

Listing _listingFromJson(SupabaseClient c, Map<String, dynamic> j) {
  final b = c.storage.from(_listingPhotoBucket);
  return Listing(
    id: (j['id'] as num).toInt(),
    executorId: j['executor_id'] as String,
    categoryId: (j['category_id'] as num).toInt(),
    title: j['title'] as String,
    description: (j['description'] as String?) ?? '',
    priceFrom: (j['price_from'] as num?)?.toInt(),
    unit: (j['unit'] as String?) ?? '',
    isActive: j['is_active'] as bool? ?? true,
    createdAt: DateTime.parse(j['created_at'] as String),
    updatedAt: DateTime.parse(j['updated_at'] as String),
    photos: [
      for (final p in (j['photos'] as List? ?? const []))
        WorkPhoto(
          id: ((p as Map)['id'] as num).toInt(),
          path: p['path'] as String,
          url: b.getPublicUrl(p['path'] as String),
          thumbUrl: b.getPublicUrl(thumbPath(p['path'] as String)),
        ),
    ],
  );
}

class SupabaseExecutorRepo implements ExecutorRepo {
  SupabaseExecutorRepo(this._c);

  final SupabaseClient _c;

  @override
  Future<Executor?> mine() => _guard(() async {
        final j = await _c.rpc<Map<String, dynamic>?>('my_executor');
        return j == null ? null : _executorFromJson(_c, j);
      });

  @override
  Future<Executor> saveMine(ExecutorDraft draft) => _guard(() async {
        final errors = validateExecutorDraft(draft);
        if (errors.isNotEmpty) throw BackendFailure(errors.first);
        final j = await _c.rpc<Map<String, dynamic>>('save_my_executor', params: {'payload': draft.toJson()});
        catalogRevision.value++;
        return _executorFromJson(_c, j);
      });

  @override
  Future<void> setActive(bool active) => _guard(() async {
        await _c.rpc<void>('set_my_executor_active', params: {'active': active});
        catalogRevision.value++;
      });

  @override
  Future<WorkPhoto> addPhoto(PreparedPhoto photo, {Future<void>? after}) => _guard(() async {
        final uid = _c.auth.currentUser?.id;
        if (uid == null) throw BackendFailure(t('Нужно войти', 'Кирүү керек'));
        final path = '$uid/${_randomName()}.jpg';
        final bucket = _c.storage.from(_photoBucket);
        const options = FileOptions(contentType: 'image/jpeg', cacheControl: '86400');
        try {
          // Ждёт обе загрузки, даже если одна упала: иначе уборка ниже пройдёт раньше второй.
          await Future.wait([
            bucket.uploadBinary(path, photo.full, fileOptions: options),
            bucket.uploadBinary(thumbPath(path), photo.thumb, fileOptions: options),
          ]);
          await after;
          final row = await _c.from('work_photos').insert({'executor_id': uid, 'path': path}).select('id').single();
          return _photo(_c, (row['id'] as num).toInt(), path);
        } catch (_) {
          // Загрузка оборвалась: не оставляем на сервере файлы, которых нет в анкете.
          try {
            await bucket.remove([path, thumbPath(path)]);
            await _c.from('work_photos').delete().eq('path', path);
          } catch (_) {}
          rethrow;
        }
      });

  // Сначала файлы, потом запись: если связь оборвётся, фото уже недоступно, а удаление можно повторить.
  @override
  Future<void> removePhoto(WorkPhoto photo) => _guard(() async {
        await _c.storage.from(_photoBucket).remove([photo.path, thumbPath(photo.path)]);
        await _c.from('work_photos').delete().eq('id', photo.id);
      });
}

class SupabaseOrderRepo implements OrderRepo {
  SupabaseOrderRepo(this._c);

  final SupabaseClient _c;

  StorageFileApi get _bucket => _c.storage.from(_orderPhotoBucket);

  /// Фото заказов в закрытом хранилище: ссылки на них временные, выдаются сервером пачкой.
  Future<List<Order>> _parse(List<Map<String, dynamic>> rows) async {
    final paths = <String>[
      for (final r in rows)
        for (final p in (r['photos'] as List? ?? const [])) ...[
          (p as Map)['path'] as String,
          thumbPath(p['path'] as String),
        ],
    ];
    final urls = <String, String>{};
    if (paths.isNotEmpty) {
      try {
        for (final s in (await _bucket.createSignedUrlsResult(paths, 6 * 3600)).whereType<SignedUrlSuccess>()) {
          urls[s.path] = s.signedUrl;
        }
      } on StorageException {
        // Без ссылок покажем штриховку вместо фото, но сам заказ не потеряем.
      }
    }
    return [for (final r in rows) _orderFromJson(r, urls)];
  }

  Order _orderFromJson(Map<String, dynamic> j, Map<String, String> urls) {
    final kind = BudgetKind.values.byName(j['budget_kind'] as String);
    final min = (j['budget_min'] as num?)?.toInt() ?? 0;
    final max = (j['budget_max'] as num?)?.toInt() ?? 0;
    return Order(
      id: (j['id'] as num).toInt(),
      customerId: j['customer_id'] as String,
      categoryId: (j['category_id'] as num).toInt(),
      description: j['description'] as String,
      districtId: (j['district_id'] as num).toInt(),
      budget: switch (kind) {
        BudgetKind.fixed => Budget.fixed(min),
        BudgetKind.range => Budget.range(min, max),
        BudgetKind.offer => const Budget.offer(),
      },
      isUrgent: j['is_urgent'] as bool? ?? false,
      isDirect: j['is_direct'] as bool? ?? false,
      targetExecutorId: j['target_executor_id'] as String?,
      status: OrderStatus.values.asNameMap()[j['status']] ?? OrderStatus.cancelled,
      createdAt: DateTime.parse(j['created_at'] as String),
      selectedExecutorId: j['selected_executor_id'] as String?,
      selectedAt: _date(j['selected_at']),
      closedAt: _date(j['closed_at']),
      responsesCount: (j['responses_count'] as num?)?.toInt() ?? 0,
      review: j['review'] == null ? null : _reviewFromJson(Map<String, dynamic>.from(j['review'] as Map)),
      photos: [
        for (final p in (j['photos'] as List? ?? const []))
          WorkPhoto(
            id: ((p as Map)['id'] as num).toInt(),
            path: p['path'] as String,
            url: urls[p['path']],
            thumbUrl: urls[thumbPath(p['path'] as String)],
          ),
      ],
    );
  }

  @override
  Future<List<Order>> mine() => _guard(() async {
        final list = await _c.rpc<List<dynamic>>('my_orders');
        return _parse([for (final j in list) Map<String, dynamic>.from(j as Map)]);
      });

  @override
  Future<Order> save(OrderDraft draft) => _guard(() async {
        final errors = validateOrderDraft(draft);
        if (errors.isNotEmpty) throw BackendFailure(errors.first);
        final j = await _c.rpc<Map<String, dynamic>>('save_order', params: {'payload': draft.toJson()});
        return (await _parse([j])).single;
      });

  @override
  Future<void> cancel(int orderId) => _guard(() => _c.rpc<void>('cancel_order', params: {'order_id': orderId}));

  @override
  Future<List<(OrderResponse, Executor)>> responses(int orderId) => _guard(() async {
        final list = await _c.rpc<List<dynamic>>('order_responses', params: {'order_id': orderId});
        return [
          for (final j in list)
            (
              _responseFromJson(Map<String, dynamic>.from(j as Map)),
              _executorFromJson(_c, Map<String, dynamic>.from(j['executor'] as Map)),
            ),
        ];
      });

  @override
  Future<Order> select(int orderId, String executorId) => _guard(() async {
        final j = await _c.rpc<Map<String, dynamic>>(
          'select_executor',
          params: {'order_id': orderId, 'executor_id': executorId},
        );
        return (await _parse([j])).single;
      });

  @override
  Future<Order> close(int orderId) => _guard(() async {
        final j = await _c.rpc<Map<String, dynamic>>('close_order', params: {'order_id': orderId});
        return (await _parse([j])).single;
      });

  @override
  Future<Contact> contact(int orderId) => _guard(() async {
        final j = await _c.rpc<Map<String, dynamic>>('order_contact', params: {'order_id': orderId});
        return Contact(
          firstName: (j['first_name'] as String?) ?? '',
          lastName: (j['last_name'] as String?) ?? '',
          phone: normalizeContactPhone((j['phone'] as String?) ?? ''),
        );
      });

  @override
  Future<void> setPoint(int orderId, GeoPoint? point) => _guard(() async {
        await _c.rpc<void>('set_order_point', params: {'order_id': orderId, 'lat': point?.lat, 'lng': point?.lng});
      });

  @override
  Future<GeoPoint?> point(int orderId) => _guard(() async {
        final j = await _c.rpc<Map<String, dynamic>?>('order_point', params: {'order_id': orderId});
        if (j == null) return null;
        return (lat: (j['lat'] as num).toDouble(), lng: (j['lng'] as num).toDouble());
      });

  @override
  Future<WorkPhoto> addPhoto(int orderId, PreparedPhoto photo, {Future<void>? after}) => _guard(() async {
        final uid = _c.auth.currentUser?.id;
        if (uid == null) throw BackendFailure(t('Нужно войти', 'Кирүү керек'));
        final path = '$uid/$orderId/${_randomName()}.jpg';
        const options = FileOptions(contentType: 'image/jpeg');
        try {
          await Future.wait([
            _bucket.uploadBinary(path, photo.full, fileOptions: options),
            _bucket.uploadBinary(thumbPath(path), photo.thumb, fileOptions: options),
          ]);
          await after;
          final row = await _c.from('order_photos').insert({'order_id': orderId, 'path': path}).select('id').single();
          return WorkPhoto(id: (row['id'] as num).toInt(), path: path);
        } catch (_) {
          try {
            await _bucket.remove([path, thumbPath(path)]);
            await _c.from('order_photos').delete().eq('path', path);
          } catch (_) {}
          rethrow;
        }
      });

  @override
  Future<void> removePhoto(WorkPhoto photo) => _guard(() async {
        await _bucket.remove([photo.path, thumbPath(photo.path)]);
        await _c.from('order_photos').delete().eq('id', photo.id);
      });
}

class SupabaseListingRepo implements ListingRepo {
  SupabaseListingRepo(this._c);

  final SupabaseClient _c;

  StorageFileApi get _bucket => _c.storage.from(_listingPhotoBucket);

  @override
  Future<List<Listing>> mine() => _guard(() async {
        final list = await _c.rpc<List<dynamic>>('my_listings');
        return [for (final j in list) _listingFromJson(_c, Map<String, dynamic>.from(j as Map))];
      });

  @override
  Future<Listing> save(ListingDraft draft) => _guard(() async {
        final j = await _c.rpc<Map<String, dynamic>>('save_listing', params: {'payload': draft.toJson()});
        catalogRevision.value++;
        return _listingFromJson(_c, j);
      });

  // Сначала файлы, потом запись: так фото не останутся в сети без объявления.
  @override
  Future<void> delete(Listing listing) => _guard(() async {
        final paths = [
          for (final p in listing.photos) ...[p.path, thumbPath(p.path)]
        ];
        if (paths.isNotEmpty) await _bucket.remove(paths);
        await _c.rpc<void>('delete_listing', params: {'listing_id': listing.id});
        catalogRevision.value++;
      });

  @override
  Future<WorkPhoto> addPhoto(int listingId, PreparedPhoto photo, {Future<void>? after}) => _guard(() async {
        final uid = _c.auth.currentUser?.id;
        if (uid == null) throw BackendFailure(t('Нужно войти', 'Кирүү керек'));
        final path = '$uid/$listingId/${_randomName()}.jpg';
        const options = FileOptions(contentType: 'image/jpeg', cacheControl: '86400');
        try {
          await Future.wait([
            _bucket.uploadBinary(path, photo.full, fileOptions: options),
            _bucket.uploadBinary(thumbPath(path), photo.thumb, fileOptions: options),
          ]);
          await after;
          final row =
              await _c.from('listing_photos').insert({'listing_id': listingId, 'path': path}).select('id').single();
          return WorkPhoto(
            id: (row['id'] as num).toInt(),
            path: path,
            url: _bucket.getPublicUrl(path),
            thumbUrl: _bucket.getPublicUrl(thumbPath(path)),
          );
        } catch (_) {
          try {
            await _bucket.remove([path, thumbPath(path)]);
            await _c.from('listing_photos').delete().eq('path', path);
          } catch (_) {}
          rethrow;
        }
      });

  @override
  Future<void> removePhoto(WorkPhoto photo) => _guard(() async {
        await _bucket.remove([photo.path, thumbPath(photo.path)]);
        await _c.from('listing_photos').delete().eq('id', photo.id);
      });
}

class SupabaseResponseRepo implements ResponseRepo {
  SupabaseResponseRepo(this._c, this._orders);

  final SupabaseClient _c;

  /// Разбирает заказы вместе с временными ссылками на фото.
  final SupabaseOrderRepo _orders;

  @override
  Future<List<FeedItem>> feed() => _guard(() async {
        final rows = [for (final j in await _c.rpc<List<dynamic>>('order_feed')) Map<String, dynamic>.from(j as Map)];
        final orders = await _orders._parse(rows);
        return [
          for (var i = 0; i < rows.length; i++)
            (
              order: orders[i],
              mine: rows[i]['my_response'] == null
                  ? null
                  : _responseFromJson(Map<String, dynamic>.from(rows[i]['my_response'] as Map)),
            ),
        ];
      });

  @override
  Future<List<(OrderResponse, Order)>> mine() => _guard(() async {
        final rows = [for (final j in await _c.rpc<List<dynamic>>('my_responses')) Map<String, dynamic>.from(j as Map)];
        final orders = await _orders._parse([for (final r in rows) Map<String, dynamic>.from(r['order'] as Map)]);
        return [for (var i = 0; i < rows.length; i++) (_responseFromJson(rows[i]), orders[i])];
      });

  @override
  Future<OrderResponse> send(ResponseDraft draft) => _guard(() async {
        final errors = validateResponse(draft);
        if (errors.isNotEmpty) throw BackendFailure(errors.first);
        final j = await _c.rpc<Map<String, dynamic>>('send_response', params: {'payload': draft.toJson()});
        responsesRevision.value++;
        return _responseFromJson(j);
      });

  @override
  Future<void> withdraw(int orderId) => _guard(() async {
        await _c.rpc<void>('withdraw_response', params: {'order_id': orderId});
        responsesRevision.value++;
      });
}

class SupabaseNoticeRepo implements NoticeRepo {
  SupabaseNoticeRepo(this._c);

  final SupabaseClient _c;
  RealtimeChannel? _channel;

  @override
  Future<List<Notice>> list() => _guard(() async {
        final list = await _c.rpc<List<dynamic>>('my_notifications');
        return [
          for (final j in list)
            if (noticeKindNames[(j as Map)['kind']] case final kind?)
              Notice(
                id: (j['id'] as num).toInt(),
                kind: kind,
                orderId: (j['order_id'] as num?)?.toInt(),
                title: j['title'] as String,
                body: (j['body'] as String?) ?? '',
                isRead: j['read'] as bool? ?? false,
                createdAt: DateTime.parse(j['created_at'] as String),
              ),
        ];
      });

  @override
  Future<void> markRead(int upToId) => _guard(() => _c.rpc<void>('mark_notifications_read', params: {'up_to': upToId}));

  /// Новые записи приходят сразу, пока приложение открыто. Сервер шлёт только свои: действует правило доступа.
  @override
  void watch(String? userId, void Function() onChange) {
    final old = _channel;
    _channel = null;
    if (old != null) _c.removeChannel(old);
    if (userId == null) return;
    _channel = _c
        .channel('notices-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: userId),
          callback: (_) => onChange(),
        )
        .subscribe();
  }

  @override
  Future<void> registerDevice(String token, String platform) =>
      _guard(() => _c.rpc<void>('register_device', params: {'token': token, 'platform': platform}));

  @override
  Future<void> unregisterDevice(String token) =>
      _guard(() => _c.rpc<void>('unregister_device', params: {'token': token}));
}

class SupabaseReviewRepo implements ReviewRepo {
  SupabaseReviewRepo(this._c);

  final SupabaseClient _c;

  @override
  Future<List<Review>> forExecutor(String executorId) => _guard(() async {
        final list = await _c.rpc<List<dynamic>>('executor_reviews', params: {'executor_id': executorId});
        return [for (final j in list) _reviewFromJson(Map<String, dynamic>.from(j as Map))];
      });

  @override
  Future<Review> leave(int orderId, int rating, String text) => _guard(() async {
        final errors = validateReview(rating, text);
        if (errors.isNotEmpty) throw BackendFailure(errors.first);
        final j = await _c.rpc<Map<String, dynamic>>(
          'leave_review',
          params: {'order_id': orderId, 'rating': rating, 'body': text.trim()},
        );
        catalogRevision.value++; // рейтинг мастера изменился
        return _reviewFromJson(j);
      });

  @override
  Future<Review> reply(int reviewId, String text) => _guard(() async {
        final errors = validateReply(text);
        if (errors.isNotEmpty) throw BackendFailure(errors.first);
        final j = await _c.rpc<Map<String, dynamic>>(
          'reply_review',
          params: {'review_id': reviewId, 'reply': text.trim()},
        );
        return _reviewFromJson(j);
      });

  @override
  Future<void> report(int reviewId, ReportReason reason, {String comment = ''}) => _guard(() => _c.rpc<void>(
        'report_review',
        params: {'review_id': reviewId, 'reason': reportReasonCodes[reason], 'comment': comment.trim()},
      ));
}

class SupabaseChatRepo implements ChatRepo {
  SupabaseChatRepo(this._c);

  final SupabaseClient _c;
  RealtimeChannel? _channel;

  StorageFileApi get _bucket => _c.storage.from(_chatPhotoBucket);

  ChatMessage _message(Map<String, dynamic> j, [Map<String, String> urls = const {}]) {
    final path = j['photo_path'] as String?;
    return ChatMessage(
      id: (j['id'] as num).toInt(),
      orderId: (j['order_id'] as num).toInt(),
      senderId: j['sender_id'] as String,
      text: (j['text'] as String?) ?? '',
      photo: path == null
          ? null
          : WorkPhoto(id: (j['id'] as num).toInt(), path: path, url: urls[path], thumbUrl: urls[thumbPath(path)]),
      readAt: _date(j['read_at']),
      createdAt: DateTime.parse(j['created_at'] as String),
    );
  }

  @override
  Future<List<ChatSummary>> chats() => _guard(() async {
        final list = await _c.rpc<List<dynamic>>('my_chats');
        return [
          for (final raw in list)
            if (Map<String, dynamic>.from(raw as Map) case final j)
              ChatSummary(
                orderId: (j['order_id'] as num).toInt(),
                categoryId: (j['category_id'] as num).toInt(),
                description: (j['description'] as String?) ?? '',
                status: OrderStatus.values.asNameMap()[j['status']] ?? OrderStatus.cancelled,
                iAmCustomer: j['i_am_customer'] as bool? ?? false,
                otherName: (j['other_name'] as String?) ?? '',
                last: j['last'] == null ? null : _message(Map<String, dynamic>.from(j['last'] as Map)),
                unread: (j['unread'] as num?)?.toInt() ?? 0,
                sortAt: DateTime.parse(j['sort_at'] as String),
              ),
        ];
      });

  /// Фото в закрытом хранилище: ссылки временные, выдаются сервером пачкой на 6 часов.
  @override
  Future<List<ChatMessage>> messages(int orderId) => _guard(() async {
        final rows = [
          for (final j in await _c.rpc<List<dynamic>>('chat_messages', params: {'order_id': orderId}))
            Map<String, dynamic>.from(j as Map),
        ];
        final paths = [
          for (final r in rows)
            if (r['photo_path'] case final String p) ...[p, thumbPath(p)],
        ];
        final urls = <String, String>{};
        if (paths.isNotEmpty) {
          try {
            for (final s in (await _bucket.createSignedUrlsResult(paths, 6 * 3600)).whereType<SignedUrlSuccess>()) {
              urls[s.path] = s.signedUrl;
            }
          } on StorageException {
            // Без ссылок покажем штриховку вместо фото, но переписку не потеряем.
          }
        }
        return [for (final r in rows) _message(r, urls)];
      });

  @override
  Future<ChatMessage> send(int orderId, String text, {PreparedPhoto? photo}) => _guard(() async {
        final errors = validateMessage(text, hasPhoto: photo != null);
        if (errors.isNotEmpty) throw BackendFailure(errors.first);
        final uid = _c.auth.currentUser?.id;
        if (uid == null) throw BackendFailure(t('Нужно войти', 'Кирүү керек'));
        String? path;
        if (photo != null) {
          path = '$uid/$orderId/${_randomName()}.jpg';
          const options = FileOptions(contentType: 'image/jpeg');
          await Future.wait([
            _bucket.uploadBinary(path, photo.full, fileOptions: options),
            _bucket.uploadBinary(thumbPath(path), photo.thumb, fileOptions: options),
          ]);
        }
        try {
          final j = await _c.rpc<Map<String, dynamic>>(
            'send_message',
            params: {'order_id': orderId, 'body': text.trim(), 'photo_path': path},
          );
          final m = _message(j);
          // Только что отправленное фото показываем из памяти, не скачивая.
          return photo == null
              ? m
              : ChatMessage(
                  id: m.id,
                  orderId: m.orderId,
                  senderId: m.senderId,
                  text: m.text,
                  createdAt: m.createdAt,
                  photo: WorkPhoto(id: m.id, path: path!, bytes: photo.full, thumbBytes: photo.thumb),
                );
        } catch (_) {
          if (path != null) {
            try {
              await _bucket.remove([path, thumbPath(path)]);
            } catch (_) {}
          }
          rethrow;
        }
      });

  @override
  Future<void> markRead(int orderId) => _guard(() => _c.rpc<void>('mark_chat_read', params: {'order_id': orderId}));

  @override
  Future<void> report(int messageId, ReportReason reason) => _guard(() => _c.rpc<void>(
        'report_message',
        params: {'message_id': messageId, 'reason': reportReasonCodes[reason], 'comment': ''},
      ));

  @override
  void watch(int? orderId, void Function() onChange) {
    final old = _channel;
    _channel = null;
    if (old != null) _c.removeChannel(old);
    if (orderId == null) return;
    _channel = _c
        .channel('chat-$orderId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'order_id', value: orderId),
          callback: (_) => onChange(),
        )
        .subscribe();
  }
}

class SupabaseAdminRepo implements AdminRepo {
  SupabaseAdminRepo(this._c);

  final SupabaseClient _c;

  /// Разбирает заказы из админки так же, как «Мои заказы» (фото по временным ссылкам).
  late final SupabaseOrderRepo _orders = SupabaseOrderRepo(_c);

  List<Map<String, dynamic>> _rows(List<dynamic> list) => [for (final j in list) Map<String, dynamic>.from(j as Map)];

  @override
  Future<Map<String, int>> stats() => _guard(() async {
        final j = await _c.rpc<Map<String, dynamic>>('admin_stats');
        return {for (final e in j.entries) e.key: (e.value as num?)?.toInt() ?? 0};
      });

  @override
  Future<List<AdminReport>> reports({bool onlyNew = true}) => _guard(() async {
        final list = _rows(await _c.rpc<List<dynamic>>('admin_reports', params: {'only_new': onlyNew}));
        return [
          for (final j in list)
            AdminReport(
              targetKind: j['target_kind'] as String,
              targetId: (j['target_id'] as num).toInt(),
              count: (j['count'] as num).toInt(),
              reasons: [for (final r in (j['reasons'] as List? ?? const [])) '$r'],
              comments: [for (final r in (j['comments'] as List? ?? const [])) '$r'],
              status: j['status'] as String,
              lastAt: DateTime.parse(j['last_at'] as String),
              text: (j['text'] as String?) ?? '',
              rating: (j['rating'] as num?)?.toInt(),
              hasPhoto: j['has_photo'] as bool? ?? false,
              hidden: j['hidden'] as bool? ?? false,
              authorId: j['author_id'] as String?,
              authorName: (j['author_name'] as String?) ?? '',
              authorBlocked: j['author_blocked'] as bool? ?? false,
            ),
        ];
      });

  @override
  Future<void> resolve(AdminReport r, {required bool hide, bool block = false}) => _guard(() async {
        await _c.rpc<void>('admin_resolve_report', params: {
          'target_kind': r.targetKind,
          'target_id': r.targetId,
          'action': hide ? 'hide' : 'dismiss',
          'block_author': block,
        });
        catalogRevision.value++; // рейтинг мастера мог измениться
      });

  @override
  Future<List<AdminUser>> users(String query) => _guard(() async {
        final list = _rows(await _c.rpc<List<dynamic>>('admin_users', params: {'query': query.trim()}));
        return [
          for (final j in list)
            AdminUser(
              id: j['id'] as String,
              name: (j['name'] as String?) ?? '',
              phone: normalizeContactPhone((j['phone'] as String?) ?? ''),
              isBlocked: j['is_blocked'] as bool? ?? false,
              isAdmin: j['is_admin'] as bool? ?? false,
              isExecutor: j['is_executor'] as bool? ?? false,
              orders: (j['orders'] as num?)?.toInt() ?? 0,
              reports: (j['reports'] as num?)?.toInt() ?? 0,
              createdAt: DateTime.parse(j['created_at'] as String),
            ),
        ];
      });

  @override
  Future<void> setBlocked(String userId, bool blocked) => _guard(() async {
        await _c.rpc<void>('admin_set_blocked', params: {'user_id': userId, 'blocked': blocked});
        catalogRevision.value++;
      });

  @override
  Future<List<AdminOrder>> orders({bool onlyHidden = false}) => _guard(() async {
        final rows = _rows(await _c.rpc<List<dynamic>>('admin_orders', params: {'only_hidden': onlyHidden}));
        final parsed = await _orders._parse(rows);
        return [
          for (var i = 0; i < rows.length; i++)
            AdminOrder(
              order: parsed[i],
              hidden: rows[i]['is_hidden'] as bool? ?? false,
              customerName: (rows[i]['customer_name'] as String?) ?? '',
            ),
        ];
      });

  @override
  Future<void> setOrderHidden(int orderId, bool hidden) =>
      _guard(() => _c.rpc<void>('admin_set_order_hidden', params: {'order_id': orderId, 'hidden': hidden}));

  @override
  Future<List<AdminCategory>> categories() => _guard(() async {
        final list = _rows(await _c.rpc<List<dynamic>>('admin_categories'));
        return [
          for (final j in list)
            AdminCategory(
              id: (j['id'] as num).toInt(),
              groupId: j['group_id'] as String,
              name: j['name_ru'] as String,
              icon: (j['icon'] as String?) ?? 'tool',
              isActive: j['is_active'] as bool? ?? true,
              executors: (j['executors'] as num?)?.toInt() ?? 0,
              orders: (j['orders'] as num?)?.toInt() ?? 0,
            ),
        ];
      });

  @override
  Future<void> setCategoryActive(int categoryId, bool active) => _guard(() async {
        await _c.rpc<void>('admin_set_category_active', params: {'category_id': categoryId, 'active': active});
        catalogRevision.value++;
      });
}

/// Магазины: читать — shop_list(), админке — admin_* (права проверяет база).
class SupabaseShopRepo implements ShopRepo {
  SupabaseShopRepo(this._c);

  final SupabaseClient _c;

  List<Shop> _parse(List<dynamic> list) => [for (final j in list) shopFromJson(Map<String, dynamic>.from(j as Map))];

  @override
  Future<List<Shop>> shops() => _guard(() async => _parse(await _c.rpc<List<dynamic>>('shop_list')));

  @override
  Future<List<Shop>> adminShops() => _guard(() async => _parse(await _c.rpc<List<dynamic>>('admin_shops')));

  @override
  Future<int> save(ShopDraft d) => _guard(() async {
        final id = await _c.rpc<num>('admin_save_shop', params: {'payload': d.toJson()});
        return id.toInt();
      });

  @override
  Future<void> setActive(int shopId, bool active) =>
      _guard(() => _c.rpc<void>('admin_set_shop_active', params: {'shop_id': shopId, 'active': active}));

  @override
  Future<void> delete(int shopId) => _guard(() => _c.rpc<void>('admin_delete_shop', params: {'shop_id': shopId}));
}
