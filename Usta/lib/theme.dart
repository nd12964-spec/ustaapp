import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Набор цветов одного режима. Светлый — «светлая волна», тёмный — «ночная волна».
class Palette {
  const Palette({
    required this.dark,
    required this.ink,
    required this.onInk,
    required this.brand,
    required this.paper,
    required this.surface,
    required this.line,
    required this.muted,
    required this.orangeTint,
    required this.orangeBorder,
    required this.greenText,
    required this.greenTint,
    required this.hatchBg,
    required this.hatch,
    required this.inkTint,
    required this.tile,
    required this.ink50,
    required this.ink38,
    required this.glass,
    required this.glassEdge,
    required this.shadow,
    required this.wave,
    required this.waveInk,
    required this.waveMuted,
    required this.waveGlass,
    required this.waveGlassEdge,
    required this.accent,
    required this.red,
    required this.redTint,
    required this.amber,
  });

  final bool dark;

  /// Основной текст и тёмная заливка кнопок (в тёмном режиме — светлая).
  final Color ink;

  /// Фирменный синий: главные кнопки, выбранные варианты, свои сообщения. Текст на нём — белый.
  final Color brand;

  /// Текст и значки поверх заливки [ink].
  final Color onInk;
  final Color paper;

  /// Фон карточек, листов, полей ввода.
  final Color surface;
  final Color line;
  final Color muted;
  final Color orangeTint;
  final Color orangeBorder;
  final Color greenText;
  final Color greenTint;
  final Color hatchBg;
  final Color hatch;
  final Color inkTint;
  final Color tile;
  final Color ink50;
  final Color ink38;
  final Color glass;
  final Color glassEdge;
  final Color shadow;

  /// Пятна градиента-«волны» в шапке: [фон, пятно 1, пятно 2, пятно 3, пятно 4].
  final List<Color> wave;

  /// Текст на «волне»: заголовок и подпись.
  final Color waveInk;
  final Color waveMuted;

  /// Полупрозрачные поля и кнопки на «волне».
  final Color waveGlass;
  final Color waveGlassEdge;

  /// Оранжевый градиент главных круглых кнопок: «+» в меню, отправка в строке ИИ.
  final List<Color> accent;

  /// Ошибки и опасные действия («Удалить», «Отменить заказ»).
  final Color red;
  final Color redTint;

  /// Тёмно-янтарный текст: «Срочно», «Мастер выбран», предупреждения.
  final Color amber;
}

// Основа фирменных цветов (08.12.2026): #F9F9F9 светлый, #004E72 синий, #092634 тёмный, #FF6E42 акцент.

const lightPalette = Palette(
  dark: false,
  ink: Color(0xFF092634),
  onInk: Color(0xFFF9F9F9),
  brand: Color(0xFF004E72),
  paper: Color(0xFFF9F9F9),
  surface: Color(0xFFFFFFFF),
  line: Color(0xFFD4DBDF),
  muted: Color(0xFF495E68),
  orangeTint: Color(0xFFFFF0EA),
  orangeBorder: Color(0xFFFFC8B6),
  greenText: Color(0xFF12663A),
  greenTint: Color(0xFFE6F4EC),
  hatchBg: Color(0xFFEDF2F4),
  hatch: Color(0x1A092634),
  inkTint: Color(0xFFEDF3F6),
  tile: Color(0xFFFCFDFD),
  ink50: Color(0x80092634),
  ink38: Color(0x61092634),
  glass: Color(0xF5FFFFFF),
  glassEdge: Color(0xFFE6ECEF),
  shadow: Color(0xFF092634),
  // Фон, затем пятна: светлый персик слева сверху (под приветствием), персик справа сверху,
  // акцент справа снизу, синий слева снизу. Подобрано по APCA, см. test/contrast_test.dart.
  wave: [Color(0xFFF9F9F9), Color(0xFFFFE6DC), Color(0xD9FFC4AD), Color(0xD9FF6E42), Color(0x80004E72)],
  waveInk: Color(0xFF092634),
  waveMuted: Color(0xFF0A2E42),
  waveGlass: Color(0xD9FFFFFF),
  waveGlassEdge: Color(0xE6FFFFFF),
  accent: [Color(0xFFFF8A63), Color(0xFFFF6E42)],
  red: Color(0xFF8A2A2A),
  redTint: Color(0xFFFBE4E4),
  amber: Color(0xFF9A3C07),
);

