// Демо-сервер: всё в памяти телефона, сбрасывается при перезапуске.
// Код входа всегда 123456.

import 'backend.dart';
import 'admin_logic.dart';
import 'chat_logic.dart';
import 'demo_data.dart';
import 'l10n.dart';
import 'geo.dart';
import 'listing_logic.dart';
import 'models.dart';
import 'order_logic.dart';
import 'photo_logic.dart';
import 'profile_logic.dart';
import 'response_logic.dart';
import 'review_logic.dart';
import 'shop_logic.dart';

const _demoCode = '123456';

/// Собирает демо-сервер из трёх частей, которые знают друг о друге.
class DemoBackend {
  DemoBackend() {
    executors = DemoExecutorRepo(auth);
    listings = DemoListingRepo(auth, executors);
    catalog = DemoCatalogRepo(executors, listings, moderation);
    orders = DemoOrderRepo(auth, executors, notices)..mod = moderation;
    responses = DemoResponseRepo(orders);
    reviews = DemoReviewRepo(orders, moderation);
    chats = DemoChatRepo(orders, moderation);
    admin = DemoAdminRepo(this);
    auth.onDeleted = () {
      executors.clear();
      orders.clear();
      listings.clear();
      notices.clear();
      chats.clear();
    };
  }

  final DemoAuth auth = DemoAuth();
  late final DemoExecutorRepo executors;
  late final DemoCatalogRepo catalog;
  late final DemoOrderRepo orders;
  late final DemoListingRepo listings;
  late final DemoResponseRepo responses;
  final DemoNoticeRepo notices = DemoNoticeRepo();
  late final DemoReviewRepo reviews;
  late final DemoChatRepo chats;
  late final DemoAdminRepo admin;
  late final DemoShopRepo shops = DemoShopRepo(auth);

  /// Решения админа в демо: кто заблокирован, что скрыто, какие категории выключены, жалобы.
  final DemoModeration moderation = DemoModeration();
}

class DemoModeration {
  final Set<String> blocked = {};
  final Set<int> hiddenOrders = {};
  final Set<int> hiddenReviews = {};
  final Set<int> hiddenMessages = {};
  final Set<int> inactiveCategories = {};

  /// Жалобы: (вид, номер, причина, когда), и итог по каждой цели.
  final List<(String, int, String, DateTime)> reports = [];
  final Map<(String, int), String> status = {};

  void report(String kind, int id, String reason) {
    reports.add((kind, id, reason, DateTime.now()));
    status[(kind, id)] = 'new';
  }
}

class DemoAuth extends AuthService {
  Account? _account;

  /// Что сделать при удалении аккаунта: стереть анкету мастера.
  void Function()? onDeleted;

  @override
  Account? get account => _account;

  @override
  String? get demoCode => _demoCode;

  @override
  Future<void> sendCode(String phone) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }

  @override
  Future<void> verifyCode(String phone, String code) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (code.trim() != _demoCode)
      throw BackendFailure(t('Неверный код. В демо-режиме код 123456', 'Код туура эмес. Демо режимде код 123456'));
    // В демо вы ещё и администратор: так можно посмотреть админку.
    _account = Account(id: 'me', phone: phone, isAdmin: true);
    notifyListeners();
  }

  @override
  Future<void> saveName({required String firstName, required String lastName, bool giveConsent = false}) async {
    final a = _account;
    if (a == null) throw BackendFailure(t('Нужно войти', 'Кирүү керек'));
    _account = Account(
      id: a.id,
      phone: a.phone,
      firstName: firstName.trim(),
      lastName: lastName.trim(),
      hasConsent: a.hasConsent || giveConsent,
      isAdmin: a.isAdmin,
    );
    notifyListeners();
    catalogRevision.value++;
  }

  @override
  Future<void> signOut() async {
    _account = null;
    notifyListeners();
  }

  @override
  Future<void> deleteAccount() async {
    _account = null;
    onDeleted?.call();
    notifyListeners();
    catalogRevision.value++;
  }
}

class DemoExecutorRepo implements ExecutorRepo {
  DemoExecutorRepo(this._auth);

  final DemoAuth _auth;
  Executor? _mine;

  /// Рейтинг моей анкеты: в демо его выставляет DemoOrderRepo, когда заказчик оставляет отзыв.
  double? rating;
  int reviewsCount = 0;
  final List<WorkPhoto> _photos = [];
  int _nextPhotoId = 1;

  void clear() {
    _mine = null;
    _photos.clear();
    rating = null;
    reviewsCount = 0;
  }

  /// Анкета с текущим именем из аккаунта, чтобы смена имени сразу была видна в каталоге.
  Executor? get current {
    final m = _mine;
    if (m == null) return null;
    final a = _auth.account;
    return Executor(
      id: m.id,
      firstName: a?.firstName ?? m.firstName,
      lastName: a?.lastName ?? m.lastName,
      kind: m.kind,
      brigadeSize: m.brigadeSize,
      categoryIds: m.categoryIds,
      coversCountry: m.coversCountry,
      regionIds: m.regionIds,
      districtIds: m.districtIds,
      experienceYears: m.experienceYears,
      about: m.about,
      prices: m.prices,
      photoCount: _photos.length,
      photos: List.of(_photos),
      isActive: m.isActive,
      rating: rating,
      reviewsCount: reviewsCount,
    );
  }

  @override
  Future<Executor?> mine() async => current;

  @override
  Future<Executor> saveMine(ExecutorDraft d) async {
    final a = _auth.account;
    if (a == null) throw BackendFailure(t('Нужно войти', 'Кирүү керек'));
    final errors = validateExecutorDraft(d);
    if (errors.isNotEmpty) throw BackendFailure(errors.first);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _mine = Executor(
      id: a.id,
      firstName: a.firstName,
      lastName: a.lastName,
      kind: d.kind,
      brigadeSize: d.kind == ExecutorKind.brigade ? d.brigadeSize : null,
      categoryIds: d.categoryIds.toList()..sort(),
      coversCountry: d.area.normalized().country,
      regionIds: d.area.normalized().regions.toList()..sort(),
      districtIds: d.area.normalized().cities.toList()..sort(),
      experienceYears: d.experienceYears,
      about: d.about.trim(),
      prices: [for (final p in d.prices) PriceFrom(p.title.trim(), p.amountSom, p.unit.trim())],
      isActive: d.isActive,
    );
    catalogRevision.value++;
    return current!;
  }

