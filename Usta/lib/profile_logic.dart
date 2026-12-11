// Номер телефона и проверка анкеты мастера. Чистая логика, тесты в test/profile_logic_test.dart.

import 'l10n.dart';
import 'geo.dart';
import 'models.dart';

/// Приводит кыргызстанский номер к виду +996XXXXXXXXX. Если номер не похож на наш, вернёт null.
///
/// Понимает «0555 12 34 56», «555123456», «+996 (555) 12-34-56», «996555123456».
String? normalizeKgPhone(String input) {
  var d = input.replaceAll(RegExp(r'\D'), '');
  if (d.length == 12 && d.startsWith('996')) {
    d = d.substring(3);
  } else if (d.length == 10 && d.startsWith('0')) {
    d = d.substring(1);
  }
  if (d.length != 9) return null;
  if (!RegExp(r'^[2-9]').hasMatch(d)) return null;
  return '+996$d';
}

/// «+996 555 123 456». Чужие номера возвращает как есть.
String formatKgPhone(String phone) {
  final n = normalizeKgPhone(phone);
  if (n == null) return phone;
  final d = n.substring(4);
  return '+996 ${d.substring(0, 3)} ${d.substring(3, 6)} ${d.substring(6)}';
}

/// Имя или фамилия: 1–60 символов, хотя бы одна буква. null — всё в порядке.
String? validatePersonName(String value, {required String field, bool required = true}) {
  final v = value.trim();
  if (v.isEmpty) return required ? t('Укажите $field', '$field жазыңыз') : null;
  if (v.length > 60) return t('Слишком длинно', 'Өтө узун');
  if (!RegExp(r'\p{L}', unicode: true).hasMatch(v)) return t('Нужны буквы', 'Тамгалар керек');
  return null;
}

/// Анкета мастера до сохранения.
class ExecutorDraft {
  ExecutorDraft({
    this.kind = ExecutorKind.master,
    this.brigadeSize,
    Set<int>? categoryIds,
    this.area = const Area(),
    this.experienceYears,
    this.about = '',
    List<PriceFrom>? prices,
    this.isActive = true,
  })  : categoryIds = categoryIds ?? {},
        prices = prices ?? [];

  factory ExecutorDraft.from(Executor e) => ExecutorDraft(
        kind: e.kind,
        brigadeSize: e.brigadeSize,
        categoryIds: e.categoryIds.toSet(),
        area: Area.of(e),
        experienceYears: e.experienceYears,
        about: e.about,
        prices: List.of(e.prices),
        isActive: e.isActive,
      );

  ExecutorKind kind;
  int? brigadeSize;
  Set<int> categoryIds;

  /// Где работает: вся страна, области, города.
  Area area;
  int? experienceYears;
  String about;
  List<PriceFrom> prices;
  bool isActive;

  Map<String, Object?> toJson() => {
        'kind': kind.name,
        'brigade_size': kind == ExecutorKind.brigade ? brigadeSize : null,
        'category_ids': categoryIds.toList()..sort(),
        ...area.toJson(),
        'experience_years': experienceYears,
        'about': about.trim(),
        'prices': [
          for (final p in prices) {'title': p.title.trim(), 'amount_som': p.amountSom, 'unit': p.unit.trim()},
        ],
        'is_active': isActive,
      };
}

const maxPrices = 10;
const maxAbout = 1000;

/// Ошибки анкеты, понятные человеку. Пустой список — можно сохранять.
List<String> validateExecutorDraft(ExecutorDraft d) {
  final errors = <String>[];
  if (d.categoryIds.isEmpty) errors.add(t('Выберите хотя бы одну специальность', 'Жок дегенде бир адистик тандаңыз'));
  if (d.area.isEmpty) errors.add(t('Выберите, где вы работаете', 'Кайда иштээриңизди тандаңыз'));
  if (d.kind == ExecutorKind.brigade) {
    final s = d.brigadeSize;
    if (s == null || s < 2 || s > 100)
      errors.add(t('Укажите, сколько человек в бригаде: от 2 до 100',
          'Бригадада канча адам бар экенин жазыңыз: 2ден 100гө чейин'));
  }
  final exp = d.experienceYears;
  if (exp != null && (exp < 0 || exp > 70)) errors.add(t('Опыт — от 0 до 70 лет', 'Тажрыйба — 0дөн 70 жылга чейин'));
  if (d.about.trim().length > maxAbout)
    errors.add(
        t('Рассказ о себе — не длиннее $maxAbout символов', 'Өзүңүз жөнүндө — $maxAbout белгиден ашпасын болбосун'));
  if (d.prices.length > maxPrices) errors.add(t('Не больше $maxPrices цен', 'Эң көп $maxPrices баа'));
  for (final p in d.prices) {
    if (p.title.trim().isEmpty) {
      errors.add(t('У каждой цены должно быть название работы', 'Ар бир баанын иш аталышы болушу керек'));
      break;
    }
  }
  for (final p in d.prices) {
    if (p.amountSom <= 0) {
      errors.add(t('Цена должна быть больше нуля', 'Баа нөлдөн көп болушу керек'));
      break;
    }
  }
  return errors;
}