const darkPalette = Palette(
  dark: true,
  ink: Color(0xFFF9F9F9),
  onInk: Color(0xFF092634),
  brand: Color(0xFF0A6A96),
  paper: Color(0xFF092634),
  surface: Color(0xFF0F3344),
  line: Color(0xFF406778),
  muted: Color(0xFFD1DCE1),
  orangeTint: Color(0xFF3A2A26),
  orangeBorder: Color(0xFF7D4430),
  greenText: Color(0xFF9EE7CE),
  greenTint: Color(0xFF123F3A),
  hatchBg: Color(0xFF113A4C),
  hatch: Color(0x1AF9F9F9),
  inkTint: Color(0xFF154053),
  tile: Color(0xFF0D2F3F),
  ink50: Color(0x80F9F9F9),
  ink38: Color(0x70F9F9F9),
  glass: Color(0xFF0F3344),
  glassEdge: Color(0xFF194457),
  shadow: Color(0xFF000000),
  wave: [Color(0xFF092634), Color(0xCC0A6A96), Color(0xB3FF6E42), Color(0x99FF8A5C), Color(0xFF004E72)],
  waveInk: Color(0xFFF9F9F9),
  waveMuted: Color(0xFFF0F4F6),
  waveGlass: Color(0xBF092634),
  waveGlassEdge: Color(0x33FFFFFF),
  accent: [Color(0xFFFF8A63), Color(0xFFFF6E42)],
  red: Color(0xFFFFC7C2),
  redTint: Color(0xFF45233A),
  amber: Color(0xFFFFCA8B),
);

Palette _palette = lightPalette;

/// Текущие цвета. Меняются при переключении режима (см. lib/appearance.dart).
Palette get palette => _palette;

void usePalette(Palette p) => _palette = p;

/// Цвета приложения. Смысловые: «текст», «фон карточки» и т. д. — значение зависит от режима.
class C {
  C._();
  static Color get ink => _palette.ink;
  static Color get onInk => _palette.onInk;
  static Color get brand => _palette.brand;
  static Color get paper => _palette.paper;
  static Color get line => _palette.line;
  static Color get muted => _palette.muted;
  static const orange = Color(0xFFFF6E42);
  static Color get orangeTint => _palette.orangeTint;
  static Color get orangeBorder => _palette.orangeBorder;

  /// Зелёная заливка под белый текст (кнопка «Позвонить»).
  static const green = Color(0xFF1B894A);

  /// Зелёная отметка без текста: переключатель, точка «в сети». Ночью светлее, чтобы была видна.
  static Color get greenMark => _palette.dark ? const Color(0xFF2EB36B) : green;

  /// Значок-счётчик с белой цифрой: акцент потемнее, чтобы цифра читалась.
  static const badge = Color(0xFFC94A22);

  /// Звёзды рейтинга.
  static Color get star => _palette.dark ? const Color(0xFFF5A623) : const Color(0xFFE0961A);
  static Color get greenText => _palette.greenText;
  static Color get greenTint => _palette.greenTint;
  static Color get hatchBg => _palette.hatchBg;
  static Color get inkTint => _palette.inkTint;
  static Color get tile => _palette.tile;
  static Color get red => _palette.red;
  static Color get redTint => _palette.redTint;
  static Color get amber => _palette.amber;

  /// Фон карточек, листов и полей ввода (белый днём, тёмно-синий ночью).
  static Color get white => _palette.surface;

  /// Всегда белый: значки на цветных заливках, ползунок переключателя.
  static const pure = Color(0xFFFFFFFF);
  static Color get ink50 => _palette.ink50;
  static Color get ink38 => _palette.ink38;