  @override
  Future<void> setActive(bool active) async {
    final m = _mine;
    if (m == null) return;
    await saveMine(ExecutorDraft.from(m)..isActive = active);
  }

  @override
  Future<WorkPhoto> addPhoto(PreparedPhoto photo, {Future<void>? after}) async {
    await after;
    if (_mine == null) throw BackendFailure(t('Сначала сохраните анкету', 'Адегенде анкетаны сактаңыз'));
    if (_photos.length >= maxPhotos)
      throw BackendFailure(t('Не больше $maxPhotos фото', '$maxPhotos сүрөттөн ашпасын'));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final p = WorkPhoto(id: _nextPhotoId++, bytes: photo.full, thumbBytes: photo.thumb);
    _photos.add(p);
    return p;
  }

  @override
  Future<void> removePhoto(WorkPhoto photo) async => _photos.removeWhere((p) => p.id == photo.id);
}

class DemoCatalogRepo implements CatalogRepo {
  DemoCatalogRepo(this._executors, this._listings, this._mod);

  final DemoExecutorRepo _executors;
  final DemoListingRepo _listings;
  final DemoModeration _mod;

  @override
  Future<List<CategoryGroup>> groups() async => demoGroups;

  @override
  Future<List<WorkCategory>> categories() async => [
        for (final c in demoCategories)
          if (!_mod.inactiveCategories.contains(c.id)) c
      ];

  @override
  Future<List<District>> districts() async => demoDistricts;

  @override
  Future<List<Executor>> executors() async => [
        for (final e in demoExecutors)
          if (!_mod.blocked.contains(e.id)) e,
        if (_executors.current case final m?) m,
      ];

  @override
  Future<List<Listing>> listings() async => [...demoListings, ..._listings.all];
}

class DemoOrderRepo implements OrderRepo {
  DemoOrderRepo(this._auth, this._executors, this._notices);

  final DemoAuth _auth;
  final DemoExecutorRepo _executors;
  final DemoNoticeRepo _notices;

  /// Решения админа: скрытые заказы и заблокированные заказчики пропадают из ленты.
  DemoModeration mod = DemoModeration();

  /// Все заказы демо-города: мои и выдуманных заказчиков.
  final List<Order> _orders = demoForeignOrders(DateTime.now());
  final List<OrderResponse> _responses = [];
  final List<Review> _reviews = demoSampleReviews(DateTime.now());
  int _nextReviewId = 1;
  int _nextId = 1;
  int _nextPhotoId = 1;
  int _nextResponseId = 1;

  /// Ускоряет демо в тестах: 0 — выдуманные люди отвечают сразу.
  Duration delay = const Duration(seconds: 2);

  void clear() {
    final uid = _auth.account?.id;
    _orders.removeWhere((o) => o.customerId == uid || o.customerId == 'me');
    _responses.removeWhere((r) => r.executorId == uid || r.executorId == 'me');
    _reviews.removeWhere((r) => r.executorId == 'me' || r.isMine);
    // Чужие заказы, где выбрали меня, снова открыты.
    for (var i = 0; i < _orders.length; i++) {
      if (_orders[i].selectedExecutorId == 'me')
        _orders[i] = _copy(_orders[i], status: OrderStatus.open, unselect: true);
    }
  }

  String get _uid {
    final a = _auth.account;
    if (a == null) throw BackendFailure(t('Нужно войти', 'Кирүү керек'));
    return a.id;
  }

  int _index(int id) {
    final i = _orders.indexWhere((o) => o.id == id);
    if (i < 0) throw BackendFailure(t('Заказ не найден', 'Буйрутма табылган жок'));
    return i;
  }

  List<Executor> get _allExecutors => [...demoExecutors, if (_executors.current case final m?) m];

  Order _copy(
    Order o, {
    OrderStatus? status,
    List<WorkPhoto>? photos,
    OrderDraft? d,
    String? selected,
    bool unselect = false,
    DateTime? closedAt,
  }) =>
      Order(
        id: o.id,
        customerId: o.customerId,
        categoryId: d?.categoryId ?? o.categoryId,
        description: d?.description.trim() ?? o.description,
        districtId: d?.districtId ?? o.districtId,
        budget: d?.budget ?? o.budget,
        isUrgent: d?.isUrgent ?? o.isUrgent,
        isDirect: o.isDirect,
        targetExecutorId: o.targetExecutorId,
        status: status ?? o.status,
        createdAt: o.createdAt,
        photos: photos ?? o.photos,
        selectedExecutorId: unselect ? null : selected ?? o.selectedExecutorId,
        selectedAt: unselect ? null : (selected != null ? DateTime.now() : o.selectedAt),
        closedAt: closedAt ?? o.closedAt,
      );

  /// Заказ с числом откликов, как его отдаёт сервер.
  Order view(Order o) {
    final n = _responses.where((r) => r.orderId == o.id).length;
    return Order(
      id: o.id,
      customerId: o.customerId,
      categoryId: o.categoryId,
      description: o.description,
      districtId: o.districtId,
      budget: o.budget,
      isUrgent: o.isUrgent,
      isDirect: o.isDirect,
      targetExecutorId: o.targetExecutorId,
      status: o.status,
      createdAt: o.createdAt,
      photos: o.photos,
      selectedExecutorId: o.selectedExecutorId,
      selectedAt: o.selectedAt,
      closedAt: o.closedAt,
      responsesCount: n,
      review: _reviews.where((r) => r.orderId == o.id).firstOrNull,
    );
  }

  Order _mineOrThrow(int id) {
    final o = _orders[_index(id)];
    if (o.customerId != _uid) throw BackendFailure(t('Заказ не найден', 'Буйрутма табылган жок'));
    return o;
  }

  /// Экраны и «Мои заказы» перечитывают данные по этому сигналу (см. initBackend).
  void _changed() => responsesRevision.value++;

  @override
  Future<List<Order>> mine() async {
    final uid = _auth.account?.id;
    return [
      for (final o in _orders.reversed)
        if (o.customerId == uid) view(o)
    ];
  }

