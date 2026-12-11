// Что приложение ждёт от сервера. Две реализации: демо (lib/demo_backend.dart) и Supabase
// (lib/supabase_backend.dart). Какая включится, решают ключи при сборке:
//
//   flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_KEY=sb_publishable_...
//
// Без ключей приложение работает в демо-режиме на выдуманных данных.

import 'package:flutter/foundation.dart';

import 'admin_logic.dart';
import 'demo_backend.dart';
import 'listing_logic.dart';
import 'models.dart';
import 'shop_logic.dart';
import 'order_logic.dart';
import 'photo_logic.dart';
import 'profile_logic.dart';
import 'response_logic.dart';
import 'supabase_backend.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_KEY');

bool get isDemo => _supabaseUrl.isEmpty || _supabaseKey.isEmpty;

/// Вошедший пользователь.
class Account {
  const Account({
    required this.id,
    required this.phone,
    this.firstName = '',
    this.lastName = '',
    this.hasConsent = false,
    this.isAdmin = false,
  });

  final String id;
  final String phone;
  final String firstName;
  final String lastName;

  /// Дал согласие на обработку персональных данных.
  final bool hasConsent;

  /// Администратор: видит админку в профиле.
  final bool isAdmin;

  /// Профиль заполнен: есть имя и согласие. Без этого вход не считается завершённым.
  bool get isComplete => firstName.trim().isNotEmpty && hasConsent;

  String get fullName => [firstName, lastName].where((s) => s.trim().isNotEmpty).join(' ');
}

/// Ошибка, которую можно показать человеку как есть.
class BackendFailure implements Exception {
  const BackendFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class AuthService extends ChangeNotifier {
  Account? get account;

  bool get isSignedIn => account != null;

  /// Отправить код на номер. Номер уже в виде +996XXXXXXXXX.
  Future<void> sendCode(String phone);

  /// Проверить код. После успеха [account] заполнен.
  Future<void> verifyCode(String phone, String code);

  Future<void> saveName({required String firstName, required String lastName, bool giveConsent = false});

  Future<void> signOut();

  /// Удаляет аккаунт и все данные пользователя без возможности восстановить.
  Future<void> deleteAccount();

  /// В демо-режиме код известен заранее. В настоящем — null.
  String? get demoCode => null;
}

abstract class CatalogRepo {
  Future<List<CategoryGroup>> groups();
  Future<List<WorkCategory>> categories();
  Future<List<District>> districts();
  Future<List<Executor>> executors();

  /// Все видимые объявления.
  Future<List<Listing>> listings();
}

abstract class ExecutorRepo {
  /// Свой профиль мастера, null если ещё не создан.
  Future<Executor?> mine();

  Future<Executor> saveMine(ExecutorDraft draft);

  Future<void> setActive(bool active);

  /// Добавить фото к уже сохранённой анкете. Каталог после этого обновляет вызывающий.
  /// Файлы можно отправлять параллельно; [after] — предыдущее фото: в анкету это встанет только за ним,
  /// поэтому порядок сохраняется.
  Future<WorkPhoto> addPhoto(PreparedPhoto photo, {Future<void>? after});

  Future<void> removePhoto(WorkPhoto photo);
}

abstract class OrderRepo {
  /// Свои заказы, новые сверху.
  Future<List<Order>> mine();

  /// Создать заказ (у черновика нет id) или поправить открытый.
  Future<Order> save(OrderDraft draft);

  Future<void> cancel(int orderId);

  /// Как у фото работ: [after] держит порядок при параллельной отправке.
  Future<WorkPhoto> addPhoto(int orderId, PreparedPhoto photo, {Future<void>? after});

  Future<void> removePhoto(WorkPhoto photo);

  /// Отклики на свой заказ, первые сверху, вместе с мастерами.
  Future<List<(OrderResponse, Executor)>> responses(int orderId);

  /// Выбрать исполнителя из откликнувшихся. Приём откликов закрывается.
  Future<Order> select(int orderId, String executorId);

  /// Работа сделана: закрыть заказ с выбранным мастером.
  Future<Order> close(int orderId);

  /// Имя и номер второй стороны. Только после выбора исполнителя.
  Future<Contact> contact(int orderId);

  /// Поставить или убрать (null) точку своего заказа на карте. Пока заказ не закрыт и не отменён.
  Future<void> setPoint(int orderId, GeoPoint? point);

  /// Точка заказа или null. Автору — всегда, выбранному мастеру — после выбора, остальным — ошибка.
  Future<GeoPoint?> point(int orderId);
}

/// Отклики со стороны мастера.
abstract class ResponseRepo {
  /// Открытые заказы по моим специальностям и прямые заказы мне.
  Future<List<FeedItem>> feed();

  /// Мои отклики вместе с заказами, новые сверху.
  Future<List<(OrderResponse, Order)>> mine();

  /// Откликнуться или поправить свой отклик.
  Future<OrderResponse> send(ResponseDraft draft);