  /// Сетка-«чертёж» на фоне. В новом стиле не рисуется.
  static const grid = Color(0x00000000);

  /// Карточки: почти непрозрачная заливка и тонкая тёплая рамка.
  static Color get glass => _palette.glass;
  static Color get glassEdge => _palette.glassEdge;
}

/// Текстовый стиль. Шрифт Inter переменный: толщина — ось wght, оптический размер — ось opsz
/// (крупный текст рисуется плотнее, мелкий — свободнее). [display] — заголовок: чуть плотнее и жирнее.
TextStyle ts(
  double size, {
  double w = 400,
  Color? color,
  double? h,
  double ls = 0,
  bool display = false,
}) {
  return TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    color: color ?? C.ink,
    height: h,
    letterSpacing: display ? ls - 0.3 : ls,
    fontVariations: <ui.FontVariation>[
      ui.FontVariation('wght', display ? math.min(w + 100, 900) : w),
      ui.FontVariation('opsz', size.clamp(14, 32).toDouble()),
    ],
  );
}

List<BoxShadow> get softShadow => [
      BoxShadow(
          color: _palette.shadow.withValues(alpha: _palette.dark ? 0.25 : 0.05),
          blurRadius: 2,
          offset: const Offset(0, 1)),
      BoxShadow(
          color: _palette.shadow.withValues(alpha: _palette.dark ? 0.35 : 0.09),
          blurRadius: 30,
          offset: const Offset(0, 10)),
    ];

/// Тень приподнятой карточки, пока её держат пальцем.
List<BoxShadow> get liftShadow => [
      BoxShadow(
          color: _palette.shadow.withValues(alpha: _palette.dark ? 0.3 : 0.08),
          blurRadius: 4,
          offset: const Offset(0, 2)),
      BoxShadow(
          color: _palette.shadow.withValues(alpha: _palette.dark ? 0.45 : 0.14),
          blurRadius: 36,
          offset: const Offset(0, 14)),
    ];

/// Тонкая светлая рамка стеклянной карточки.
Border get glassBorder => Border.fromBorderSide(BorderSide(color: C.glassEdge));

/// Скругление карточек мастеров, материалов, техники и заказов.
const double cardRadius = 22;

/// Скругление карточки проекта.
const double projectCardRadius = 24;

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF004E72),
    brightness: _palette.dark ? Brightness.dark : Brightness.light,
    primary: C.brand,
    onPrimary: C.pure,
    secondary: C.orange,
    surface: C.white,
    onSurface: C.ink,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: _palette.dark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: C.paper,
    fontFamily: 'Inter',
    // Листы снизу и окна — тоже с плавными углами.
    bottomSheetTheme: const BottomSheetThemeData(
      shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(shape: smoothShape(24)),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: C.ink,
      contentTextStyle: ts(14, color: C.onInk),
      behavior: SnackBarBehavior.floating,
      shape: smoothShape(14),
    ),
  );
}

/// Тонкая чертёжная сетка.
class GridPainter extends CustomPainter {
  const GridPainter({required this.color, this.step = 24});
  final Color color;
  final double step;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x + 0.5, 0), Offset(x + 0.5, size.height), p);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y + 0.5), Offset(size.width, y + 0.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant GridPainter oldDelegate) => oldDelegate.color != color || oldDelegate.step != step;
}

/// Штриховка, как на разрезах в чертежах. Место под фото.
class HatchPainter extends CustomPainter {
  const HatchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = C.hatchBg);
    final p = Paint()
      ..color = _palette.hatch
      ..strokeWidth = 1;
    const gap = 9.0;
    for (double d = -size.height; d < size.width; d += gap) {
      canvas.drawLine(Offset(d, size.height), Offset(d + size.height, 0), p);
    }
  }

  @override
  // Цвета берутся из палитры, а она меняется со светлой темой на тёмную.
  bool shouldRepaint(covariant HatchPainter oldDelegate) => true;
}

