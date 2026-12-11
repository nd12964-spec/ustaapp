// Перевод интерфейса: у каждой русской надписи в lib/ должна быть кыргызская пара t('…', '…').
// Строки, которые переводить нельзя (значения для базы, поисковые слова, демо-тексты «от людей»),
// помечаются комментарием «ru-only» на той же строке.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:usta/catalog_logic.dart';
import 'package:usta/chat_logic.dart';
import 'package:usta/l10n.dart';
import 'package:usta/models.dart';

/// Демо-данные: тексты «написаны людьми» и показываются как есть.
const _skipFiles = {'lib/data.dart', 'lib/demo_data.dart', 'lib/geo_data.dart', 'lib/shop_data.dart'};

final _cyr = RegExp('[А-Яа-яЁё]');

/// Строковый литерал в исходнике: где начинается и кончается, текст без вставок ${…}.
typedef _Lit = ({int start, int end, String text});

/// Находит все строковые литералы, включая вложенные во вставки: '${n} ${plural(n, 'мастер', …)}'.
/// Комментарии пропускает.
List<_Lit> _literals(String src) {
  final out = <_Lit>[];
  final n = src.length;
  late int Function(int i, bool untilBrace) code;

  int string(int i) {
    final q = src[i];
    final triple = i + 3 <= n && src.substring(i, i + 3) == q * 3;
    final raw = i > 0 && src[i - 1] == 'r';
    var j = i + (triple ? 3 : 1);
    final text = StringBuffer();
    while (j < n) {
      if (triple && j + 3 <= n && src.substring(j, j + 3) == q * 3) {
        j += 3;
        break;
      }
      if (!triple && src[j] == q) {
        j++;
        break;
      }
      if (src[j] == r'\' && !raw) {
        text.write(src.substring(j, (j + 2).clamp(0, n)));
        j += 2;
        continue;
      }
      if (src[j] == r'$' && j + 1 < n && src[j + 1] == '{' && !raw) {
        j = code(j + 2, true);
        continue;
      }
      text.write(src[j]);
      j++;
    }
    out.add((start: i, end: j, text: text.toString()));
    return j;
  }

  code = (int i, bool untilBrace) {
    var depth = 0;
    while (i < n) {
      if (src.startsWith('//', i)) {
        final e = src.indexOf('\n', i);
        i = e < 0 ? n : e;
        continue;
      }
      if (src.startsWith('/*', i)) {
        final e = src.indexOf('*/', i);
        i = e < 0 ? n : e + 2;
        continue;
      }
      final c = src[i];
      if (c == "'" || c == '"') {
        i = string(i);
        continue;
      }
      if (c == '{') depth++;
      if (c == '}') {
        if (depth == 0 && untilBrace) return i + 1;
        depth--;
      }
      i++;
    }
    return i;
  };
  code(0, false);
  return out;
}

final _tOpen = RegExp(r'(^|[^\w.])t\($');

/// Русские литералы в файле, которые не стоят в паре t('ru', 'ky') и не помечены «ru-only».
List<String> _untranslated(String path) {
  final src = File(path).readAsStringSync();
  final lits = _literals(src);
  final byEnd = {for (final l in lits) l.end: l};
  bool firstArg(int start) => _tOpen.hasMatch(src.substring(0, start).trimRight());
  final bad = <String>[];
  for (final l in lits) {
    if (!_cyr.hasMatch(l.text)) continue;
    final ls = src.lastIndexOf('\n', l.start) + 1;
    final le = src.indexOf('\n', l.start);
    if (src.substring(ls, le < 0 ? src.length : le).contains('ru-only')) continue;
    if (firstArg(l.start)) continue;
    final before = src.substring(0, l.start).trimRight();
    if (before.endsWith(',')) {
      final prev = byEnd[before.substring(0, before.length - 1).trimRight().length];
      if (prev != null && firstArg(prev.start)) continue;
    }
    final line = '\n'.allMatches(src.substring(0, l.start)).length + 1;
    bad.add('$path:$line: ${src.substring(l.start, l.end)}');
  }
  return bad;
}

void main() {
  test('у русских надписей в lib/ есть перевод', () {
    final missing = <String>[
      for (final f in Directory('lib').listSync().whereType<File>())
        if (f.path.endsWith('.dart') && !_skipFiles.contains(f.path.replaceAll(r'\', '/')))
          ..._untranslated(f.path.replaceAll(r'\', '/')),
    ];
    expect(missing, isEmpty, reason: 'Надписи без перевода:\n${missing.join('\n')}');
  });

  test('проверка перевода видит вложенные надписи', () {
    final dir = Directory.systemTemp.createTempSync('l10n');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/x.dart')..writeAsStringSync(r"""
final a = t('Да', 'Ооба');
final b = '$n ${plural(n, 'мастер', 'мастера', 'мастеров')}';
final c = 'Привет'; // ru-only
// 'Комментарий'
final d = '${x ? t('Мастер', 'Уста') : 'Заказчик'}';
""");
    final bad = _untranslated(f.path);
    expect(bad.length, 4, reason: bad.join('\n'));
    expect(bad.last, contains("'Заказчик'"));
  });

  test('t() и названия справочников переключаются вместе с языком', () {
    const cat = WorkCategory(1, 'repair', 'Электрика', 'Электр иштери', 'zap');
    const noKy = WorkCategory(2, 'repair', 'Сантехника', '', 'pipe');
    addTearDown(() => debugSetLang(Lang.ru));

    debugSetLang(Lang.ru);
    expect(t('Сохранить', 'Сактоо'), 'Сохранить');
    expect(cat.name, 'Электрика');

    debugSetLang(Lang.ky);
    expect(isKy, isTrue);
    expect(t('Сохранить', 'Сактоо'), 'Сактоо');
    expect(cat.name, 'Электр иштери');
    // Нет перевода в справочнике — показываем по-русски, а не пустое место.
    expect(noKy.name, 'Сантехника');
  });

  test('по-кыргызски: единицы цены и даты', () {
    addTearDown(() => debugSetLang(Lang.ru));
    final now = DateTime(2026, 12, 8, 12);

    debugSetLang(Lang.ru);
    expect(unitLabel('шт'), 'шт');
    expect(formatDay(DateTime(2026, 12, 5, 10), now), '5 декабря');

    debugSetLang(Lang.ky);
    expect(unitLabel('шт'), 'даана');
    expect(unitLabel('м²'), 'м²');
    expect(formatDay(DateTime(2026, 12, 5, 10), now), '5-декабрь');
    expect(formatDay(DateTime(2025, 1, 3, 10), now), '2025-ж. 3-январь');
    expect(formatDay(DateTime(2026, 12, 8, 9), now), 'Бүгүн');
  });
}
