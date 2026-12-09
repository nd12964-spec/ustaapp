import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'appearance.dart';
import 'backend.dart';
import 'catalog_screen.dart';
import 'chat_logic.dart';
import 'chat_screens.dart';
import 'icons.dart';
import 'l10n.dart';
import 'mascot.dart';
import 'my_place.dart';
import 'order_form.dart';
import 'profile_screen.dart';
import 'push.dart';
import 'screens.dart';
import 'theme.dart';
import 'wave.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initBackend();
  await language.load();
  await myPlace.load();
  await appearance.load();
  await mascot.load();
  runApp(const UstaApp());
  initPush();
}

class UstaApp extends StatelessWidget {
  const UstaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appearance, language]),
      builder: (context, _) => MaterialApp(
        title: 'Usta',
        navigatorKey: appNavigator,
        builder: (context, child) => MascotLayer(child: child ?? const SizedBox.shrink()),
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        themeAnimationDuration: Duration.zero,
        locale: language.locale,
        supportedLocales: const [Locale('ru'), Locale('ky')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const Shell(),
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  /// Вернулись в приложение: пока оно было свёрнуто, могли прийти отклики и уведомления.
  late final AppLifecycleListener _life = AppLifecycleListener(
    onResume: () {
      refreshNotices();
      responsesRevision.value++;
    },
  );

  /// Самое новое уведомление, которое уже видели: чтобы маскот реагировал только на новые.
  int? _lastNotice;

  /// Пришло новое уведомление, пока человек на вкладках: маскот выглядывает над нижним меню.
  void _onNotices() {
    final list = myNotices.value;
    if (list == null) return;
    final top = list.isEmpty ? 0 : list.first.id;
    final before = _lastNotice;
    _lastNotice = top;
    if (before == null || top <= before || list.first.isRead) return;
    // Открыт другой экран поверх вкладок — нижнего меню не видно, не выглядываем.
    if (appNavigator.currentState?.canPop() ?? false) return;
    mascot.peekFromBottom(key: 'notice-$top');
  }

  @override
  void initState() {
    super.initState();
    _life;
    _onNotices();
    myNotices.addListener(_onNotices);
    // Первое открытие за запуск: маскот здоровается. Если заказов нет — показывает, где их создать.
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      // Только на главной и если поверх неё ничего не открыто (вход, заказ и т. п.).
      if (!mounted || _tab != 0 || (appNavigator.currentState?.canPop() ?? false)) return;
      final none = myOrders.value?.isEmpty ?? true;
      mascot.react(none ? MascotClip.point : MascotClip.wave, key: 'hello');
    });
  }

  @override
  void dispose() {
    myNotices.removeListener(_onNotices);
    _life.dispose();
    super.dispose();
  }

  void _go(int index) {
    if (index == _tab) return;
    HapticFeedback.selectionClick();
    setState(() => _tab = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.paper,
      // Шапка главной заходит под строку состояния, остальные вкладки — ниже неё.
      body: IndexedStack(
        index: _tab,
        children: [
          HomeScreen(onOpenCatalog: () => _go(1)),
          const SafeArea(bottom: false, child: CatalogScreen()),
          const SizedBox.shrink(),
          SafeArea(bottom: false, child: ChatsTab(onFindMaster: () => _go(1))),
          const SafeArea(bottom: false, child: ProfileScreen()),
        ],
      ),
      bottomNavigationBar: BottomNav(
        index: _tab,
        onSelect: _go,
        onCreate: () {
          HapticFeedback.mediumImpact();
          openOrderForm(context);
        },
      ),
    );
  }
}

/// Плавающее меню вкладок с оранжевой «+» посередине: создать заказ.
class BottomNav extends StatelessWidget {
  const BottomNav({super.key, required this.index, required this.onSelect, required this.onCreate});

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onCreate;

  /// Высота самого меню и отступ под ним.
  static const double barHeight = 68;
  static const double gap = 12;

  Widget _item(int i, String icon, String label, {int badge = 0}) {
    final active = i == index;
    final color = active ? C.ink : C.muted;
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        label: badge > 0 ? t('$label, непрочитанных: $badge', '$label, окулбаган: $badge') : label,
        excludeSemantics: true,
        child: InkResponse(
          onTap: () => onSelect(i),
          radius: 36,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Ic(icon, size: 24, color: color, stroke: active ? 2.1 : 1.75),
                  if (badge > 0)
                    Positioned(
                      right: -8,
                      top: -4,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 16),
                        height: 16,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: smoothDecoration(
                            radius: 999, color: C.badge, border: Border.all(color: C.white, width: 1.5)),
                        child: Center(child: Text('$badge', style: ts(9.5, w: 700, color: C.pure))),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(label, style: ts(11.5, w: active ? 700 : 500, color: color)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: gap),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: SizedBox(
          height: barHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: smoothDecoration(
                      radius: 26,
                      color: C.white,
                      border: Border.all(color: palette.dark ? C.line : palette.glassEdge),
                      shadows: softShadow),
                  child: ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(26),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Row(
                        children: [
                          _item(0, 'home', t('Главная', 'Башкы бет')),
                          _item(1, 'search', t('Мастера', 'Усталар')),
                          const Expanded(child: SizedBox.shrink()),
                          // Значок: сколько чатов с непрочитанными сообщениями.
                          ValueListenableBuilder(
                            valueListenable: myChats,
                            builder: (context, chats, _) =>
                                _item(3, 'chat', t('Чаты', 'Чаттар'), badge: unreadChats(chats ?? const [])),
                          ),
                          _item(4, 'user', t('Профиль', 'Профиль')),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: -20,
                left: 0,
                right: 0,
                child: Center(
                  child: Semantics(
                    button: true,
                    label: t('Создать заказ', 'Буйрутма түзүү'),
                    excludeSemantics: true,
                    child: Tap(
                      radius: 999,
                      onTap: onCreate,
                      child: const AccentCircle(size: 60, icon: 'plus', iconSize: 28, shadow: true),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