  @override
  Future<Order> save(OrderDraft d) async {
    final uid = _uid;
    final errors = validateOrderDraft(d);
    if (errors.isNotEmpty) throw BackendFailure(errors.first);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final id = d.id;
    if (id == null) {
      if (_orders.where((o) => o.customerId == uid && o.isOpen).length >= 10) {
        throw BackendFailure(t('Открыто уже 10 заказов. Отмените ненужные, чтобы создать новый',
            '10 буйрутма ачык турат. Жаңысын түзүү үчүн керексиздерин жокко чыгарыңыз'));
      }
      final o = Order(
        id: _nextId++,
        customerId: uid,
        categoryId: d.categoryId!,
        description: d.description.trim(),
        districtId: d.districtId!,
        budget: d.budget,
        isUrgent: d.isUrgent,
        isDirect: d.targetExecutorId != null,
        targetExecutorId: d.targetExecutorId,
        createdAt: DateTime.now(),
      );
      _orders.add(o);
      _autoRespond(o);
      return view(o);
    }
    final i = _index(id);
    if (_orders[i].customerId != uid || !_orders[i].isOpen) {
      throw BackendFailure(t('Этот заказ уже нельзя изменить', 'Бул буйрутманы мындан ары өзгөртүүгө болбойт'));
    }
    return view(_orders[i] = _copy(_orders[i], d: d));
  }

  /// Выдуманные мастера откликаются на новый заказ через пару секунд: так в демо видно всю петлю.
  void _autoRespond(Order o) {
    final who = o.isDirect
        ? demoExecutors.where((e) => e.id == o.targetExecutorId)
        : demoExecutors.where((e) => e.isActive && e.categoryIds.contains(o.categoryId)).take(3);
    final list = who.toList();
    if (list.isEmpty) return;
    Future<void>.delayed(delay, () {
      final i = _orders.indexWhere((x) => x.id == o.id);
      if (i < 0 || !_orders[i].isOpen) return;
      final base = o.budget.min ?? 2000;
      for (var k = 0; k < list.length; k++) {
        _responses.add(OrderResponse(
          id: _nextResponseId++,
          orderId: o.id,
          executorId: list[k].id,
          price: (base * (0.85 + 0.15 * k)).round(),
          message: demoResponseMessages[k % demoResponseMessages.length],
          createdAt: DateTime.now(),
        ));
        _notices.add(
          NoticeKind.newResponse,
          o.id,
          t('Новый отклик: ${formatSom((base * (0.85 + 0.15 * k)).round())} сом',
              'Жаңы сунуш: ${formatSom((base * (0.85 + 0.15 * k)).round())} сом'),
          '${list[k].displayName}: ${demoResponseMessages[k % demoResponseMessages.length]}',
        );
      }
      _changed();
    });
  }

  @override
  Future<void> cancel(int orderId) async {
    final o = _mineOrThrow(orderId);
    if (!o.isActive)
      throw BackendFailure(t('Этот заказ уже нельзя отменить', 'Бул буйрутманы мындан ары жокко чыгарууга болбойт'));
    _orders[_index(orderId)] = _copy(o, status: OrderStatus.cancelled);
  }

