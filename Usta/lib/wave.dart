// «Волна»: тёплый живой градиент в шапке главной. Днём светлая (песок, солнце, оранжевый),
// ночью тёмно-синяя с жёлтыми, оранжевыми и синими пятнами. Пятна медленно плывут;
// при «уменьшить движение» в телефоне волна стоит на месте.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'icons.dart';
import 'l10n.dart';
import 'my_place.dart';
import 'notice_screen.dart';
import 'place_picker.dart';
import 'theme.dart';
import 'widgets.dart';

/// Где лежат пятна волны: доля ширины, доля высоты, радиус в долях большей стороны.
const _blobs = [
  (0.12, 0.18, 0.62),
  (0.88, 0.12, 0.60),
  (0.70, 0.95, 0.72),
  (0.10, 1.00, 0.62),
];

/// Центр и радиус пятна [i] в момент [t] для шапки размера [size].
(Offset, double) _blobAt(int i, double t, Size size) {
  final (x, y, r) = _blobs[i];
  final a = 2 * math.pi * (t + i / _blobs.length);
  final c = Offset(size.width * (x + 0.06 * math.sin(a)), size.height * (y + 0.08 * math.cos(a * 1.3)));
  return (c, math.max(size.width, size.height) * r * (1 + 0.05 * math.sin(a * 0.7)));
}

/// Цвет волны в точке: то же, что рисует [WavePainter]. Нужен тесту контраста
/// (test/contrast_test.dart), чтобы проверить, что текст в шапке читается на любом кадре.
Color waveColorAt(List<Color> colors, Offset point, double t, Size size) {
  var c = colors.first;
  for (var i = 0; i < _blobs.length && i + 1 < colors.length; i++) {
    final (center, radius) = _blobAt(i, t, size);
    final k = (1 - (point - center).distance / radius).clamp(0.0, 1.0);
    c = Color.alphaBlend(colors[i + 1].withValues(alpha: colors[i + 1].a * k), c);
  }
  return c;
}

class WavePainter extends CustomPainter {
  WavePainter({required this.colors, this.t = 0}) : super();

  /// Фон, затем по цвету на каждое пятно.
  final List<Color> colors;

  /// Фаза движения, 0…1.
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.first);
    for (var i = 0; i < _blobs.length && i + 1 < colors.length; i++) {
      final (c, radius) = _blobAt(i, t, size);
      final color = colors[i + 1];
      canvas.drawRect(
        Offset.zero & size,
        Paint()..shader = ui.Gradient.radial(c, radius, [color, color.withValues(alpha: 0)]),
      );
    }
  }

  @override
  bool shouldRepaint(covariant WavePainter old) => old.t != t || old.colors != colors;
}

/// Фон-волна, которая медленно плывёт.
class WaveBackground extends StatefulWidget {
  const WaveBackground({super.key, required this.child});

  final Widget child;

  @override
  State<WaveBackground> createState() => _WaveBackgroundState();
}

