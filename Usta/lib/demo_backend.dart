// Демо-сервер: всё в памяти телефона, сбрасывается при перезапуске.
// Код входа всегда 123456.

import 'backend.dart';
import 'demo_data.dart';
import 'listing_logic.dart';
import 'models.dart';
import 'order_logic.dart';
import 'photo_logic.dart';
import 'profile_logic.dart';
import 'response_logic.dart';

const _demoCode = '123456';

/// Собирает демо-сервер из трёх частей, которые знают друг о друге.
class DemoBackend {
  DemoBackend() {
    executors = DemoExecutorRepo(auth);
    listings = DemoListingRepo(auth, executors);
    catalog = DemoCatalogRepo(executors, listings);
    orders = DemoOrderRepo(auth, executors, notices);
    responses = DemoResponseRepo(orders);
    auth.onDeleted = () {
      executors.clear();
      orders.clear();
      listings.clear();
      notices.clear();
    };
  }

  final DemoAuth auth = DemoAuth();
  late final DemoExecutorRepo executors;
  late final DemoCatalogRepo catalog;
  late final DemoOrderRepo orders;
  late final DemoListingRepo listings;
  late final DemoResponseRepo responses;
  final DemoNoticeRepo notices = DemoNoticeRepo();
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
    if (code.trim() != _demoCode) throw const BackendFailure('Неверный код. В демо-режиме код 123456');
    _account = Account(id: 'me', phone: phone);
    notifyListeners();
  }

  @override
  Future<void> saveName({required String firstName, required String lastName, bool giveConsent = false}) async {
    final a = _account;
    if (a == null) throw const BackendFailure('Нужно войти');
    _account = Account(
      id: a.id,
      phone: a.phone,
      firstName: firstName.trim(),
      lastName: lastName.trim(),
      hasConsent: a.hasConsent || giveConsent,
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
  final List<WorkPhoto> _photos = [];
  int _nextPhotoId = 1;

  void clear() {
    _mine = null;
    _photos.clear();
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
      districtIds: m.districtIds,
      experienceYears: m.experienceYears,
      about: m.about,
      prices: m.prices,
      photoCount: _photos.length,
      photos: List.of(_photos),
      isActive: m.isActive,
    );
  }

  @override
  Future<Executor?> mine() async => current;

  @override
  Future<Executor> saveMine(ExecutorDraft d) async {
    final a = _auth.account;
    if (a == null) throw const BackendFailure('Нужно войти');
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
      districtIds: d.districtIds.toList()..sort(),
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
    if (_mine == null) throw const BackendFailure('Сначала сохраните анкету');
    if (_photos.length >= maxPhotos) throw const BackendFailure('Не больше $maxPhotos фото');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final p = WorkPhoto(id: _nextPhotoId++, bytes: photo.full, thumbBytes: photo.thumb);
    _photos.add(p);
    return p;
  }

  @override
  Future<void> removePhoto(WorkPhoto photo) async => _photos.removeWhere((p) => p.id == photo.id);
}

class DemoCatalogRepo implements CatalogRepo {
  DemoCatalogRepo(this._executors, this._listings);

  final DemoExecutorRepo _executors;
  final DemoListingRepo _listings;

  @override
  Future<List<CategoryGroup>> groups() async => demoGroups;

  @override
  Future<List<WorkCategory>> categories() async => demoCategories;

  @override
  Future<List<District>> districts() async => demoDistricts;

  @override
  Future<List<Executor>> executors() async => [
        ...demoExecutors,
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

  /// Все заказы демо-города: мои и выдуманных заказчиков.
  final List<Order> _orders = demoForeignOrders(DateTime.now());
  final List<OrderResponse> _responses = [];
  int _nextId = 1;
  int _nextPhotoId = 1;
  int _nextResponseId = 1;

  /// Ускоряет демо в тестах: 0 — выдуманные люди отвечают сразу.
  Duration delay = const Duration(seconds: 2);

  void clear() {
    final uid = _auth.account?.id;
    _orders.removeWhere((o) => o.customerId == uid || o.customerId == 'me');
    _responses.removeWhere((r) => r.executorId == uid || r.executorId == 'me');
    // Чужие заказы, где выбрали меня, снова открыты.
    for (var i = 0; i < _orders.length; i++) {
      if (_orders[i].selectedExecutorId == 'me') _orders[i] = _copy(_orders[i], status: OrderStatus.open, unselect: true);
    }
  }

  String get _uid {
    final a = _auth.account;
    if (a == null) throw const BackendFailure('Нужно войти');
    return a.id;
  }

  int _index(int id) {
    final i = _orders.indexWhere((o) => o.id == id);
    if (i < 0) throw const BackendFailure('Заказ не найден');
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
    );
  }