  @override
  Future<WorkPhoto> addPhoto(int orderId, PreparedPhoto photo, {Future<void>? after}) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await after;
    final i = _index(orderId);
    if (_orders[i].photos.length >= maxOrderPhotos)
      throw BackendFailure(t('Не больше $maxOrderPhotos фото', '$maxOrderPhotos сүрөттөн ашпасын'));
    final p = WorkPhoto(id: _nextPhotoId++, bytes: photo.full, thumbBytes: photo.thumb);
    _orders[i] = _copy(_orders[i], photos: [..._orders[i].photos, p]);
    return p;
  }

  @override
  Future<void> removePhoto(WorkPhoto photo) async {
    for (var i = 0; i < _orders.length; i++) {
      if (_orders[i].photos.any((p) => p.id == photo.id)) {
        _orders[i] = _copy(_orders[i], photos: [..._orders[i].photos.where((p) => p.id != photo.id)]);
      }
    }
  }

  @override
  Future<List<(OrderResponse, Executor)>> responses(int orderId) async {
    _mineOrThrow(orderId);
    final ex = {for (final e in _allExecutors) e.id: e};
    return [
      for (final r in _responses)
        if (r.orderId == orderId)
          if (ex[r.executorId] case final e?) (r, e),
    ];
  }

  @override
  Future<Order> select(int orderId, String executorId) async {
    final o = _mineOrThrow(orderId);
    if (!_responses.any((r) => r.orderId == orderId && r.executorId == executorId)) {
      throw BackendFailure(t('Этот мастер не откликался на заказ', 'Бул уста буйрутмага сунуш берген эмес'));
    }
    if (!o.isOpen)
      throw BackendFailure(
          t('Исполнителя уже выбрали или заказ отменён', 'Аткаруучу тандалып калган же буйрутма жокко чыгарылган'));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final updated = _orders[_index(orderId)] = _copy(o, status: OrderStatus.assigned, selected: executorId);
    return view(updated);
  }

  @override
  Future<Order> close(int orderId) async {
    final o = _mineOrThrow(orderId);
    if (o.status != OrderStatus.assigned) {
      throw BackendFailure(
          t('Закрыть можно только заказ с выбранным мастером', 'Уста тандалган буйрутманы гана жабууга болот'));
    }
    final updated = _orders[_index(orderId)] = _copy(o, status: OrderStatus.closed, closedAt: DateTime.now());
    return view(updated);
  }

  @override
  Future<Contact> contact(int orderId) async {
    final uid = _uid;
    final o = _orders[_index(orderId)];
    if (o.status != OrderStatus.assigned && o.status != OrderStatus.closed) {
      throw BackendFailure(t('Номер откроется после выбора исполнителя', 'Номер аткаруучу тандалгандан кийин ачылат'));
    }
    if (o.customerId == uid) {
      final e = _allExecutors.where((e) => e.id == o.selectedExecutorId).firstOrNull;
      if (e == null) throw BackendFailure(t('Мастер удалил аккаунт', 'Уста аккаунтун өчүрдү'));
      return Contact(firstName: e.firstName, lastName: e.lastName, phone: demoExecutorPhone(e.id));
    }
    if (o.selectedExecutorId == uid) {
      final c = demoCustomers[o.customerId];
      if (c == null) throw BackendFailure(t('Заказ не найден', 'Буйрутма табылган жок'));
      return c;
    }
    throw BackendFailure(t('Номер откроется после выбора исполнителя', 'Номер аткаруучу тандалгандан кийин ачылат'));
  }

  /// Точки заказов. У выдуманных заказов из ленты точки заданы в demoOrderPoints.
  final Map<int, GeoPoint> _points = {...demoOrderPoints};

  @override
  Future<void> setPoint(int orderId, GeoPoint? point) async {
    final o = _orders[_index(orderId)];
    if (o.customerId != _uid) throw BackendFailure(t('Заказ не найден', 'Буйрутма табылган жок'));
    if (!o.isActive)
      throw BackendFailure(t('Этот заказ уже нельзя изменить', 'Бул буйрутманы мындан ары өзгөртүүгө болбойт'));
    if (point == null) {
      _points.remove(orderId);
    } else {
      if (!insideKg(point))
        throw BackendFailure(t('Точка должна быть в Кыргызстане', 'Чекит Кыргызстанда болушу керек'));
      _points[orderId] = point;
    }
  }

  @override
  Future<GeoPoint?> point(int orderId) async {
    final o = _orders[_index(orderId)];
    final uid = _uid;
    final chosen = o.selectedExecutorId == uid && (o.status == OrderStatus.assigned || o.status == OrderStatus.closed);
    if (o.customerId != uid && !chosen) {
      throw BackendFailure(t('Точка откроется после выбора исполнителя', 'Чекит аткаруучу тандалгандан кийин ачылат'));
    }
    return _points[orderId];
  }

  // ───── Сторона мастера ─────

  List<FeedItem> feed() {
    final uid = _uid;
    final me = _executors.current;
    if (me == null) return const [];
    return [
      for (final o in _orders.reversed)
        if (o.isOpen &&
            o.customerId != uid &&
            !mod.hiddenOrders.contains(o.id) &&
            !mod.blocked.contains(o.customerId) &&
            (o.targetExecutorId == uid || (!o.isDirect && me.categoryIds.contains(o.categoryId))))
          (order: view(o), mine: _responses.where((r) => r.orderId == o.id && r.executorId == uid).firstOrNull),
    ];
  }

  List<(OrderResponse, Order)> myResponses() {
    final uid = _uid;
    return [
      for (final r in _responses.reversed)
        if (r.executorId == uid) (r, view(_orders[_index(r.orderId)])),
    ];
  }

  OrderResponse send(ResponseDraft d) {
    final uid = _uid;
    final me = _executors.current;
    if (me == null || !me.isActive)
      throw BackendFailure(t('Откликаться можно с включённой анкетой мастера',
          'Сунуш берүү үчүн уста анкетаңыз күйгүзүлгөн болушу керек'));
    final errors = validateResponse(d);
    if (errors.isNotEmpty) throw BackendFailure(errors.first);
    final o = _orders[_index(d.orderId)];
    if (!o.isOpen)
      throw BackendFailure(t('Заказчик уже выбрал исполнителя или отменил заказ',
          'Буйрутмачы аткаруучуну тандап койгон же буйрутманы жокко чыгарган'));
    if (o.customerId == uid) throw BackendFailure(t('Это ваш заказ', 'Бул сиздин буйрутмаңыз'));
    if (o.isDirect ? o.targetExecutorId != uid : !me.categoryIds.contains(o.categoryId)) {
      throw BackendFailure(t('Этой специальности нет в вашей анкете', 'Бул адистик анкетаңызда жок'));
    }
    final i = _responses.indexWhere((r) => r.orderId == d.orderId && r.executorId == uid);
    final r = OrderResponse(
      id: i < 0 ? _nextResponseId++ : _responses[i].id,
      orderId: d.orderId,
      executorId: uid,
      price: d.price!,
      message: d.message.trim(),
      createdAt: i < 0 ? DateTime.now() : _responses[i].createdAt,
    );
    if (i < 0) {
      _responses.add(r);
      // Выдуманный заказчик выбирает вас через пару секунд: так в демо видно обмен номерами.
      if (demoCustomers.containsKey(o.customerId)) {
        Future<void>.delayed(delay, () {
          final k = _orders.indexWhere((x) => x.id == o.id);
          if (k < 0 || !_orders[k].isOpen) return;
          if (!_responses.any((x) => x.orderId == o.id && x.executorId == uid)) return;
          _orders[k] = _copy(_orders[k], status: OrderStatus.assigned, selected: uid);
          _notices.add(NoticeKind.selected, o.id, t('Вас выбрали исполнителем', 'Сизди аткаруучу кылып тандашты'),
              t('Номер заказчика открыт. ${o.description}', 'Буйрутмачынын номери ачылды. ${o.description}'));
          _changed();
          // Ещё через пару секунд работа «сделана»: заказчик закрывает заказ и оставляет отзыв.
          Future<void>.delayed(delay * 2, () {
            final i = _orders.indexWhere((x) => x.id == o.id);
            if (i < 0 || _orders[i].status != OrderStatus.assigned || _orders[i].selectedExecutorId != uid) return;
            _orders[i] = _copy(_orders[i], status: OrderStatus.closed, closedAt: DateTime.now());
            final c = demoCustomers[o.customerId];
            _addReview(Review(
              id: _nextReviewId++,
              orderId: o.id,
              executorId: uid,
              rating: 5,
              author: c?.name ?? t('Заказчик', 'Буйрутмачы'),
              text: 'Всё сделал быстро и аккуратно, спасибо!', // ru-only
              createdAt: DateTime.now(),
            ));
            _notices.add(NoticeKind.newReview, o.id, t('Новый отзыв: ★★★★★', 'Жаңы пикир: ★★★★★'),
                'Всё сделал быстро и аккуратно, спасибо!'); // ru-only
            _changed();
          });
        });
      }
    } else {
      _responses[i] = r;
    }
    responsesRevision.value++;
    return r;
  }

  void withdraw(int orderId) {
    final uid = _uid;
    final o = _orders[_index(orderId)];
    if (!o.isOpen || !_responses.any((r) => r.orderId == orderId && r.executorId == uid)) {
      throw BackendFailure(t('Отклик уже нельзя отозвать', 'Сунушту мындан ары кайтарып алууга болбойт'));
    }
    _responses.removeWhere((r) => r.orderId == orderId && r.executorId == uid);
    responsesRevision.value++;
  }
}

