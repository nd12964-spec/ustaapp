// Контраст цветов приложения по стандарту APCA (см. test/apca.dart).
//
// Пороги из «APCA in a Nutshell» (уровень Bronze):
//   Lc 90 — основной текст (14 px обычный и крупнее);
//   Lc 75 — минимум для текста, который читают: второстепенные надписи 13–15 px, текст кнопок, цифры в значках;
//   Lc 60 — крупные надписи (24 px обычный, 16 px жирный);
//   Lc 45 — заголовки от 24 px жирным, значки с мелкими деталями;
//   Lc 30 — подсказки в полях, выключенные кнопки, сплошные значки;
//   Lc 15 — линии и рамки: всё, что ниже, считается невидимым.

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:usta/catalog_screen.dart' show tileGradients;
import 'package:usta/theme.dart';
import 'package:usta/wave.dart';

import 'apca.dart';

void main() {
  test('APCA считает как эталон', () {
    // Контрольные значения из библиотеки apca-w3.
    expect(apca(const Color(0xFF888888), const Color(0xFFFFFFFF)), closeTo(63.056, 0.01));
    expect(apca(const Color(0xFFFFFFFF), const Color(0xFF888888)), closeTo(-68.541, 0.01));
    expect(apca(const Color(0xFF000000), const Color(0xFFFFFFFF)), closeTo(106.04, 0.01));
  });

  for (final p in [lightPalette, darkPalette]) {
    final name = p.dark ? 'тёмная тема' : 'светлая тема';

    test('$name: текст, значки и линии читаются', () {
      usePalette(p);
      addTearDown(() => usePalette(lightPalette));
      final bad = <String>[];
      void need(String what, Color fg, Color bg, double min, {Color? under}) {
        final v = lc(fg, bg, under: under);
        if (v < min) bad.add('$what: Lc ${v.toStringAsFixed(1)}, нужно $min');
      }

      final fills = {'фон': p.paper, 'карточка': p.surface, 'плашка': p.inkTint, 'плитка': p.tile};
      for (final e in fills.entries) {
        need('основной текст / ${e.key}', p.ink, e.value, 90);
        need('серый текст / ${e.key}', p.muted, e.value, 75);
      }
      // Красный текст и линии бывают только на фоне экрана и на карточке.
      for (final e in fills.entries.take(2)) {
        need('красный текст / ${e.key}', p.red, e.value, 75);
        need('линия / ${e.key}', p.line, e.value, 15);
      }
      need('белый текст / фирменный синий', C.pure, p.brand, 75);
      need('текст на тёмной заливке', p.onInk, p.ink, 90);
      need('цифра в значке-счётчике', C.pure, C.badge, 75);
      need('текст зелёной кнопки', C.pure, C.green, 75);
      need('зелёный статус', p.greenText, p.greenTint, 75);
      need('янтарный статус', p.amber, p.orangeTint, 75);
      need('красный на красной плашке', p.red, p.redTint, 75);
      need('белый значок на акценте', C.pure, p.accent.first, 45);
      need('белый значок на акценте', C.pure, p.accent.last, 45);
      need('акцентный значок / карточка', C.orange, p.surface, 43);
      need('звезда рейтинга / карточка', C.star, p.surface, 45);
      need('зелёный переключатель / карточка', C.greenMark, p.surface, 30);
      need('подсказка в поле', p.ink50, p.surface, 30);
      need('выключенное', p.ink38, p.surface, 30);
      need('значок на неактивной кнопке', p.muted, p.line, 45);
      expect(bad, isEmpty, reason: bad.join('\n'));
    });

    test('$name: шапка-волна читается на любом кадре', () {
      const size = Size(390, 215);
      // Худший контраст по сетке точек и по всему циклу движения волны.
      double worst(Color fg, Rect zone, {Color? glass}) {
        var m = double.infinity;
        for (var ti = 0; ti < 12; ti++) {
          for (var xi = 0; xi <= 10; xi++) {
            for (var yi = 0; yi <= 5; yi++) {
              final pt = Offset(
                size.width * (zone.left + zone.width * xi / 10),
                size.height * (zone.top + zone.height * yi / 5),
              );
              var bg = waveColorAt(p.wave, pt, ti / 12, size);
              if (glass != null) bg = Color.alphaBlend(glass, bg);
              final v = lc(fg, bg);
              if (v < m) m = v;
            }
          }
        }
        return m;
      }

      // Приветствие (27 px жирным) лежит прямо на волне, слева сверху.
      expect(worst(p.waveInk, const Rect.fromLTRB(0.05, 0.2, 0.7, 0.45)), greaterThanOrEqualTo(45));
      // День и город, строка ИИ, кнопки, колокольчик — на «стекле», где угодно в шапке.
      const all = Rect.fromLTRB(0, 0, 1, 1);
      expect(worst(p.waveInk, all, glass: p.waveGlass), greaterThanOrEqualTo(75));
      expect(worst(p.waveMuted, all, glass: p.waveGlass), greaterThanOrEqualTo(75));
    });
  }

  test('плитки услуг: белый текст читается на обоих концах градиента', () {
    for (final g in tileGradients) {
      for (final c in g) {
        expect(lc(const Color(0xFFFFFFFF), c), greaterThanOrEqualTo(75), reason: '$c');
      }
    }
  });
}