  /// Отозвать свой отклик, пока заказчик не выбрал.
  Future<void> withdraw(int orderId);
}

/// Админка. Каждый вызов сервер проверяет сам: не админу откажет.
abstract class AdminRepo {
  /// Счётчики: ключи как в функции базы admin_stats.
  Future<Map<String, int>> stats();
  Future<List<AdminReport>> reports({bool onlyNew = true});

  /// [hide]: true — скрыть отзыв или сообщение, false — оставить. [block]: заодно заблокировать автора.
  Future<void> resolve(AdminReport r, {required bool hide, bool block = false});
  Future<List<AdminUser>> users(String query);
  Future<void> setBlocked(String userId, bool blocked);
  Future<List<AdminOrder>> orders({bool onlyHidden = false});
  Future<void> setOrderHidden(int orderId, bool hidden);
  Future<List<AdminCategory>> categories();
  Future<void> setCategoryActive(int categoryId, bool active);
}

abstract class ChatRepo {
  /// Мои чаты, где есть движение — сверху.
  Future<List<ChatSummary>> chats();

  /// Переписка по заказу, старые сверху.
  Future<List<ChatMessage>> messages(int orderId);

  /// Отправить текст и, по желанию, фото.
  Future<ChatMessage> send(int orderId, String text, {PreparedPhoto? photo});

  /// Прочитал всё в этом чате.
  Future<void> markRead(int orderId);

  /// Пожаловаться на сообщение собеседника.
  Future<void> report(int messageId, ReportReason reason);

  /// Следить за новыми сообщениями в открытом чате. null — перестать.
  void watch(int? orderId, void Function() onChange);
}

abstract class ReviewRepo {
  /// Видимые отзывы о мастере, новые сверху.
  Future<List<Review>> forExecutor(String executorId);

  /// Оставить или поправить отзыв по своему закрытому заказу.
  Future<Review> leave(int orderId, int rating, String text);

  /// Ответ мастера на отзыв о нём.
  Future<Review> reply(int reviewId, String text);

  /// Пожаловаться на отзыв.
  Future<void> report(int reviewId, ReportReason reason, {String comment = ''});
}

abstract class NoticeRepo {
  /// Последние 100 своих уведомлений, новые сверху.
  Future<List<Notice>> list();

  /// Отметить прочитанными все до этого номера включительно.
  Future<void> markRead(int upToId);

  /// Следить за новыми уведомлениями пользователя: [onChange] вызывается, когда пришло новое.
  /// null — перестать следить (выход).
  void watch(String? userId, void Function() onChange);

  /// Запомнить телефон для пушей. [platform] — android или ios.
  Future<void> registerDevice(String token, String platform);

  /// Забыть телефон: при выходе из аккаунта пуши на него больше не идут.
  Future<void> unregisterDevice(String token);
}

/// Что сделать перед выходом из аккаунта, пока вход ещё действует (например, забыть телефон для пушей).
Future<void> Function()? beforeSignOut;

/// Магазины стройматериалов и пункты проката.
abstract class ShopRepo {
  /// Активные магазины для разделов. Читать можно и без входа.
  Future<List<Shop>> shops();

  // Дальше — только для администратора. Права проверяет сервер, не админу он откажет.

  /// Все магазины, скрытые тоже.
  Future<List<Shop>> adminShops();

  /// Создать (у черновика нет id) или изменить магазин. Возвращает его id.
  Future<int> save(ShopDraft d);
  Future<void> setActive(int shopId, bool active);
  Future<void> delete(int shopId);
}

abstract class ListingRepo {
  /// Свои объявления, включая скрытые, в порядке создания.
  Future<List<Listing>> mine();

  /// Создать (у черновика нет id) или поправить своё объявление.
  Future<Listing> save(ListingDraft draft);

  /// Удалить вместе с фото.
  Future<void> delete(Listing listing);

  /// Как у фото работ: [after] держит порядок при параллельной отправке.
  Future<WorkPhoto> addPhoto(int listingId, PreparedPhoto photo, {Future<void>? after});

  Future<void> removePhoto(WorkPhoto photo);
}

/// Избранные мастера. Пока хранятся на телефоне до перезапуска приложения;
/// перенос в таблицу favorites — вместе с заказами.
class Favorites extends ChangeNotifier {
  final Set<String> _ids = {};

  Set<String> get ids => Set.unmodifiable(_ids);

  bool contains(String id) => _ids.contains(id);

  void toggle(String id) {
    if (!_ids.remove(id)) _ids.add(id);
    notifyListeners();
  }