extension on DemoOrderRepo {
  void _addReview(Review r) {
    final i = _reviews.indexWhere((x) => x.orderId == r.orderId && r.orderId != 0);
    if (i < 0) {
      _reviews.add(r);
    } else {
      _reviews[i] = r;
    }
    _recountMine();
  }

  /// Рейтинг моей анкеты, как его пересчитал бы сервер.
  void _recountMine() {
    final mine = _reviews.where((r) => r.executorId == 'me').toList();
    _executors.rating = mine.isEmpty ? null : reviewSummary(mine).average;
    _executors.reviewsCount = mine.length;
  }
}

class DemoReviewRepo implements ReviewRepo {
  DemoReviewRepo(this._o, this._mod);

  final DemoOrderRepo _o;
  final DemoModeration _mod;
  final Set<int> reported = {};

  @override
  Future<List<Review>> forExecutor(String executorId) async {
    final uid = _o._auth.account?.id;
    return [
      for (final r in _o._reviews.reversed)
        if (r.executorId == executorId && !_mod.hiddenReviews.contains(r.id))
          Review(
            id: r.id,
            orderId: r.orderId,
            executorId: r.executorId,
            rating: r.rating,
            text: r.text,
            author: r.author,
            reply: r.reply,
            repliedAt: r.repliedAt,
            createdAt: r.createdAt,
            isMine: r.isMine && uid != null,
          ),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<Review> leave(int orderId, int rating, String text) async {
    final errors = validateReview(rating, text);
    if (errors.isNotEmpty) throw BackendFailure(errors.first);
    final o = _o._mineOrThrow(orderId);
    if (o.status != OrderStatus.closed)
      throw BackendFailure(
          t('Отзыв можно оставить после закрытия заказа', 'Пикирди буйрутма жабылгандан кийин калтырууга болот'));
    final ex = o.selectedExecutorId;
    if (ex == null) throw BackendFailure(t('Мастер удалил аккаунт', 'Уста аккаунтун өчүрдү'));
    final old = _o._reviews.where((r) => r.orderId == orderId).firstOrNull;
    if (old != null && old.reply != null)
      throw BackendFailure(
          t('Мастер уже ответил, отзыв изменить нельзя', 'Уста жооп берип койгон, пикирди өзгөртүүгө болбойт'));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final a = _o._auth.account;
    final name = a == null ? '' : Contact(firstName: a.firstName, lastName: a.lastName, phone: '').name;
    final r = Review(
      id: old?.id ?? _o._nextReviewId++,
      orderId: orderId,
      executorId: ex,
      rating: rating,
      text: text.trim(),
      author: name,
      createdAt: old?.createdAt ?? DateTime.now(),
      isMine: true,
    );
    _o._addReview(r);
    catalogRevision.value++;
    _o._changed();
    return r;
  }

  @override
  Future<Review> reply(int reviewId, String text) async {
    final errors = validateReply(text);
    if (errors.isNotEmpty) throw BackendFailure(errors.first);
    final i = _o._reviews.indexWhere((r) => r.id == reviewId && r.executorId == _o._auth.account?.id);
    if (i < 0) throw BackendFailure(t('Отзыв не найден', 'Пикир табылган жок'));
    final r = _o._reviews[i];
    final updated = Review(
      id: r.id,
      orderId: r.orderId,
      executorId: r.executorId,
      rating: r.rating,
      text: r.text,
      author: r.author,
      reply: text.trim(),
      repliedAt: DateTime.now(),
      createdAt: r.createdAt,
      isMine: r.isMine,
    );
    _o._reviews[i] = updated;
    return updated;
  }

  @override
  Future<void> report(int reviewId, ReportReason reason, {String comment = ''}) async {
    if (_o._auth.account == null) throw BackendFailure(t('Нужно войти', 'Кирүү керек'));
    reported.add(reviewId);
    _mod.report('review', reviewId, reportReasonCodes[reason]!);
  }
}

class DemoResponseRepo implements ResponseRepo {
  DemoResponseRepo(this._orders);

  final DemoOrderRepo _orders;

  @override
  Future<List<FeedItem>> feed() async => _orders.feed();

  @override
  Future<List<(OrderResponse, Order)>> mine() async => _orders.myResponses();

  @override
  Future<OrderResponse> send(ResponseDraft draft) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return _orders.send(draft);
  }

  @override
  Future<void> withdraw(int orderId) async => _orders.withdraw(orderId);
}

class DemoListingRepo implements ListingRepo {
  DemoListingRepo(this._auth, this._executors);

  final DemoAuth _auth;
  final DemoExecutorRepo _executors;
  final List<Listing> _items = [];
  int _nextId = 1;
  int _nextPhotoId = 1;

  List<Listing> get all => List.of(_items);

  void clear() => _items.clear();

  int _index(int id) {
    final i = _items.indexWhere((l) => l.id == id);
    if (i < 0) throw BackendFailure(t('Объявление не найдено', 'Жарыя табылган жок'));
    return i;
  }

  Listing _copy(Listing l, {ListingDraft? d, List<WorkPhoto>? photos}) => Listing(
        id: l.id,
        executorId: l.executorId,
        categoryId: d?.categoryId ?? l.categoryId,
        title: d?.title.trim() ?? l.title,
        description: d?.description.trim() ?? l.description,
        priceFrom: d == null ? l.priceFrom : d.priceFrom,
        unit: d == null ? l.unit : (d.priceFrom == null ? '' : d.unit),
        isActive: d?.isActive ?? l.isActive,
        photos: photos ?? l.photos,
        createdAt: l.createdAt,
        updatedAt: d == null ? l.updatedAt : DateTime.now(),
      );

  @override
  Future<List<Listing>> mine() async => _auth.account == null ? const [] : all;

