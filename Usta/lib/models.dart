// Модели первой версии. Повторяют таблицы из supabase/migrations.

import 'dart:typed_data';

import 'l10n.dart';

/// Точка на карте: широта и долгота.
typedef GeoPoint = ({double lat, double lng});

/// Населённый пункт: город или «село области» (всё, что не город). Справочник — lib/geo_data.dart.
class District {
  const District(this.id, this.nameRu, this.nameKy, {this.regionId = 1, this.lat, this.lng, this.isCity = true});

  final int id;
  final String nameRu;
  final String nameKy;

  /// Область (или Бишкек/Ош как отдельный регион).
  final int regionId;

  /// Центр города для карты. У «сёл области» координат нет.
  final double? lat;
  final double? lng;
  final bool isCity;

  /// Название на языке интерфейса.
  String get name => pickName(nameRu, nameKy);
}

class CategoryGroup {
  const CategoryGroup(this.id, this.nameRu, this.nameKy);

  final String id;
  final String nameRu;
  final String nameKy;

  /// Название на языке интерфейса.
  String get name => pickName(nameRu, nameKy);
}

class WorkCategory {
  const WorkCategory(this.id, this.groupId, this.nameRu, this.nameKy, this.icon);

  final int id;
  final String groupId;
  final String nameRu;
  final String nameKy;

  /// Название на языке интерфейса.
  String get name => pickName(nameRu, nameKy);

  /// Имя иконки из lib/icons.dart.
  final String icon;
}

enum ExecutorKind { master, brigade }

/// Цена «от»: «Укладка плитки — от 700 сом/м²».
class PriceFrom {
  const PriceFrom(this.title, this.amountSom, [this.unit = '']);

  final String title;
  final int amountSom;
  final String unit;
}

/// Фото работы. На сервере у него адреса большой и маленькой копии, в демо — сами картинки в памяти.
class WorkPhoto {
  const WorkPhoto({
    required this.id,
    this.path = '',
    this.url,
    this.thumbUrl,
    this.bytes,
    this.thumbBytes,
  });

  final int id;

  /// Путь в хранилище. В демо пустой. Он же ключ хранения на телефоне: ссылка на закрытое фото меняется.
  final String path;
  final String? url;
  final String? thumbUrl;
  final Uint8List? bytes;
  final Uint8List? thumbBytes;
}

class Executor {
  const Executor({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.kind,
    required this.categoryIds,
    required this.districtIds,
    this.coversCountry = false,
    this.regionIds = const [],
    this.brigadeSize,
    this.about = '',
    this.experienceYears,
    this.prices = const [],
    this.photoCount = 0,
    this.photos = const [],
    this.isActive = true,
    this.isVerified = false,
    this.rating,
    this.reviewsCount = 0,
  });

  final String id;
  final String firstName;
  final String lastName;
  final ExecutorKind kind;
  final int? brigadeSize;
  final String about;
  final int? experienceYears;
  final List<int> categoryIds;

  /// Где работает: вся страна, целые области ([regionIds]) и отдельные города ([districtIds]).
  final bool coversCountry;
  final List<int> regionIds;
  final List<int> districtIds;
  final List<PriceFrom> prices;

  /// Сколько фото работ загружено. У выдуманных мастеров в демо вместо фото штриховка.
  final int photoCount;
  final List<WorkPhoto> photos;
  final bool isActive;
  final bool isVerified;

  /// Средняя оценка. null, пока нет ни одного отзыва.
  final double? rating;
  final int reviewsCount;

  /// «Азамат Т.»: фамилия сокращается до буквы, как в карточках.
  String get displayName {
    final l = lastName.trim();
    return l.isEmpty ? firstName : '$firstName ${l.substring(0, 1)}.';
  }

  /// Самая низкая цена «от» среди всех, для карточки в списке.
  PriceFrom? get lowestPrice {
    if (prices.isEmpty) return null;
    return prices.reduce((a, b) => a.amountSom <= b.amountSom ? a : b);
  }
}

enum BudgetKind { fixed, range, offer }

/// Бюджет заказа: ровно столько, вилка «от–до» или «предложите цену».
class Budget {
  const Budget.fixed(int amount)
      : kind = BudgetKind.fixed,
        min = amount,
        max = null;
  const Budget.range(int this.min, int this.max) : kind = BudgetKind.range;
  const Budget.offer()
      : kind = BudgetKind.offer,
        min = null,
        max = null;

  final BudgetKind kind;
  final int? min;
  final int? max;
}

/// Путь заказа: ждёт откликов → мастер выбран → закрыт. Отменить можно на первых двух шагах.
enum OrderStatus { open, assigned, closed, cancelled }