  void clear() {
    _ids.clear();
    notifyListeners();
  }
}

final Favorites favorites = Favorites();

late AuthService auth;
late CatalogRepo catalogRepo;
late ExecutorRepo executorRepo;
late OrderRepo orderRepo;
late ListingRepo listingRepo;
late ResponseRepo responseRepo;
late NoticeRepo noticeRepo;
late ReviewRepo reviewRepo;
late ChatRepo chatRepo;
late AdminRepo adminRepo;
late ShopRepo shopRepo;

/// Растёт, когда меняются данные каталога (например, мастер сохранил анкету).
/// Экран каталога слушает его и перезагружается.
final ValueNotifier<int> catalogRevision = ValueNotifier(0);

/// Своя анкета мастера. null — не вошёл или анкеты ещё нет.
/// Обновляется сама при входе, выходе и сохранении анкеты.
final ValueNotifier<Executor?> myExecutor = ValueNotifier(null);

Future<void> refreshMyExecutor() async {
  if (!auth.isSignedIn) {
    myExecutor.value = null;
    return;
  }
  try {
    myExecutor.value = await executorRepo.mine();
  } on BackendFailure {
    // Нет связи: оставляем то, что уже знаем.
  }
}

/// Растёт, когда меняются отклики (свои или на мои заказы): экраны заказов перечитывают их.
final ValueNotifier<int> responsesRevision = ValueNotifier(0);

/// Свои чаты. null — не вошёл или ещё не загрузились.
final ValueNotifier<List<ChatSummary>?> myChats = ValueNotifier(null);

Future<void> refreshChats() async {
  if (!auth.isSignedIn) {
    myChats.value = null;
    return;
  }
  try {
    myChats.value = await chatRepo.chats();
  } on BackendFailure {
    // Нет связи: оставляем то, что уже знаем.
  }
}

/// Свои уведомления. null — не вошёл или ещё не загрузились.
final ValueNotifier<List<Notice>?> myNotices = ValueNotifier(null);

int get unreadNotices => myNotices.value?.where((n) => !n.isRead).length ?? 0;

Future<void> refreshNotices() async {
  if (!auth.isSignedIn) {
    myNotices.value = null;
    return;
  }
  try {
    myNotices.value = await noticeRepo.list();
  } on BackendFailure {
    // Нет связи: оставляем то, что уже знаем.
  }
}

/// Отметить всё показанное прочитанным. Сразу на телефоне, потом на сервере.
Future<void> markNoticesRead() async {
  final list = myNotices.value;
  if (list == null || list.every((n) => n.isRead)) return;
  myNotices.value = [
    for (final n in list)
      Notice(
        id: n.id,
        kind: n.kind,
        orderId: n.orderId,
        title: n.title,
        body: n.body,
        createdAt: n.createdAt,
        isRead: true,
      ),
  ];
  try {
    await noticeRepo.markRead(list.first.id);
  } on BackendFailure {
    // Не страшно: в следующий раз отметится снова.
  }
}

String? _watching;

/// Подписка на новые уведомления следует за входом и выходом.
void _rewatchNotices() {
  final uid = auth.account?.id;
  if (uid == _watching) return;
  _watching = uid;
  noticeRepo.watch(uid, () {
    refreshNotices();
    refreshChats();
    // Пришло уведомление — значит, изменились отклики или заказы.
    responsesRevision.value++;
  });
}

/// Свои заказы. null — не вошёл или ещё не загрузились.
final ValueNotifier<List<Order>?> myOrders = ValueNotifier(null);

Future<void> refreshMyOrders() async {
  if (!auth.isSignedIn) {
    myOrders.value = null;
    return;
  }
  try {
    myOrders.value = await orderRepo.mine();
  } on BackendFailure {
    // Нет связи: оставляем то, что уже знаем.
  }
}

Future<void> initBackend() async {
  if (isDemo) {
    final d = DemoBackend();
    auth = d.auth;
    catalogRepo = d.catalog;
    executorRepo = d.executors;
    orderRepo = d.orders;
    listingRepo = d.listings;
    responseRepo = d.responses;
    noticeRepo = d.notices;
    reviewRepo = d.reviews;
    chatRepo = d.chats;
    adminRepo = d.admin;
    shopRepo = d.shops;
  } else {
    final s = await SupabaseBackend.init(url: _supabaseUrl, key: _supabaseKey);
    auth = s.auth;
    catalogRepo = s.catalog;
    executorRepo = s.executors;
    orderRepo = s.orders;
    listingRepo = s.listings;
    responseRepo = s.responses;
    noticeRepo = s.notices;
    reviewRepo = s.reviews;
    chatRepo = s.chats;
    adminRepo = s.admin;
    shopRepo = s.shops;
  }
  auth.addListener(refreshMyExecutor);
  catalogRevision.addListener(refreshMyExecutor);
  auth.addListener(refreshMyOrders);
  // Пришёл отклик или выбрали исполнителя: число откликов и статусы в «Моих заказах» меняются.
  responsesRevision.addListener(refreshMyOrders);
  auth.addListener(refreshNotices);
  auth.addListener(refreshChats);
  // Выбрали исполнителя — появился новый чат.
  responsesRevision.addListener(refreshChats);
  auth.addListener(_rewatchNotices);
  _rewatchNotices();
  await Future.wait([refreshMyExecutor(), refreshMyOrders(), refreshNotices(), refreshChats()]);
}