  @override
  Future<Listing> save(ListingDraft d) async {
    final a = _auth.account;
    if (a == null) throw BackendFailure(t('Нужно войти', 'Кирүү керек'));
    final me = _executors.current;
    if (me == null) throw BackendFailure(t('Сначала заполните анкету мастера', 'Адегенде уста анкетасын толтуруңуз'));
    final errors = validateListingDraft(d, allowedCategories: me.categoryIds);
    if (errors.isNotEmpty) throw BackendFailure(errors.first);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final id = d.id;
    final Listing result;
    if (id == null) {
      if (_items.length >= maxListings) {
        throw BackendFailure(t('Не больше $maxListings объявлений. Удалите ненужное, чтобы добавить новое',
            '$maxListings жарыядан ашпасын. Жаңысын кошуу үчүн керексизин өчүрүңүз'));
      }
      final now = DateTime.now();
      result = _copy(
        Listing(id: _nextId++, executorId: a.id, categoryId: d.categoryId!, title: '', createdAt: now),
        d: d,
      );
      _items.add(result);
    } else {
      final i = _index(id);
      result = _items[i] = _copy(_items[i], d: d);
    }
    catalogRevision.value++;
    return result;
  }

  @override
  Future<void> delete(Listing listing) async {
    _items.removeAt(_index(listing.id));
    catalogRevision.value++;
  }

  @override
  Future<WorkPhoto> addPhoto(int listingId, PreparedPhoto photo, {Future<void>? after}) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await after;
    final i = _index(listingId);
    if (_items[i].photos.length >= maxListingPhotos)
      throw BackendFailure(t('Не больше $maxListingPhotos фото', '$maxListingPhotos сүрөттөн ашпасын'));
    final p = WorkPhoto(id: _nextPhotoId++, bytes: photo.full, thumbBytes: photo.thumb);
    _items[i] = _copy(_items[i], photos: [..._items[i].photos, p]);
    return p;
  }

  @override
  Future<void> removePhoto(WorkPhoto photo) async {
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].photos.any((p) => p.id == photo.id)) {
        _items[i] = _copy(_items[i], photos: [..._items[i].photos.where((p) => p.id != photo.id)]);
      }
    }
  }
}

class DemoNoticeRepo implements NoticeRepo {
  final List<Notice> _items = [];
  int _nextId = 1;
  void Function()? _onChange;

  void clear() => _items.clear();

  /// Создать уведомление, как это сделал бы сервер.
  void add(NoticeKind kind, int? orderId, String title, String body) {
    _items.add(Notice(
      id: _nextId++,
      kind: kind,
      orderId: orderId,
      title: title,
      body: body.length > 90 ? '${body.substring(0, 89)}…' : body,
      createdAt: DateTime.now(),
    ));
    _onChange?.call();
  }

  @override
  Future<List<Notice>> list() async => _items.reversed.toList();

  @override
  Future<void> markRead(int upToId) async {
    for (var i = 0; i < _items.length; i++) {
      final n = _items[i];
      if (n.id <= upToId && !n.isRead) {
        _items[i] = Notice(
          id: n.id,
          kind: n.kind,
          orderId: n.orderId,
          title: n.title,
          body: n.body,
          createdAt: n.createdAt,
          isRead: true,
        );
      }
    }
  }

  @override
  void watch(String? userId, void Function() onChange) => _onChange = userId == null ? null : onChange;

  // В демо пушей нет: Firebase подключается только с настоящим сервером.
  @override
  Future<void> registerDevice(String token, String platform) async {}

  @override
  Future<void> unregisterDevice(String token) async {}
}

/// Ответы выдуманного собеседника в демо-чате.
const _demoReplies = [
  'Здравствуйте! Да, договорились.', // ru-only
  'Хорошо, буду к 10 утра. Если что-то изменится, напишу.', // ru-only
  'Понял, спасибо!', // ru-only
];

class DemoChatRepo implements ChatRepo {
  DemoChatRepo(this._o, this._mod);

  final DemoOrderRepo _o;
  final DemoModeration _mod;
  final List<ChatMessage> _messages = [];
  int _nextId = 1;
  int? _watching;
  void Function()? _onChange;

  void clear() => _messages.clear();

  String? get _uid => _o._auth.account?.id;

  /// Заказы, где я заказчик или выбранный мастер.
  List<Order> get _myChatOrders {
    final uid = _uid;
    if (uid == null) return const [];
    return [
      for (final o in _o._orders)
        if (o.selectedExecutorId != null && (o.customerId == uid || o.selectedExecutorId == uid)) o,
    ];
  }

  Order _order(int orderId) {
    final o = _myChatOrders.where((o) => o.id == orderId).firstOrNull;
    if (o == null) throw BackendFailure(t('Чат не найден', 'Чат табылган жок'));
    return o;
  }

  /// Собеседник: для моего заказа — выбранный мастер, для чужого — его заказчик.
  (String id, String name) _other(Order o) {
    if (o.customerId == _uid) {
      final e = _o._allExecutors.where((e) => e.id == o.selectedExecutorId).firstOrNull;
      return (o.selectedExecutorId!, e?.displayName ?? t('Мастер', 'Уста'));
    }
    return (o.customerId, demoCustomers[o.customerId]?.name ?? t('Заказчик', 'Буйрутмачы'));
  }

  @override
  Future<List<ChatSummary>> chats() async {
    final uid = _uid;
    final list = [
      for (final o in _myChatOrders)
        if (_messages.where((m) => m.orderId == o.id).toList() case final msgs)
          ChatSummary(
            orderId: o.id,
            categoryId: o.categoryId,
            description: o.description,
            status: o.status,
            iAmCustomer: o.customerId == uid,
            otherName: _other(o).$2,
            last: msgs.lastOrNull,
            unread: msgs.where((m) => m.senderId != uid && m.readAt == null).length,
            sortAt: msgs.lastOrNull?.createdAt ?? o.selectedAt ?? o.createdAt,
          ),
    ]..sort((a, b) => b.sortAt.compareTo(a.sortAt));
    return list;
  }

  @override
  Future<List<ChatMessage>> messages(int orderId) async {
    _order(orderId);
    return [
      for (final m in _messages)
        if (m.orderId == orderId && !_mod.hiddenMessages.contains(m.id)) m
    ];
  }