  Order _mineOrThrow(int id) {
    final o = _orders[_index(id)];
    if (o.customerId != _uid) throw const BackendFailure('Заказ не найден');
    return o;
  }

  /// Экраны и «Мои заказы» перечитывают данные по этому сигналу (см. initBackend).
  void _changed() => responsesRevision.value++;

  @override
  Future<List<Order>> mine() async {
    final uid = _auth.account?.id;
    return [for (final o in _orders.reversed) if (o.customerId == uid) view(o)];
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
        throw const BackendFailure('Открыто уже 10 заказов. Отмените ненужные, чтобы создать новый');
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
      throw const BackendFailure('Этот заказ уже нельзя изменить');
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
          'Новый отклик: ${formatSom((base * (0.85 + 0.15 * k)).round())} сом',
          '${list[k].displayName}: ${demoResponseMessages[k % demoResponseMessages.length]}',
        );
      }
      _changed();
    });
  }

  @override
  Future<void> cancel(int orderId) async {
    final o = _mineOrThrow(orderId);
    if (!o.isActive) throw const BackendFailure('Этот заказ уже нельзя отменить');
    _orders[_index(orderId)] = _copy(o, status: OrderStatus.cancelled);
  }

  @override
  Future<WorkPhoto> addPhoto(int orderId, PreparedPhoto photo, {Future<void>? after}) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await after;
    final i = _index(orderId);
    if (_orders[i].photos.length >= maxOrderPhotos) throw const BackendFailure('Не больше $maxOrderPhotos фото');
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
      throw const BackendFailure('Этот мастер не откликался на заказ');
    }
    if (!o.isOpen) throw const BackendFailure('Исполнителя уже выбрали или заказ отменён');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final updated = _orders[_index(orderId)] = _copy(o, status: OrderStatus.assigned, selected: executorId);
    return view(updated);
  }

  @override
  Future<Order> close(int orderId) async {
    final o = _mineOrThrow(orderId);
    if (o.status != OrderStatus.assigned) {
      throw const BackendFailure('Закрыть можно только заказ с выбранным мастером');
    }
    final updated = _orders[_index(orderId)] = _copy(o, status: OrderStatus.closed, closedAt: DateTime.now());
    return view(updated);
  }

  @override
  Future<Contact> contact(int orderId) async {
    final uid = _uid;
    final o = _orders[_index(orderId)];
    if (o.status != OrderStatus.assigned && o.status != OrderStatus.closed) {
      throw const BackendFailure('Номер откроется после выбора исполнителя');
    }
    if (o.customerId == uid) {
      final e = _allExecutors.where((e) => e.id == o.selectedExecutorId).firstOrNull;
      if (e == null) throw const BackendFailure('Мастер удалил аккаунт');
      return Contact(firstName: e.firstName, lastName: e.lastName, phone: demoExecutorPhone(e.id));
    }
    if (o.selectedExecutorId == uid) {
      final c = demoCustomers[o.customerId];
      if (c == null) throw const BackendFailure('Заказ не найден');
      return c;
    }
    throw const BackendFailure('Номер откроется после выбора исполнителя');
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
    if (me == null || !me.isActive) throw const BackendFailure('Откликаться можно с включённой анкетой мастера');
    final errors = validateResponse(d);
    if (errors.isNotEmpty) throw BackendFailure(errors.first);
    final o = _orders[_index(d.orderId)];
    if (!o.isOpen) throw const BackendFailure('Заказчик уже выбрал исполнителя или отменил заказ');
    if (o.customerId == uid) throw const BackendFailure('Это ваш заказ');
    if (o.isDirect ? o.targetExecutorId != uid : !me.categoryIds.contains(o.categoryId)) {
      throw const BackendFailure('Этой специальности нет в вашей анкете');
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
          _notices.add(NoticeKind.selected, o.id, 'Вас выбрали исполнителем', 'Номер заказчика открыт. ${o.description}');
          _changed();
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
      throw const BackendFailure('Отклик уже нельзя отозвать');
    }
    _responses.removeWhere((r) => r.orderId == orderId && r.executorId == uid);
    responsesRevision.value++;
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
    if (i < 0) throw const BackendFailure('Объявление не найдено');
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
    if (a == null) throw const BackendFailure('Нужно войти');
    final me = _executors.current;
    if (me == null) throw const BackendFailure('Сначала заполните анкету мастера');
    final errors = validateListingDraft(d, allowedCategories: me.categoryIds);
    if (errors.isNotEmpty) throw BackendFailure(errors.first);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final id = d.id;
    final Listing result;
    if (id == null) {
      if (_items.length >= maxListings) {
        throw const BackendFailure('Не больше $maxListings объявлений. Удалите ненужное, чтобы добавить новое');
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
    if (_items[i].photos.length >= maxListingPhotos) throw const BackendFailure('Не больше $maxListingPhotos фото');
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
