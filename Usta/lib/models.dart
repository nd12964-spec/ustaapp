// Модели первой версии. Повторяют таблицы из supabase/migrations.

import 'dart:typed_data';

class District {
  const District(this.id, this.nameRu, this.nameKy);

  final int id;
  final String nameRu;
  final String nameKy;
}

class CategoryGroup {
  const CategoryGroup(this.id, this.nameRu, this.nameKy);

  final String id;
  final String nameRu;
  final String nameKy;
}

class WorkCategory {
  const WorkCategory(this.id, this.groupId, this.nameRu, this.nameKy, this.icon);

  final int id;
  final String groupId;
  final String nameRu;
  final String nameKy;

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
/// Районы у объявления те же, что в анкете исполнителя.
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
enum NoticeKind { newOrder, directOrder, newResponse, selected, notSelected, closeReminder }

const noticeKindNames = {
  'new_order': NoticeKind.newOrder,
  'direct_order': NoticeKind.directOrder,
  'new_response': NoticeKind.newResponse,
  'selected': NoticeKind.selected,
  'not_selected': NoticeKind.notSelected,
  'close_reminder': NoticeKind.closeReminder,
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
