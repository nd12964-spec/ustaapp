// Номер телефона и проверка анкеты мастера. Чистая логика, тесты в test/profile_logic_test.dart.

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
  if (v.isEmpty) return required ? 'Укажите $field' : null;
  if (v.length > 60) return 'Слишком длинно';
  if (!RegExp(r'\p{L}', unicode: true).hasMatch(v)) return 'Нужны буквы';
  return null;
}

/// Анкета мастера до сохранения.
class ExecutorDraft {
  ExecutorDraft({
    this.kind = ExecutorKind.master,
    this.brigadeSize,
    Set<int>? categoryIds,
    Set<int>? districtIds,
    this.experienceYears,
    this.about = '',
    List<PriceFrom>? prices,
    this.isActive = true,
  })  : categoryIds = categoryIds ?? {},
        districtIds = districtIds ?? {},
        prices = prices ?? [];

  factory ExecutorDraft.from(Executor e) => ExecutorDraft(
        kind: e.kind,
        brigadeSize: e.brigadeSize,
        categoryIds: e.categoryIds.toSet(),
        districtIds: e.districtIds.toSet(),
        experienceYears: e.experienceYears,
        about: e.about,
        prices: List.of(e.prices),
        isActive: e.isActive,
      );

  ExecutorKind kind;
  int? brigadeSize;
  Set<int> categoryIds;
  Set<int> districtIds;
  int? experienceYears;
  String about;
  List<PriceFrom> prices;
  bool isActive;

  Map<String, Object?> toJson() => {
        'kind': kind.name,
        'brigade_size': kind == ExecutorKind.brigade ? brigadeSize : null,
        'category_ids': categoryIds.toList()..sort(),
        'district_ids': districtIds.toList()..sort(),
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
  if (d.categoryIds.isEmpty) errors.add('Выберите хотя бы одну специальность');
  if (d.districtIds.isEmpty) errors.add('Выберите хотя бы один район');
  if (d.kind == ExecutorKind.brigade) {
    final s = d.brigadeSize;
    if (s == null || s < 2 || s > 100) errors.add('Укажите, сколько человек в бригаде: от 2 до 100');
  }
  final exp = d.experienceYears;
  if (exp != null && (exp < 0 || exp > 70)) errors.add('Опыт — от 0 до 70 лет');
  if (d.about.trim().length > maxAbout) errors.add('Рассказ о себе — не длиннее $maxAbout символов');
  if (d.prices.length > maxPrices) errors.add('Не больше $maxPrices цен');
  for (final p in d.prices) {
    if (p.title.trim().isEmpty) {
      errors.add('У каждой цены должно быть название работы');
      break;
    }
  }
  for (final p in d.prices) {
    if (p.amountSom <= 0) {
      errors.add('Цена должна быть больше нуля');
      break;
    }
  }
  return errors;
}
