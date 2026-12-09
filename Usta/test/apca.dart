// APCA — Accessible Perceptual Contrast Algorithm, версия 0.0.98G-4g (константы «W3», библиотека apca-w3 0.1.9).
// Источник: https://github.com/Myndex/apca-w3. Контраст Lc: 0 — не видно, около 106 — чёрное на белом.
// Знак: плюс — тёмный текст на светлом, минус — светлый на тёмном. Сравнивают модуль.

import 'dart:math' as math;
import 'dart:ui';

double _y(Color c) {
  final y = 0.2126729 * math.pow(c.r, 2.4) + 0.7151522 * math.pow(c.g, 2.4) + 0.0721750 * math.pow(c.b, 2.4);
  return y < 0.022 ? y + math.pow(0.022 - y, 1.414) : y.toDouble();
}

/// Контраст текста [text] на непрозрачном фоне [bg].
double apca(Color text, Color bg) {
  final t = _y(text), b = _y(bg);
  if ((b - t).abs() < 0.0005) return 0;
  if (b > t) {
    final s = (math.pow(b, 0.56) - math.pow(t, 0.57)) * 1.14;
    return s < 0.1 ? 0 : (s - 0.027) * 100;
  }
  final s = (math.pow(b, 0.65) - math.pow(t, 0.62)) * 1.14;
  return s > -0.1 ? 0 : (s + 0.027) * 100;
}

/// Модуль контраста; полупрозрачные цвета сначала накладываются на [under] (по умолчанию — на сам фон).
double lc(Color text, Color bg, {Color? under}) {
  final solidBg = under == null ? bg : Color.alphaBlend(bg, under);
  return apca(Color.alphaBlend(text, solidBg), solidBg).abs();
}