class Order {
  const Order({
    required this.id,
    required this.customerId,
    required this.categoryId,
    required this.description,
    required this.districtId,
    required this.budget,
    required this.createdAt,
    this.isUrgent = false,
    this.isDirect = false,
    this.targetExecutorId,
    this.status = OrderStatus.open,
    this.photos = const [],
    this.selectedExecutorId,
    this.selectedAt,
    this.closedAt,
    this.responsesCount = 0,
    this.review,
  });

  final int id;
  final String customerId;
  final int categoryId;
  final String description;
  final int districtId;
  final Budget budget;
  final bool isUrgent;

  /// Прямой заказ одному мастеру. [targetExecutorId] пуст, если мастер удалил аккаунт.
  final bool isDirect;
  final String? targetExecutorId;
  final OrderStatus status;
  final DateTime createdAt;
  final List<WorkPhoto> photos;

  /// Выбранный исполнитель. Пуст, пока не выбран или если мастер удалил аккаунт.
  final String? selectedExecutorId;
  final DateTime? selectedAt;
  final DateTime? closedAt;
  final int responsesCount;

  /// Мой отзыв о мастере по этому заказу. Есть только у закрытого.
  final Review? review;

  /// Ждёт откликов: можно править, мастера откликаются.
  bool get isOpen => status == OrderStatus.open;

  /// Ещё в работе: ждёт откликов или мастер выбран.
  bool get isActive => status == OrderStatus.open || status == OrderStatus.assigned;
}

/// Отклик мастера на заказ: цена и сообщение.
class OrderResponse {
  const OrderResponse({
    required this.id,
    required this.orderId,
    required this.executorId,
    required this.price,
    required this.message,
    required this.createdAt,
  });

  final int id;
  final int orderId;
  final String executorId;
  final int price;
  final String message;
  final DateTime createdAt;
}

/// Вторая сторона заказа после выбора исполнителя: имя и номер.
class Contact {
  const Contact({required this.firstName, required this.lastName, required this.phone});

  final String firstName;
  final String lastName;

  /// В виде +996XXXXXXXXX.
  final String phone;

  /// «Азамат Т.»: фамилия буквой, как везде в приложении (так обещано при регистрации).
  String get name {
    final f = firstName.trim(), l = lastName.trim();
    return l.isEmpty ? f : '$f ${l.substring(0, 1)}.';
  }
}

/// Объявление мастера или бригады: «Установка унитаза — от 1 500 сом» со своими фото.
/// Где работает исполнитель по объявлению — то же, что в анкете.
class Listing {
  const Listing({
    required this.id,
    required this.executorId,
    required this.categoryId,
    required this.title,
    required this.createdAt,
    DateTime? updatedAt,
    this.description = '',
    this.priceFrom,
    this.unit = '',
    this.photos = const [],
    this.isActive = true,
  }) : updatedAt = updatedAt ?? createdAt;

  final int id;
  final String executorId;
  final int categoryId;
  final String title;
  final String description;

  /// Цена «от» в сомах. null — «цена договорная».
  final int? priceFrom;
  final String unit;
  final List<WorkPhoto> photos;

  /// Мастер сам может скрыть объявление, не удаляя.
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  PriceFrom? get price => priceFrom == null ? null : PriceFrom(title, priceFrom!, unit);
}

/// Кому и о чём уведомление. Совпадает с полем kind в таблице notifications.
enum NoticeKind { newOrder, directOrder, newResponse, selected, notSelected, closeReminder, newReview, newMessage }

const noticeKindNames = {
  'new_order': NoticeKind.newOrder,
  'direct_order': NoticeKind.directOrder,
  'new_response': NoticeKind.newResponse,
  'selected': NoticeKind.selected,
  'not_selected': NoticeKind.notSelected,
  'close_reminder': NoticeKind.closeReminder,
  'new_review': NoticeKind.newReview,
  'new_message': NoticeKind.newMessage,
};

/// Уведомление внутри приложения.
class Notice {
  const Notice({
    required this.id,
    required this.kind,
    required this.title,
    required this.createdAt,
    this.body = '',
    this.orderId,
    this.isRead = false,
  });

  final int id;
  final NoticeKind kind;
  final int? orderId;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;

  /// Про мой заказ (я заказчик) или про чужой (я мастер).
  bool get isAboutMyOrder => kind == NoticeKind.newResponse || kind == NoticeKind.closeReminder;
}

