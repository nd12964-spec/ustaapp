// Админка: модели и подписи. Чистая логика, тесты в test/admin_logic_test.dart.

import 'l10n.dart';
import 'models.dart';

/// Жалоба, собранная по тому, на что жалуются: отзыв или сообщение.
class AdminReport {
  const AdminReport({
    required this.targetKind,
    required this.targetId,
    required this.count,
    required this.reasons,
    required this.status,
    required this.lastAt,
    this.comments = const [],
    this.text = '',
    this.rating,
    this.hasPhoto = false,
    this.hidden = false,
    this.authorId,
    this.authorName = '',
    this.authorBlocked = false,
  });

  /// review или message.
  final String targetKind;
  final int targetId;

  /// Сколько человек пожаловались.
  final int count;
  final List<String> reasons;
  final List<String> comments;

  /// new, accepted (скрыто) или rejected (оставлено).
  final String status;
  final DateTime lastAt;
  final String text;
  final int? rating;
  final bool hasPhoto;
  final bool hidden;
  final String? authorId;
  final String authorName;
  final bool authorBlocked;

  bool get isNew => status == 'new';
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.name,
    required this.phone,
    required this.createdAt,
    this.isBlocked = false,
    this.isAdmin = false,
    this.isExecutor = false,
    this.orders = 0,
    this.reports = 0,
  });

  final String id;
  final String name;

  /// В виде +996XXXXXXXXX.
  final String phone;
  final bool isBlocked;
  final bool isAdmin;
  final bool isExecutor;
  final int orders;

  /// Сколько жалоб на его отзывы и сообщения.
  final int reports;
  final DateTime createdAt;
}

class AdminOrder {
  const AdminOrder({required this.order, required this.hidden, required this.customerName});

  final Order order;
  final bool hidden;
  final String customerName;
}

class AdminCategory {
  const AdminCategory({
    required this.id,
    required this.groupId,
    required this.name,
    required this.icon,
    required this.isActive,
    this.executors = 0,
    this.orders = 0,
  });

  final int id;
  final String groupId;
  final String name;
  final String icon;
  final bool isActive;
  final int executors;
  final int orders;
}

/// Причины жалоб: код из базы → подпись.
String reasonLabel(String code) {
  for (final e in reportReasonCodes.entries) {
    if (e.value == code) return reportReasonLabels[e.key]!;
  }
  return code;
}

/// Доля заказов с откликом за сутки: «67%», или «—», если заказов ещё нет.
String percent(int part, int whole) => whole == 0 ? '—' : '${(part * 100 / whole).round()}%';

/// Что показать в карточке жалобы вместо текста.
String reportPreview(AdminReport r) {
  final text = r.text.trim();
  if (text.isNotEmpty) return text;
  if (r.hasPhoto) return t('Фото без текста', 'Текстсиз сүрөт');
  if (r.targetKind == 'review') return t('Отзыв без текста', 'Текстсиз пикир');
  return t('Сообщение удалено', 'Билдирүү өчүрүлгөн');
}

String reportKindLabel(AdminReport r) =>
    r.targetKind == 'review' ? t('Отзыв', 'Пикир') : t('Сообщение в чате', 'Чаттагы билдирүү');
