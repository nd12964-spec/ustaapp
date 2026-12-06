// Заказ до публикации, проверка шагов и подписи. Чистая логика, тесты в test/order_logic_test.dart.

import 'models.dart';

const maxOrderPhotos = 6;
const minDescription = 10;
const maxDescription = 2000;
const maxBudget = 100000000;

/// Заказ в форме, пока его заполняют.
class OrderDraft {
  OrderDraft({
    this.id,
    this.categoryId,
    this.description = '',
    this.districtId,
    this.budgetKind = BudgetKind.offer,
    this.budgetMin,
    this.budgetMax,
    this.isUrgent = false,
    this.targetExecutorId,
  });

  factory OrderDraft.from(Order o) => OrderDraft(
        id: o.id,
        categoryId: o.categoryId,
        description: o.description,
        districtId: o.districtId,
        budgetKind: o.budget.kind,
        budgetMin: o.budget.min,
        budgetMax: o.budget.max,
        isUrgent: o.isUrgent,
        targetExecutorId: o.targetExecutorId,
      );

  /// null — новый заказ.
  int? id;
  int? categoryId;
  String description;
  int? districtId;
  BudgetKind budgetKind;
  int? budgetMin;
  int? budgetMax;
  bool isUrgent;

  /// Прямой заказ этому мастеру. Задаётся только при создании.
  String? targetExecutorId;

  Budget get budget => switch (budgetKind) {
        BudgetKind.fixed => Budget.fixed(budgetMin ?? 0),
        BudgetKind.range => Budget.range(budgetMin ?? 0, budgetMax ?? 0),
        BudgetKind.offer => const Budget.offer(),
      };

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'category_id': categoryId,
        'description': description.trim(),
        'district_id': districtId,
        'budget_kind': budgetKind.name,
        'budget_min': budgetKind == BudgetKind.offer ? null : budgetMin,
        'budget_max': budgetKind == BudgetKind.range ? budgetMax : null,
        'is_urgent': isUrgent,
        if (id == null && targetExecutorId != null) 'target_executor_id': targetExecutorId,
      };
}

/// Шаг 1: что нужно сделать. Пустой список — всё в порядке.
List<String> validateOrderWhat(OrderDraft d) {
  final text = d.description.trim();
  return [
    if (text.length < minDescription) 'Опишите задачу подробнее: хотя бы $minDescription букв',
    if (text.length > maxDescription) 'Описание длиннее $maxDescription знаков',
    if (d.categoryId == null) 'Выберите категорию',
  ];
}

/// Шаг 2: где и за сколько.
List<String> validateOrderWhereBudget(OrderDraft d) {
  final min = d.budgetMin ?? 0, max = d.budgetMax ?? 0;
  return [
    if (d.districtId == null) 'Выберите район',
    if (d.budgetKind == BudgetKind.fixed && min <= 0) 'Укажите бюджет',
    if (d.budgetKind == BudgetKind.range && min <= 0) 'Укажите, от скольки',
    if (d.budgetKind == BudgetKind.range && min > 0 && max <= min) 'Бюджет «до» должен быть больше, чем «от»',
    if (d.budgetKind != BudgetKind.offer && (min > maxBudget || max > maxBudget)) 'Слишком большой бюджет',
  ];
}

List<String> validateOrderDraft(OrderDraft d) => [...validateOrderWhat(d), ...validateOrderWhereBudget(d)];

/// «12 500». Тысячи отделяются неразрывным пробелом.
String formatSom(int n) {
  final digits = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(' ');
    buf.write(digits[i]);
  }
  return buf.toString();
}

/// «5 000 сом», «5 000–10 000 сом», «Предложите цену».
String formatBudget(Budget b) => switch (b.kind) {
      BudgetKind.fixed => '${formatSom(b.min ?? 0)} сом',
      BudgetKind.range => '${formatSom(b.min ?? 0)}–${formatSom(b.max ?? 0)} сом',
      BudgetKind.offer => 'Предложите цену',
    };

const _months = ['янв', 'фев', 'мар', 'апр', 'мая', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'];

/// Когда создан заказ: «только что», «15 мин назад», «3 ч назад», «вчера», «5 дек».
/// Время сравнивается в часовом поясе телефона.
String formatWhen(DateTime at, DateTime now) {
  final a = at.toLocal(), n = now.toLocal();
  final diff = n.difference(a);
  if (diff.inMinutes < 1) return 'только что';
  if (diff.inMinutes < 60) return '${diff.inMinutes} мин назад';
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(a.year, a.month, a.day);
  if (day == today) return '${diff.inHours} ч назад';
  if (day == today.subtract(const Duration(days: 1))) return 'вчера';
  final date = '${a.day} ${_months[a.month - 1]}';
  return a.year == n.year ? date : '$date ${a.year}';
}
