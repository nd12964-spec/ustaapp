// Язык интерфейса: русский или кыргызский. Выбор хранится на телефоне.
//
// Каждая надпись в коде пишется парой: t('Создать заказ', 'Буйрутма түзүү').
// Так перевод лежит рядом с местом, где его показывают, и его нельзя забыть:
// test/l10n_test.dart находит русские надписи без пары.
//
// Названия категорий и районов приходят с сервера на двух языках (nameRu / nameKy),
// для них есть [pickName]. Тексты, которые пишут люди (заказы, объявления, чат), не переводятся.

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum Lang { ru, ky }

const langNames = {Lang.ru: 'Русский', Lang.ky: 'Кыргызча'}; // ru-only: названия языков на своём языке

Lang _lang = Lang.ru;

/// Текущий язык.
Lang get lang => _lang;

bool get isKy => _lang == Lang.ky;

/// Надпись на текущем языке.
String t(String ru, String ky) => _lang == Lang.ky ? ky : ru;

/// Название из справочника на текущем языке. Пустой перевод — по-русски.
String pickName(String ru, String ky) => _lang == Lang.ky && ky.trim().isNotEmpty ? ky : ru;

/// Только для тестов: сменить язык без сохранения.
@visibleForTesting
void debugSetLang(Lang l) => _lang = l;

class Language extends ChangeNotifier {
  Language._();

  static const _prefKey = 'lang';

  Locale get locale => Locale(_lang.name);

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      _lang = Lang.values.asNameMap()[p.getString(_prefKey)] ?? Lang.ru;
    } catch (_) {
      // Нет доступа к настройкам телефона: по-русски.
    }
  }

  Future<void> set(Lang l) async {
    if (l == _lang) return;
    _lang = l;
    notifyListeners();
    rebuildEverything();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_prefKey, l.name);
    } catch (_) {}
  }
}

final Language language = Language._();

/// Перерисовать всё приложение: многие виджеты неизменяемые (const) и сами не обновятся.
/// Открытые экраны, введённый текст и прокрутка при этом сохраняются.
void rebuildEverything() {
  void mark(Element e) {
    e.markNeedsBuild();
    e.visitChildren(mark);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(mark);
}