class _WaveBackgroundState extends State<WaveBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 18));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => CustomPaint(
          painter: WavePainter(colors: palette.wave, t: _c.value),
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

/// Шапка главной на волне: день и город, приветствие, колокольчик, строка ИИ и быстрые действия.
class HomeHero extends StatelessWidget {
  const HomeHero({super.key, required this.onFindMaster});

  final VoidCallback onFindMaster;

  static List<String> get _days => [
        t('Понедельник', 'Дүйшөмбү'),
        t('Вторник', 'Шейшемби'),
        t('Среда', 'Шаршемби'),
        t('Четверг', 'Бейшемби'),
        t('Пятница', 'Жума'),
        t('Суббота', 'Ишемби'),
        t('Воскресенье', 'Жекшемби')
      ];

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final p = palette;
    return ClipRSuperellipse(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(34)),
      child: WaveBackground(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, top + 14, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Мелкая надпись лежит на «стекле»: на ярких пятнах волны она бы не читалась.
                        Tap(
                          minHeight: 30,
                          radius: 999,
                          color: p.waveGlass,
                          padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
                          semanticLabel: t('Мой город: ${myPlace.place.name}. Изменить',
                              'Менин шаарым: ${myPlace.place.name}. Өзгөртүү'),
                          onTap: () async {
                            final picked = await pickPlace(context, current: myPlace.place.id);
                            if (picked != null) myPlace.set(picked);
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Ic('pin', size: 14, color: p.waveMuted),
                              const SizedBox(width: 4),
                              ListenableBuilder(
                                listenable: myPlace,
                                builder: (context, _) => Text(
                                  '${_days[DateTime.now().weekday - 1]} · ${myPlace.place.name}',
                                  style: ts(13.5, w: 500, color: p.waveMuted),
                                ),
                              ),
                              const SizedBox(width: 2),
                              Ic('chevDown', size: 14, color: p.waveMuted),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        ListenableBuilder(
                          listenable: auth,
                          builder: (context, _) {
                            final name = auth.account?.firstName.trim() ?? '';
                            return Semantics(
                              header: true,
                              child: Text(
                                name.isEmpty ? t('Салам!', 'Салам!') : t('Салам, $name', 'Салам, $name'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: ts(27, w: 700, h: 1.15, ls: -0.5, color: p.waveInk),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const NoticeBell(onWave: true),
                ],
              ),
              const SizedBox(height: 16),
              const WaveAiField(),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  children: [
                    _WavePill(label: t('Найти мастера', 'Уста табуу'), icon: 'search', onTap: onFindMaster),
                    _WavePill(
                      label: t('По фото', 'Сүрөт боюнча'),
                      icon: 'camera',
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        showAiSheet(context, mode: 'photo');
                      },
                    ),
                    _WavePill(
                      label: t('Голосом', 'Үн менен'),
                      icon: 'mic',
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        showAiSheet(context, mode: 'voice');
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Строка ИИ на волне: «Опишите задачу…» и круглая оранжевая кнопка.
class WaveAiField extends StatefulWidget {
  const WaveAiField({super.key});

  @override
  State<WaveAiField> createState() => _WaveAiFieldState();
}

class _WaveAiFieldState extends State<WaveAiField> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _ask(String mode) {
    HapticFeedback.mediumImpact();
    FocusScope.of(context).unfocus();
    showAiSheet(context, query: _ctrl.text.trim(), mode: mode);
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 5, 5, 5),
      decoration: smoothDecoration(radius: 999, color: p.waveGlass, border: Border.all(color: p.waveGlassEdge)),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _ctrl,
              style: ts(15.5, color: p.waveInk),
              cursorColor: p.waveInk,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _ask('text'),
              decoration: InputDecoration(
                hintText: t('Опишите задачу: течёт кран…', 'Маселени жазыңыз: кран агып жатат…'),
                hintStyle: ts(15.5, color: p.waveMuted),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tap(
            radius: 999,
            semanticLabel: t('Спросить ИИ-помощника', 'ЖИ-жардамчыдан суроо'),
            onTap: () => _ask('text'),
            child: const AccentCircle(size: 46, icon: 'spark'),
          ),
        ],
      ),
    );
  }
}

class _WavePill extends StatelessWidget {
  const _WavePill({required this.label, required this.icon, required this.onTap});

  final String label;
  final String icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fg = p.waveInk;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Tap(
        radius: 999,
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: smoothDecoration(radius: 999, color: p.waveGlass),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Ic(icon, size: 17, color: fg, stroke: 2),
              const SizedBox(width: 6),
              Text(label, style: ts(14, w: 600, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Круг с оранжевым градиентом и белым значком.
class AccentCircle extends StatelessWidget {
  const AccentCircle({super.key, required this.size, required this.icon, this.iconSize, this.shadow = false});

  final double size;
  final String icon;
  final double? iconSize;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette.accent,
        ),
        boxShadow: shadow
            ? [
                BoxShadow(
                    color: palette.accent.last.withValues(alpha: 0.55), blurRadius: 20, offset: const Offset(0, 8))
              ]
            : null,
      ),
      child: Center(child: Ic(icon, size: iconSize ?? size * 0.46, color: C.pure, stroke: 2.2)),
    );
  }
}