/// Отзыв заказчика о мастере после закрытого заказа.
class Review {
  const Review({
    required this.id,
    required this.orderId,
    required this.executorId,
    required this.rating,
    required this.createdAt,
    this.text = '',
    this.author = '',
    this.reply,
    this.repliedAt,
    this.isMine = false,
  });

  final int id;
  final int orderId;
  final String executorId;

  /// От 1 до 5.
  final int rating;
  final String text;

  /// «Айгуль С.»
  final String author;

  /// Ответ мастера. null — ещё не ответил.
  final String? reply;
  final DateTime? repliedAt;
  final DateTime createdAt;

  /// Я автор этого отзыва.
  final bool isMine;

  /// После ответа мастера отзыв не меняется.
  bool get canEdit => isMine && reply == null;
}

/// Причина жалобы. Совпадает с полем reason в таблице reports.
enum ReportReason { insult, fake, personalData, spam, other }

Map<ReportReason, String> get reportReasonLabels => {
      ReportReason.insult: t('Оскорбления или грубость', 'Кордоо же оройлук'),
      ReportReason.fake: t('Неправда или накрутка', 'Калп же жасалма баа'),
      ReportReason.personalData: t('Личные данные: телефон, адрес', 'Жеке маалымат: телефон, дарек'),
      ReportReason.spam: t('Реклама или спам', 'Жарнама же спам'),
      ReportReason.other: t('Другое', 'Башка'),
    };

const reportReasonCodes = {
  ReportReason.insult: 'insult',
  ReportReason.fake: 'fake',
  ReportReason.personalData: 'personal_data',
  ReportReason.spam: 'spam',
  ReportReason.other: 'other',
};

/// Сообщение в чате заказа.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.orderId,
    required this.senderId,
    required this.createdAt,
    this.text = '',
    this.photo,
    this.readAt,
  });

  final int id;
  final int orderId;
  final String senderId;
  final String text;

  /// Фото к сообщению. В закрытом хранилище: ссылка временная.
  final WorkPhoto? photo;

  /// Когда прочитал получатель. null — ещё не прочитал.
  final DateTime? readAt;
  final DateTime createdAt;
}

/// Чат в списке: заказ, собеседник, последнее сообщение, сколько непрочитанных.
class ChatSummary {
  const ChatSummary({
    required this.orderId,
    required this.categoryId,
    required this.description,
    required this.status,
    required this.iAmCustomer,
    required this.otherName,
    required this.sortAt,
    this.last,
    this.unread = 0,
  });

  final int orderId;
  final int categoryId;
  final String description;
  final OrderStatus status;
  final bool iAmCustomer;
  final String otherName;
  final ChatMessage? last;
  final int unread;
  final DateTime sortAt;

  /// В отменённом заказе переписка только читается.
  bool get canWrite => status == OrderStatus.assigned || status == OrderStatus.closed;
}

/// Раздел главной кроме мастеров: стройматериалы или аренда.
enum ShopSection { materials, rental }

/// Группа подкатегорий: «Стройматериалы», «Инструмент», «Техника».
class ShopGroup {
  const ShopGroup(this.id, this.section, this.nameRu, this.nameKy);

  final String id;
  final ShopSection section;
  final String nameRu;
  final String nameKy;

  String get name => pickName(nameRu, nameKy);
}

/// Подкатегория магазинов: «Цемент и сухие смеси», «Экскаваторы». Справочник — lib/shop_data.dart.
class ShopCategory {
  const ShopCategory(this.id, this.groupId, this.nameRu, this.nameKy, this.icon);

  final int id;
  final String groupId;
  final String nameRu;
  final String nameKy;

  /// Имя иконки из lib/icons.dart.
  final String icon;

  String get name => pickName(nameRu, nameKy);
}

/// Магазин стройматериалов или пункт проката. Добавляет администратор.
/// Тексты (название, адрес, часы, описание) пишет магазин, они не переводятся.
class Shop {
  const Shop({
    required this.id,
    required this.name,
    required this.categoryIds,
    required this.districtId,
    this.address = '',
    this.point,
    this.phone = '',
    this.whatsapp = '',
    this.hours = '',
    this.about = '',
    this.delivery = false,
    this.isActive = true,
  });

  final int id;
  final String name;
  final List<int> categoryIds;

  /// Город или «село области».
  final int districtId;
  final String address;
  final GeoPoint? point;
  final String phone;

  /// Номер WhatsApp, если отличается от телефона. Пусто — WhatsApp на основной номер.
  final String whatsapp;
  final String hours;
  final String about;

  /// Привозит на объект.
  final bool delivery;

  /// false — скрыт администратором: в разделах его нет, в админке виден.
  final bool isActive;
}
