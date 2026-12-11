// Режим оформления: светлая «волна» днём, тёмная ночью. Выбор хранится на телефоне.
//
// Цвета приложения читаются из текущей палитры (lib/theme.dart). При смене режима всё
// приложение перерисовывается: так ни одна карточка не останется в старых цветах.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n.dart';
import 'theme.dart';

enum AppearanceMode { system, light, dark }

Map<AppearanceMode, String> get appearanceLabels => {
      AppearanceMode.system: t('Авто', 'Авто'),
      AppearanceMode.light: t('Светлая', 'Жарык'),
      AppearanceMode.dark: t('Тёмная', 'Караңгы'),
    };

class Appearance extends ChangeNotifier with WidgetsBindingObserver {
  Appearance._();

  static const _prefKey = 'appearance';

  AppearanceMode _mode = AppearanceMode.system;
  AppearanceMode get mode => _mode;

  bool get isDark => palette.dark;

  bool _wantDark() => switch (_mode) {
        AppearanceMode.light => false,
        AppearanceMode.dark => true,
        AppearanceMode.system => WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark,
      };

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      _mode = AppearanceMode.values.asNameMap()[p.getString(_prefKey)] ?? AppearanceMode.system;
    } catch (_) {
      // Нет доступа к настройкам телефона: как в телефоне.
    }
    WidgetsBinding.instance.addObserver(this);
    _apply();
  }

  Future<void> setMode(AppearanceMode m) async {
    _mode = m;
    _apply();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_prefKey, m.name);
    } catch (_) {}
  }

  void _apply() {
    final dark = _wantDark();
    usePalette(dark ? darkPalette : lightPalette);
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: C.white,
        systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      ),
    );
    notifyListeners();
    rebuildEverything();
  }

  /// В телефоне сменили тему (например, вечером включился тёмный режим).
  @override
  void didChangePlatformBrightness() {
    if (_mode == AppearanceMode.system && _wantDark() != palette.dark) _apply();
  }
}

final Appearance appearance = Appearance._();