/// Горизонтальная пунктирная линия.
class HDashPainter extends CustomPainter {
  const HDashPainter({this.color});
  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color ?? C.line
      ..strokeWidth = 1;
    final y = size.height / 2;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, size.width), y), p);
    }
  }

  @override
  bool shouldRepaint(covariant HDashPainter oldDelegate) => true;
}

/// Пунктирная рамка с плавными углами (суперэллипс).
class DashedRRectPainter extends CustomPainter {
  const DashedRRectPainter({required this.radius, required this.color});
  final double radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(0.75);
    final path = RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(radius)).getOuterPath(rect);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, math.min(d + 6, metric.length)), p);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedRRectPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.color != color;
}

/// Плавные углы, как у иконок Apple: суперэллипс («squircle», у Apple — continuous corners).
/// Изгиб начинается раньше и нарастает постепенно, без резкого перехода от прямой к дуге.
/// Радиус 999 и больше — капсула (кнопки-таблетки).
ShapeBorder smoothShape(double radius, {BorderSide side = BorderSide.none}) => radius >= 999
    ? StadiumBorder(side: side)
    : RoundedSuperellipseBorder(side: side, borderRadius: BorderRadius.circular(radius));

/// Заливка, рамка и тень с плавными углами. Рамка берётся с верхней стороны [border] (у нас все рамки одинаковые).
ShapeDecoration smoothDecoration({
  Color? color,
  required double radius,
  BoxBorder? border,
  List<BoxShadow>? shadows,
  Gradient? gradient,
}) {
  final side = border is Border ? border.top : BorderSide.none;
  return ShapeDecoration(color: color, gradient: gradient, shadows: shadows, shape: smoothShape(radius, side: side));
}

/// Рамка поля ввода с плавными углами. Как [OutlineInputBorder], но суперэллипс.
/// Для подписи над полем (label) в рамке вырезается разрыв, как у обычной рамки.
class SmoothInputBorder extends InputBorder {
  const SmoothInputBorder({super.borderSide = const BorderSide(), this.radius = 14});

  final double radius;

  static const _gapPadding = 4.0;

  RoundedSuperellipseBorder get _shape =>
      RoundedSuperellipseBorder(side: borderSide, borderRadius: BorderRadius.circular(radius));

  @override
  bool get isOutline => true;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(borderSide.width);

  @override
  SmoothInputBorder copyWith({BorderSide? borderSide, double? radius}) =>
      SmoothInputBorder(borderSide: borderSide ?? this.borderSide, radius: radius ?? this.radius);

  @override
  ShapeBorder scale(double t) => SmoothInputBorder(borderSide: borderSide.scale(t), radius: radius * t);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _shape.getInnerPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      _shape.getOuterPath(rect, textDirection: textDirection);

  @override
  void paintInterior(Canvas canvas, Rect rect, Paint paint, {TextDirection? textDirection}) {
    canvas.drawPath(getOuterPath(rect, textDirection: textDirection), paint);
  }

  @override
  bool get preferPaintInterior => true;

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    if (borderSide.style == BorderStyle.none || borderSide.width == 0) return;
    final hasGap = gapStart != null && gapExtent > 0 && gapPercentage > 0;
    if (!hasGap) {
      _shape.paint(canvas, rect, textDirection: textDirection);
      return;
    }
    // Разрыв под подписью: рисуем рамку на отдельном слое и стираем полосу над текстом подписи.
    final extent = (gapExtent + _gapPadding * 2) * gapPercentage;
    final start = textDirection == TextDirection.rtl ? gapStart + _gapPadding - extent : gapStart - _gapPadding;
    final w = borderSide.width;
    final gap = Rect.fromLTWH(rect.left + math.max(0, start), rect.top - w * 2, extent, w * 4);
    canvas.saveLayer(rect.inflate(w * 2), Paint());
    _shape.paint(canvas, rect, textDirection: textDirection);
    canvas.drawRect(gap, Paint()..blendMode = BlendMode.clear);
    canvas.restore();
  }

  @override
  bool operator ==(Object other) =>
      other is SmoothInputBorder && other.borderSide == borderSide && other.radius == radius;

  @override
  int get hashCode => Object.hash(borderSide, radius);
}