  @override
  Future<ChatMessage> send(int orderId, String text, {PreparedPhoto? photo}) async {
    final uid = _uid;
    if (uid == null) throw BackendFailure(t('Нужно войти', 'Кирүү керек'));
    final errors = validateMessage(text, hasPhoto: photo != null);
    if (errors.isNotEmpty) throw BackendFailure(errors.first);
    final o = _order(orderId);
    if (o.status != OrderStatus.assigned && o.status != OrderStatus.closed) {
      throw BackendFailure(t('Заказ отменён, писать в этот чат больше нельзя',
          'Буйрутма жокко чыгарылды, бул чатка мындан ары жазууга болбойт'));
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final id = _nextId++;
    final m = ChatMessage(
      id: id,
      orderId: orderId,
      senderId: uid,
      text: text.trim(),
      photo: photo == null ? null : WorkPhoto(id: id, bytes: photo.full, thumbBytes: photo.thumb),
      createdAt: DateTime.now(),
    );
    _messages.add(m);
    _autoReply(o);
    return m;
  }

  /// Собеседник «читает» и отвечает через пару секунд.
  void _autoReply(Order o) {
    final other = _other(o);
    final already = _messages.where((m) => m.orderId == o.id && m.senderId == other.$1).length;
    Future<void>.delayed(_o.delay, () {
      final uid = _uid;
      if (uid == null) return;
      for (var i = 0; i < _messages.length; i++) {
        final m = _messages[i];
        if (m.orderId == o.id && m.senderId == uid && m.readAt == null) {
          _messages[i] = ChatMessage(
            id: m.id,
            orderId: m.orderId,
            senderId: m.senderId,
            text: m.text,
            photo: m.photo,
            createdAt: m.createdAt,
            readAt: DateTime.now(),
          );
        }
      }
      final text = _demoReplies[already % _demoReplies.length];
      _messages
          .add(ChatMessage(id: _nextId++, orderId: o.id, senderId: other.$1, text: text, createdAt: DateTime.now()));
      if (_watching != o.id) {
        _o._notices.add(NoticeKind.newMessage, o.id, t('Новое сообщение', 'Жаңы билдирүү'), '${other.$2}: $text');
      }
      if (_watching == o.id) _onChange?.call();
      _o._changed();
    });
  }

  @override
  Future<void> markRead(int orderId) async {
    final uid = _uid;
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      if (m.orderId == orderId && m.senderId != uid && m.readAt == null) {
        _messages[i] = ChatMessage(
          id: m.id,
          orderId: m.orderId,
          senderId: m.senderId,
          text: m.text,
          photo: m.photo,
          createdAt: m.createdAt,
          readAt: DateTime.now(),
        );
      }
    }
  }

  final Set<int> reported = {};

  @override
  Future<void> report(int messageId, ReportReason reason) async {
    final m = _messages.where((m) => m.id == messageId).firstOrNull;
    if (m == null || m.senderId == _uid) throw BackendFailure(t('Сообщение не найдено', 'Билдирүү табылган жок'));
    reported.add(messageId);
    _mod.report('message', messageId, reportReasonCodes[reason]!);
  }

  @override
  void watch(int? orderId, void Function() onChange) {
    _watching = orderId;
    _onChange = orderId == null ? null : onChange;
  }
}

class DemoAdminRepo implements AdminRepo {
  DemoAdminRepo(this._b);

  final DemoBackend _b;

  DemoModeration get _m => _b.moderation;
  List<Order> get _orders => _b.orders._orders;

  void _require() {
    if (!(_b.auth.account?.isAdmin ?? false))
      throw BackendFailure(t('Нужны права администратора', 'Администратордун укуктары керек'));
  }

  @override
  Future<Map<String, int>> stats() async {
    _require();
    final week = DateTime.now().subtract(const Duration(days: 7));
    final responses = _b.orders._responses;
    final old = _orders.where(
        (o) => o.createdAt.isAfter(week) && o.createdAt.isBefore(DateTime.now().subtract(const Duration(days: 1))));
    return {
      'users': demoExecutors.length + demoCustomers.length + 1,
      'users_week': 1,
      'executors': demoExecutors.where((e) => e.isActive && !_m.blocked.contains(e.id)).length +
          (_b.executors.current == null ? 0 : 1),
      'blocked': _m.blocked.length,
      'orders_open': _orders.where((o) => o.status == OrderStatus.open).length,
      'orders_assigned': _orders.where((o) => o.status == OrderStatus.assigned).length,
      'orders_closed': _orders.where((o) => o.status == OrderStatus.closed).length,
      'orders_cancelled': _orders.where((o) => o.status == OrderStatus.cancelled).length,
      'orders_week': _orders.where((o) => o.createdAt.isAfter(week)).length,
      'closed_week': _orders.where((o) => o.closedAt?.isAfter(week) ?? false).length,
      'responses': responses.length,
      'responses_week': responses.where((r) => r.createdAt.isAfter(week)).length,
      'answered_24h': old.where((o) => responses.any((r) => r.orderId == o.id)).length,
      'orders_week_old': old.length,
      'reviews': _b.orders._reviews.where((r) => !_m.hiddenReviews.contains(r.id)).length,
      'messages_week': _b.chats._messages.length,
      'reports_new': _m.status.values.where((s) => s == 'new').length,
    };
  }

  @override
  Future<List<AdminReport>> reports({bool onlyNew = true}) async {
    _require();
    final out = <AdminReport>[];
    for (final e in _m.status.entries) {
      if (onlyNew && e.value != 'new') continue;
      final (kind, id) = e.key;
      final rs = _m.reports.where((r) => r.$1 == kind && r.$2 == id).toList();
      String text = '';
      int? rating;
      String? author;
      String authorName = '';
      bool photo = false;
      if (kind == 'review') {
        final r = _b.orders._reviews.where((r) => r.id == id).firstOrNull;
        text = r?.text ?? '';
        rating = r?.rating;
        author = r?.isMine ?? false ? 'me' : null;
        authorName = r?.author ?? '';
      } else {
        final m = _b.chats._messages.where((m) => m.id == id).firstOrNull;
        text = m?.text ?? '';
        photo = m?.photo != null;
        author = m?.senderId;
        authorName = demoCustomers[author]?.name ??
            demoExecutors.where((x) => x.id == author).firstOrNull?.displayName ??
            t('Вы', 'Сиз');
      }
      out.add(AdminReport(
        targetKind: kind,
        targetId: id,
        count: rs.length,
        reasons: {for (final r in rs) r.$3}.toList(),
        status: e.value,
        lastAt: rs.isEmpty ? DateTime.now() : rs.last.$4,
        text: text,
        rating: rating,
        hasPhoto: photo,
        hidden: kind == 'review' ? _m.hiddenReviews.contains(id) : _m.hiddenMessages.contains(id),
        authorId: author,
        authorName: authorName,
        authorBlocked: author != null && _m.blocked.contains(author),
      ));
    }
    out.sort((a, b) => b.lastAt.compareTo(a.lastAt));
    return out;
  }

  @override
  Future<void> resolve(AdminReport r, {required bool hide, bool block = false}) async {
    _require();
    final set = r.targetKind == 'review' ? _m.hiddenReviews : _m.hiddenMessages;
    hide ? set.add(r.targetId) : set.remove(r.targetId);
    _m.status[(r.targetKind, r.targetId)] = hide ? 'accepted' : 'rejected';
    final a = r.authorId;
    if (block && a != null && a != 'me') _m.blocked.add(a);
    catalogRevision.value++;
  }

  @override
  Future<List<AdminUser>> users(String query) async {
    _require();
    final now = DateTime.now();
    final all = [
      AdminUser(
        id: 'me',
        name: _b.auth.account?.fullName ?? t('Вы', 'Сиз'),
        phone: _b.auth.account?.phone ?? '',
        isAdmin: true,
        isExecutor: _b.executors.current != null,
        orders: _orders.where((o) => o.customerId == 'me').length,
        createdAt: now,
      ),
      for (final e in demoExecutors)
        AdminUser(
          id: e.id,
          name: e.displayName,
          phone: demoExecutorPhone(e.id),
          isExecutor: true,
          isBlocked: _m.blocked.contains(e.id),
          createdAt: now.subtract(const Duration(days: 20)),
        ),
      for (final c in demoCustomers.entries)
        AdminUser(
          id: c.key,
          name: c.value.name,
          phone: c.value.phone,
          isBlocked: _m.blocked.contains(c.key),
          orders: _orders.where((o) => o.customerId == c.key).length,
          createdAt: now.subtract(const Duration(days: 10)),
        ),
    ];
    final q = query.trim().toLowerCase();
    final digits = q.replaceAll(RegExp(r'\D'), '');
    return [
      for (final u in all)
        if (q.isEmpty || u.name.toLowerCase().contains(q) || (digits.isNotEmpty && u.phone.contains(digits))) u,
    ];
  }

  @override
  Future<void> setBlocked(String userId, bool blocked) async {
    _require();
    if (userId == 'me') throw BackendFailure(t('Себя заблокировать нельзя', 'Өзүңүздү бөгөттөөгө болбойт'));
    blocked ? _m.blocked.add(userId) : _m.blocked.remove(userId);
    catalogRevision.value++;
  }

  @override
  Future<List<AdminOrder>> orders({bool onlyHidden = false}) async {
    _require();
    return [
      for (final o in _orders.reversed)
        if (!onlyHidden || _m.hiddenOrders.contains(o.id))
          AdminOrder(
            order: _b.orders.view(o),
            hidden: _m.hiddenOrders.contains(o.id),
            customerName: demoCustomers[o.customerId]?.name ?? (_b.auth.account?.fullName ?? t('Вы', 'Сиз')),
          ),
    ];
  }

  @override
  Future<void> setOrderHidden(int orderId, bool hidden) async {
    _require();
    hidden ? _m.hiddenOrders.add(orderId) : _m.hiddenOrders.remove(orderId);
  }

  @override
  Future<List<AdminCategory>> categories() async {
    _require();
    final ex = [...demoExecutors, if (_b.executors.current case final m?) m];
    return [
      for (final c in demoCategories)
        AdminCategory(
          id: c.id,
          groupId: c.groupId,
          name: c.name,
          icon: c.icon,
          isActive: !_m.inactiveCategories.contains(c.id),
          executors: ex.where((e) => e.isActive && !_m.blocked.contains(e.id) && e.categoryIds.contains(c.id)).length,
          orders: _orders.where((o) => o.categoryId == c.id).length,
        ),
    ];
  }

  @override
  Future<void> setCategoryActive(int categoryId, bool active) async {
    _require();
    active ? _m.inactiveCategories.remove(categoryId) : _m.inactiveCategories.add(categoryId);
    catalogRevision.value++;
  }
}

/// Выдуманные магазины и пункты проката (demoShops). В демо вы — админ и можете их менять.
class DemoShopRepo implements ShopRepo {
  DemoShopRepo(this._auth);

  final DemoAuth _auth;
  final List<Shop> _shops = [...demoShops];

  void _require() {
    if (!(_auth.account?.isAdmin ?? false)) {
      throw BackendFailure(t('Нужны права администратора', 'Администратордун укуктары керек'));
    }
  }

  @override
  Future<List<Shop>> shops() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return [
      for (final s in _shops)
        if (s.isActive) s
    ];
  }

  @override
  Future<List<Shop>> adminShops() async {
    _require();
    return [..._shops]..sort((a, b) => a.isActive != b.isActive ? (a.isActive ? -1 : 1) : a.name.compareTo(b.name));
  }

  @override
  Future<int> save(ShopDraft d) async {
    _require();
    final p = d.problem;
    if (p != null) throw BackendFailure(p);
    final i = _shops.indexWhere((s) => s.id == d.id);
    if (d.id != null && i < 0) throw BackendFailure(t('Магазин не найден', 'Дүкөн табылган жок'));
    final newId = _shops.fold(0, (m, s) => s.id > m ? s.id : m) + 1;
    final shop = d.toShop(newId, isActive: i < 0 ? true : _shops[i].isActive);
    if (i < 0) {
      _shops.add(shop);
    } else {
      _shops[i] = shop;
    }
    return shop.id;
  }

  @override
  Future<void> setActive(int shopId, bool active) async {
    _require();
    final i = _shops.indexWhere((s) => s.id == shopId);
    if (i < 0) throw BackendFailure(t('Магазин не найден', 'Дүкөн табылган жок'));
    _shops[i] = ShopDraft.of(_shops[i]).toShop(shopId, isActive: active);
  }

  @override
  Future<void> delete(int shopId) async {
    _require();
    if (_shops.where((s) => s.id == shopId).isEmpty) throw BackendFailure(t('Магазин не найден', 'Дүкөн табылган жок'));
    _shops.removeWhere((s) => s.id == shopId);
  }
}
