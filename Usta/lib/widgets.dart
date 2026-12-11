import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data.dart';
import 'icons.dart';
import 'l10n.dart';
import 'order_form.dart';
import 'theme.dart';

String fmtRating(double r) => r.toStringAsFixed(1).replaceAll('.', ',');

String plural(int n, String one, String few, String many) {
  final n10 = n % 10;
  final n100 = n % 100;
  if (n10 == 1 && n100 != 11) return one;
  if (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14)) return few;
  return many;
}

void showSoon(BuildContext context, String text) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(text, style: ts(14, color: C.onInk, h: 1.35)),
      duration: const Duration(seconds: 3),
    ),
  );
}

/// Нажимаемый блок со скруглением и эффектом нажатия.
/// С `lift` блок слегка приподнимается, пока его держат (если анимации не отключены).
class Tap extends StatefulWidget {
  const Tap({
    super.key,
    required this.child,
    this.onTap,
    this.color = Colors.transparent,
    this.radius = 14,
    this.border,
    this.shadow,
    this.padding = EdgeInsets.zero,
    this.minHeight = 0,
    this.semanticLabel,
    this.lift = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final double radius;
  final BoxBorder? border;
  final List<BoxShadow>? shadow;
  final EdgeInsetsGeometry padding;
  final double minHeight;
  final String? semanticLabel;
  final bool lift;

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  static const _liftDuration = Duration(milliseconds: 160);

  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final lifted = widget.lift && _pressed && !MediaQuery.of(context).disableAnimations;
    final decoration = smoothDecoration(
      color: widget.color,
      radius: widget.radius,
      border: widget.border,
      shadows: lifted ? liftShadow : widget.shadow,
    );
    final content = Material(
      type: MaterialType.transparency,
      child: InkWell(
        customBorder: smoothShape(widget.radius),
        onTap: widget.onTap,
        onHighlightChanged: widget.lift ? (v) => setState(() => _pressed = v) : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.minHeight),
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );
    Widget result = widget.lift
        ? AnimatedScale(
            scale: lifted ? 1.02 : 1,
            duration: _liftDuration,
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: _liftDuration,
              curve: Curves.easeOut,
              decoration: decoration,
              child: content,
            ),
          )
        : Container(decoration: decoration, child: content);
    if (widget.semanticLabel != null) {
      result = Semantics(button: true, label: widget.semanticLabel, excludeSemantics: true, child: result);
    }
    return result;
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.subtitle,
    this.action,
    this.onAction,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });

  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(title, style: ts(20, w: 600, ls: -0.2))),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(subtitle!, style: ts(13, color: C.muted)),
                  ),
              ],
            ),
          ),
          if (action != null)
            Tap(
              onTap: onAction,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(
                height: 44,
                child: Center(widthFactor: 1, child: Text(action!, style: ts(15, w: 600))),
              ),
            ),
        ],
      ),
    );
  }
}

/// Место под фото: штриховка и линейная иконка.
class PhotoBox extends StatelessWidget {
  const PhotoBox({
    super.key,
    required this.height,
    required this.icon,
    this.iconSize = 42,
    this.stroke = 1.3,
  });

  final double height;
  final String icon;
  final double iconSize;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: const HatchPainter(),
        child: Center(child: Ic(icon, size: iconSize, color: C.ink50, stroke: stroke)),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 9, 4),
      decoration: smoothDecoration(radius: 999, color: C.white),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: online
            ? [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: C.greenMark, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(t('в сети', 'тармакта'), style: ts(12, w: 600, color: C.greenText)),
              ]
            : [Text(t('был сегодня', 'бүгүн кирген'), style: ts(12, w: 500, color: C.muted))],
      ),
    );
  }
}

class RatingLine extends StatelessWidget {
  const RatingLine({super.key, required this.rating, this.reviews, this.place, this.size = 13});

  final double rating;
  final int? reviews;
  final String? place;
  final double size;

  @override
  Widget build(BuildContext context) {
    final r = reviews;
    final p = place;
    return Row(
      children: [
        Ic('star', size: size + 1, color: C.orange, filled: true),
        const SizedBox(width: 4),
        Text(fmtRating(rating), style: ts(size, w: 600)),
        if (r != null)
          Flexible(
            child: Text(
              ' ($r ${plural(r, t('отзыв', 'пикир'), t('отзыва', 'пикир'), t('отзывов', 'пикир'))})',
              style: ts(size, color: C.muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (p != null) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(p, style: ts(size, color: C.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ],
    );
  }
}

class PlaceLine extends StatelessWidget {
  const PlaceLine(this.place, {super.key, this.icon = 'pin', this.size = 13});

  final String place;
  final String icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Ic(icon, size: size + 1, color: C.muted),
        const SizedBox(width: 4),
        Flexible(
          child: Text(place, style: ts(size, color: C.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}

class MasterCard extends StatelessWidget {
  const MasterCard({super.key, required this.m});

  final Master m;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 172,
      child: Tap(
        color: C.glass,
        radius: cardRadius,
        border: glassBorder,
        shadow: softShadow,
        lift: true,
        onTap: () => showMasterSheet(context, m),
        child: ClipRSuperellipse(
          borderRadius: BorderRadius.circular(cardRadius - 1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  PhotoBox(height: 116, icon: m.icon),
                  Positioned(top: 10, left: 10, child: StatusPill(online: m.online)),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.name, style: ts(15, w: 600), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(m.trade, style: ts(13, color: C.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    RatingLine(rating: m.rating, reviews: m.reviews),
                    const SizedBox(height: 6),
                    PlaceLine(m.district),
                    const SizedBox(height: 8),
                    Text(m.price, style: ts(15, w: 700), maxLines: 1, overflow: TextOverflow.ellipsis),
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

class MatCard extends StatelessWidget {
  const MatCard({super.key, required this.it});

  final MatItem it;

  @override
  Widget build(BuildContext context) {
    return Tap(
      color: C.glass,
      radius: cardRadius,
      border: glassBorder,
      shadow: softShadow,
      lift: true,
      onTap: () => showSoon(
          context, t('Карточка товара появится в следующей версии', 'Товардын карточкасы кийинки версияда чыгат')),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(cardRadius - 1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                PhotoBox(height: 118, icon: it.icon, iconSize: 46, stroke: 1.2),
                if (it.belowAvg)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: smoothDecoration(radius: 999, color: C.greenTint),
                      child: Text(t('ниже средней цены', 'орточо баадан арзан'),
                          style: ts(11.5, w: 600, color: C.greenText)),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 36),
                    child: Text(
                      it.name,
                      style: ts(14, w: 500, h: 1.3),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: it.price, style: ts(18, w: 700)),
                        TextSpan(text: ' / ${it.unit}', style: ts(13, color: C.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(it.seller, style: ts(12.5, color: C.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  RatingLine(rating: it.rating, place: it.district, size: 12.5),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class EquipCard extends StatelessWidget {
  const EquipCard({super.key, required this.e});

  final Equip e;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 204,
      child: Tap(
        color: C.glass,
        radius: cardRadius,
        border: glassBorder,
        shadow: softShadow,
        lift: true,
        onTap: () => showSoon(
            context, t('Бронирование техники появится в следующей версии', 'Техниканы брондоо кийинки версияда чыгат')),
        child: ClipRSuperellipse(
          borderRadius: BorderRadius.circular(cardRadius - 1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PhotoBox(height: 120, icon: e.icon, iconSize: 52, stroke: 1.15),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.name, style: ts(15, w: 600), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    RatingLine(rating: e.rating, place: e.district),
                    const SizedBox(height: 8),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: e.price, style: ts(16, w: 700)),
                          TextSpan(text: ' / ${e.unit}', style: ts(13, color: C.muted)),
                        ],
                      ),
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

/// Горизонтальная лента карточек одинаковой высоты.
class Carousel extends StatelessWidget {
  const Carousel({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      clipBehavior: Clip.none,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Сетка материалов в 2 колонки.
class MatGrid extends StatelessWidget {
  const MatGrid({super.key, required this.items});

  final List<MatItem> items;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: MatCard(it: items[i])),
                  const SizedBox(width: 12),
                  Expanded(child: i + 1 < items.length ? MatCard(it: items[i + 1]) : const SizedBox()),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _IconText extends StatelessWidget {
  const _IconText({required this.icon, required this.text});

  final String icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Ic(icon, size: 14, color: C.muted),
        const SizedBox(width: 4),
        Text(text, style: ts(13, color: C.muted)),
      ],
    );
  }
}

class OrderTile extends StatefulWidget {
  const OrderTile({super.key, required this.o});

  final JobOrder o;

  @override
  State<OrderTile> createState() => _OrderTileState();
}

class _OrderTileState extends State<OrderTile> {
  bool _sent = false;

  @override
  Widget build(BuildContext context) {
    final o = widget.o;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: smoothDecoration(radius: cardRadius, color: C.glass, border: glassBorder, shadows: softShadow),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(o.title, style: ts(15, w: 600, h: 1.35)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _IconText(icon: 'pin', text: o.place),
              _IconText(icon: 'clock', text: o.ago),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Text(o.budget, style: ts(15, w: 700))),
              if (_sent)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Ic('check', size: 18, color: C.greenText, stroke: 2.4),
                    const SizedBox(width: 6),
                    Text(t('Отклик отправлен', 'Сунуш жөнөтүлдү'), style: ts(14, w: 600, color: C.greenText)),
                  ],
                )
              else
                Tap(
                  color: C.ink,
                  radius: 12,
                  minHeight: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    setState(() => _sent = true);
                  },
                  child: Center(
                    widthFactor: 1,
                    child: Text(t('Откликнуться', 'Сунуш берүү'), style: ts(14, w: 600, color: C.onInk)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class UrgentButton extends StatelessWidget {
  const UrgentButton({super.key});

  @override
  Widget build(BuildContext context) {
    return Tap(
      color: C.orangeTint,
      radius: 18,
      border: Border.all(color: C.orangeBorder, width: 1.5),
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      onTap: () {
        HapticFeedback.mediumImpact();
        showSoon(context,
            t('Срочный заказ появится вместе с созданием заказов', 'Шашылыш буйрутма буйрутма түзүү менен кошо чыгат'));
      },
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: smoothDecoration(radius: 12, color: C.orange),
            child: const Center(child: Ic('zap', size: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('Срочный заказ', 'Шашылыш буйрутма'), style: ts(16, w: 700)),
                const SizedBox(height: 2),
                Text(t('Мастера рядом получат уведомление сразу', 'Жакын жердеги усталар дароо эскертме алышат'),
                    style: ts(13, color: C.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Ic('chevRight', size: 20),
        ],
      ),
    );
  }
}

/// Линия этапов в виде размерной линии с чертежа.
class StageLine extends StatefulWidget {
  const StageLine({super.key, required this.current, this.selected, this.onTap});

  final int current;
  final int? selected;
  final ValueChanged<int>? onTap;

  @override
  State<StageLine> createState() => _StageLineState();
}

class _StageLineState extends State<StageLine> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _pulse.stop();
      _pulse.value = 0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = stages.length;
    return LayoutBuilder(
      builder: (context, constraints) {
        final col = constraints.maxWidth / n;
        return SizedBox(
          height: 76,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _DimLinePainter(current: widget.current, count: n)),
              ),
              Row(
                children: [
                  for (var i = 0; i < n; i++) SizedBox(width: col, child: _item(i)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _item(int i) {
    final s = stages[i];
    final done = i < widget.current;
    final now = i == widget.current;
    final strong = now || i == widget.selected;
    final status = done ? t('готово', 'даяр') : (now ? t('сейчас', 'азыр') : t('впереди', 'алдыда'));
    final label = OverflowBox(
      maxWidth: 140,
      child: Text(
        s.name,
        maxLines: 1,
        softWrap: false,
        style: ts(
          now ? 12.5 : 12.0,
          w: strong ? 700 : (done ? 500 : 400),
          color: (done || strong) ? C.ink : C.muted,
        ),
      ),
    );
    final top = i.isEven;

    Widget node;
    if (done) {
      node = Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(color: C.ink, shape: BoxShape.circle),
        child: Center(child: Ic('check', size: 13, color: C.onInk, stroke: 3)),
      );
    } else if (now) {
      node = AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final t = _pulse.value;
          return Transform.rotate(
            angle: math.pi / 4,
            child: Container(
              width: 18,
              height: 18,
              decoration:
                  smoothDecoration(radius: 3, color: C.orange, border: Border.all(color: C.ink, width: 2), shadows: [
                BoxShadow(
                  color: C.orange.withAlpha((128 * (1 - t)).round()),
                  spreadRadius: 11 * t,
                ),
              ]),
            ),
          );
        },
      );
    } else {
      node = Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: C.white,
          shape: BoxShape.circle,
          border: Border.all(color: C.ink.withValues(alpha: 0.45), width: 1.5),
        ),
      );
    }

    final onTap = widget.onTap;
    return Semantics(
      button: onTap != null,
      label: t('Этап ${i + 1}, ${s.name}, $status', 'Этап ${i + 1}, ${s.name}, $status'),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap(i);
              },
        child: Column(
          children: [
            SizedBox(height: 18, child: top ? label : null),
            const SizedBox(height: 6),
            SizedBox(height: 28, child: Center(child: node)),
            const SizedBox(height: 6),
            SizedBox(height: 18, child: top ? null : label),
          ],
        ),
      ),
    );
  }
}

class _DimLinePainter extends CustomPainter {
  _DimLinePainter({required this.current, required this.count});

  final int current;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    const y = 38.0;
    final w = size.width;
    final faint = Paint()
      ..color = C.ink38
      ..strokeWidth = 1.5;
    for (double x = 0; x < w; x += 8) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, w), y), faint);
    }
    final solid = Paint()
      ..color = C.ink
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final endX = (current + 0.5) * w / count;
    canvas.drawLine(const Offset(0, y), Offset(endX, y), solid);
    final ext = Paint()
      ..color = C.ink
      ..strokeWidth = 1.5;
    canvas.drawLine(const Offset(0.75, y - 10), const Offset(0.75, y + 10), ext);
    canvas.drawLine(const Offset(-5, y + 5), const Offset(5, y - 5), ext);
    canvas.drawLine(Offset(w - 0.75, y - 10), Offset(w - 0.75, y + 10), faint);
    canvas.drawLine(Offset(w - 5, y + 5), Offset(w + 5, y - 5), faint);
  }

  @override
  bool shouldRepaint(covariant _DimLinePainter oldDelegate) =>
      oldDelegate.current != current || oldDelegate.count != count;
}

class DashedDivider extends StatelessWidget {
  const DashedDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(painter: HDashPainter()),
    );
  }
}

class ProjectCard extends StatelessWidget {
  const ProjectCard({super.key, required this.onOpenStage});

  final ValueChanged<int> onOpenStage;

  @override
  Widget build(BuildContext context) {
    final s = stages[app.currentStage];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: smoothDecoration(radius: projectCardRadius, color: C.glass, border: glassBorder, shadows: softShadow),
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
                    Text(app.projectName, style: ts(18, w: 700, ls: -0.2)),
                    const SizedBox(height: 3),
                    Text(
                      t('${app.projectMeta}, этап ${app.currentStage + 1} из ${stages.length}',
                          '${app.projectMeta}, этап ${app.currentStage + 1} / ${stages.length}'),
                      style: ts(14, color: C.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${app.percent}%', style: ts(22, w: 600, h: 1, display: true)),
                  const SizedBox(height: 5),
                  Text(t('готово', 'даяр'), style: ts(12.5, color: C.muted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          StageLine(current: app.currentStage, onTap: onOpenStage),
          const SizedBox(height: 14),
          const DashedDivider(),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('Сейчас: ${s.name.toLowerCase()}', 'Азыр: ${s.name.toLowerCase()}'), style: ts(15, w: 600)),
                    const SizedBox(height: 2),
                    Text(app.statusLine, style: ts(13, color: C.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Tap(
                color: C.ink,
                radius: 14,
                minHeight: 44,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                onTap: () => onOpenStage(app.currentStage),
                child: Center(
                  widthFactor: 1,
                  child: Text(t('Открыть этап', 'Этапты ачуу'), style: ts(15, w: 600, color: C.onInk)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class StartProjectCard extends StatelessWidget {
  const StartProjectCard({super.key, required this.onPick});

  final ValueChanged<String> onPick;

  static const List<(String, String)> _types = [
    ('house', 'Дом'), // ru-only
    ('apart', 'Ремонт квартиры'), // ru-only
    ('fence', 'Забор'), // ru-only
    ('banya', 'Баня'), // ru-only
    ('garage', 'Гараж'), // ru-only
    ('dots', 'Другое'), // ru-only
  ];

  Widget _tile((String, String) t) {
    return Tap(
      color: C.tile,
      radius: 14,
      border: Border.all(color: C.line),
      minHeight: 92,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      onTap: () => onPick(t.$2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Ic(t.$1, size: 28, stroke: 1.5),
          const SizedBox(height: 8),
          Text(t.$2, textAlign: TextAlign.center, style: ts(13.5, w: 600, h: 1.2)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: smoothDecoration(radius: projectCardRadius, color: C.glass, border: glassBorder, shadows: softShadow),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('Начать проект', 'Долбоор баштоо'), style: ts(20, w: 700, ls: -0.2)),
          const SizedBox(height: 6),
          Text(
            t('Выберите, что строите или ремонтируете. Мы разобьём работу на этапы и подберём мастеров на каждый.',
                'Эмне куруп же оңдоп жатканыңызды тандаңыз. Ишти этаптарга бөлүп, ар бирине уста табабыз.'),
            style: ts(14, h: 1.45, color: C.muted),
          ),
          const SizedBox(height: 16),
          for (var r = 0; r < 2; r++) ...[
            if (r > 0) const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < 3; c++) ...[
                  if (c > 0) const SizedBox(width: 8),
                  Expanded(child: _tile(_types[r * 3 + c])),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class ExecutorBanner extends StatelessWidget {
  const ExecutorBanner({super.key, required this.onEnable});

  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: DashedRRectPainter(radius: 20, color: C.ink.withValues(alpha: 0.32)),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: smoothDecoration(radius: 20, color: C.white),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: smoothDecoration(radius: 12, color: C.inkTint),
              child: const Center(child: Ic('briefcase', size: 22)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t('Вы мастер или бригада?', 'Сиз устасызбы же бригадасызбы?'), style: ts(16, w: 600, h: 1.3)),
                  const SizedBox(height: 6),
                  Text(
                    t('Заполните анкету, и заказчики увидят вас в каталоге.',
                        'Анкетаны толтуруңуз, ошондо буйрутмачылар сизди каталогдон көрөт.'),
                    style: ts(13.5, h: 1.45, color: C.muted),
                  ),
                  const SizedBox(height: 12),
                  Tap(
                    color: C.white,
                    radius: 12,
                    border: Border.all(color: C.ink, width: 1.5),
                    minHeight: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    onTap: onEnable,
                    child: Center(
                      widthFactor: 1,
                      child: Text(t('Предложить свои услуги', 'Кызматыңызды сунуштоо'), style: ts(14, w: 600)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WarningBox extends StatelessWidget {
  const WarningBox({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: smoothDecoration(radius: 12, color: C.orangeTint, border: Border.all(color: C.orangeBorder)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(padding: EdgeInsets.only(top: 1), child: Ic('alert', size: 20)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: ts(13.5, h: 1.45))),
        ],
      ),
    );
  }
}

class ReportButton extends StatelessWidget {
  const ReportButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      minHeight: 44,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Ic('flag', size: 16),
          const SizedBox(width: 6),
          Text(t('Сообщить об ошибке', 'Ката тууралуу билдирүү'), style: ts(13.5, w: 600)),
        ],
      ),
    );
  }
}

class AiTipCard extends StatelessWidget {
  const AiTipCard({super.key, required this.stage});

  final Stage stage;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: smoothDecoration(radius: 20, color: C.white, border: Border.all(color: C.line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: smoothDecoration(radius: 10, color: C.ink),
                child: Center(child: Ic('spark', size: 18, color: C.onInk, stroke: 2)),
              ),
              const SizedBox(width: 10),
              Text(t('Подсказка ИИ', 'ЖИ кеңеши'), style: ts(16, w: 600)),
            ],
          ),
          const SizedBox(height: 12),
          Text(stage.tip, style: ts(15, h: 1.5)),
          if (stage.responsible) ...[
            const SizedBox(height: 12),
            const WarningBox(text: kResponsibleWarning),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                  child: Text(t('Оценки ИИ приблизительные', 'ЖИнин баалоолору болжолдуу'),
                      style: ts(12.5, color: C.muted))),
              ReportButton(
                onTap: () => showSoon(
                    context,
                    t('Спасибо! Жалобы начнём сохранять, когда подключим сервер',
                        'Рахмат! Даттанууларды сервер туташканда сактай баштайбыз')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

ShapeBorder _sheetShape() => const RoundedSuperellipseBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    );

Future<void> showMasterSheet(BuildContext context, Master m) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: C.white,
    shape: _sheetShape(),
    builder: (ctx) {
      void soon(String text) {
        Navigator.of(ctx).pop();
        showSoon(context, text);
      }

      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(width: 72, height: 72, child: PhotoBox(height: 72, icon: m.icon, iconSize: 32)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.name, style: ts(20, w: 700)),
                        const SizedBox(height: 2),
                        Text(m.trade, style: ts(14, color: C.muted)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: m.online ? C.greenMark : C.line,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              m.online ? t('в сети', 'тармакта') : t('был сегодня', 'бүгүн кирген'),
                              style: ts(13, w: 600, color: m.online ? C.greenText : C.muted),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              RatingLine(rating: m.rating, reviews: m.reviews, size: 14),
              const SizedBox(height: 8),
              PlaceLine(t('${m.district}, Бишкек', '${m.district}, Бишкек'), size: 14),
              const SizedBox(height: 10),
              Text(m.price, style: ts(18, w: 700)),
              const SizedBox(height: 20),
              Tap(
                color: C.ink,
                radius: 16,
                minHeight: 54,
                onTap: () => soon(t('Чат появится на следующем этапе', 'Чат кийинки этапта чыгат')),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Ic('chat', size: 20, color: C.onInk),
                      const SizedBox(width: 8),
                      Text(t('Написать в чате', 'Чатка жазуу'), style: ts(16, w: 600, color: C.onInk)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Tap(
                      color: C.white,
                      radius: 16,
                      minHeight: 50,
                      border: Border.all(color: C.line, width: 1.5),
                      onTap: () => soon(t('Связь через WhatsApp подключим вместе с чатом',
                          'WhatsApp аркылуу байланыш чат менен кошо кошулат')),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Ic('phone', size: 18),
                            const SizedBox(width: 8),
                            Text('WhatsApp', style: ts(15, w: 600)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Tap(
                      color: C.white,
                      radius: 16,
                      minHeight: 50,
                      border: Border.all(color: C.line, width: 1.5),
                      onTap: () => soon(t('Связь через Telegram подключим вместе с чатом',
                          'Telegram аркылуу байланыш чат менен кошо кошулат')),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Ic('send', size: 18),
                            const SizedBox(width: 8),
                            Text('Telegram', style: ts(15, w: 600)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// ИИ ещё не подключён: честно говорим, что он будет делать и чего не будет (ТЗ, первая версия).
Future<void> showAiSheet(BuildContext context, {String query = '', String mode = 'text'}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: C.white,
    shape: _sheetShape(),
    builder: (ctx) {
      final what = switch (mode) {
        'photo' => t('Вы сфотографируете место работы, а ИИ составит черновик заказа и подберёт категорию.',
            'Сиз иш ордун сүрөткө тартасыз, ал эми ЖИ буйрутманын алгачкы нускасын түзүп, категория тандайт.'),
        'voice' => t('Вы расскажете голосом, что нужно, а ИИ составит черновик заказа и подберёт категорию.',
            'Сиз эмне керек экенин үн менен айтасыз, ал эми ЖИ буйрутманын алгачкы нускасын түзүп, категория тандайт.'),
        _ => t('Вы опишете задачу своими словами, а ИИ составит черновик заказа и подберёт категорию.',
            'Сиз тапшырманы өз сөзүңүз менен жазасыз, ал эми ЖИ буйрутманын алгачкы нускасын түзүп, категория тандайт.'),
      };
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t('ИИ-помощник появится скоро', 'ЖИ-жардамчы жакында чыгат'), style: ts(22, w: 600, display: true)),
              const SizedBox(height: 12),
              Text(what, style: ts(16, h: 1.45)),
              if (query.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(t('Ваш текст: «$query»', 'Сиздин текст: «$query»'), style: ts(14, h: 1.4, color: C.muted)),
              ],
              const SizedBox(height: 12),
              Text(
                t('Текст вы проверите и поправите сами. Цену назовёт мастер, ИИ её не придумывает.',
                    'Текстти өзүңүз текшерип, оңдойсуз. Бааны уста айтат, ЖИ аны ойлоп чыгарбайт.'),
                style: ts(14, h: 1.45, color: C.muted),
              ),
              const SizedBox(height: 12),
              Text(
                  t('А пока опишите задачу сами: это займёт минуту.',
                      'Азырынча тапшырманы өзүңүз жазыңыз: бир мүнөт гана кетет.'),
                  style: ts(14, h: 1.45, color: C.muted)),
              const SizedBox(height: 20),
              PrimaryButton(
                label: t('Создать заказ', 'Буйрутма түзүү'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  openOrderForm(context, text: query);
                },
              ),
              const SizedBox(height: 8),
              SecondaryButton(label: t('Закрыть', 'Жабуу'), onTap: () => Navigator.of(ctx).pop()),
            ],
          ),
        ),
      );
    },
  );
}

/// Главная кнопка: тёмно-синяя, во всю ширину. Пока [busy], показывает крутилку и не нажимается.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onTap, this.busy = false, this.color});

  final String label;
  final VoidCallback? onTap;
  final bool busy;

  /// Цвет заливки. По умолчанию — фирменный синий.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    // Текст на заливке всегда белый: фирменный синий, зелёный, оранжевый.
    const fg = C.pure;
    final fill = color ?? C.brand;
    return Tap(
      color: enabled || busy ? fill : fill.withValues(alpha: 0.4),
      radius: 16,
      minHeight: 54,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      onTap: enabled ? onTap : null,
      semanticLabel: label,
      child: Center(
        widthFactor: 1,
        child: busy
            ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
            : Text(label, style: ts(16, w: 600, color: fg)),
      ),
    );
  }
}

/// Вторичная кнопка: белая с рамкой.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.label, required this.onTap, this.color, this.icon});

  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final i = icon;
    return Tap(
      color: C.white,
      radius: 16,
      minHeight: 50,
      border: Border.all(color: C.line, width: 1.5),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      onTap: onTap,
      semanticLabel: label,
      child: Center(
        widthFactor: 1,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (i != null) ...[Ic(i, size: 18, color: color ?? C.ink), const SizedBox(width: 8)],
            // Длинная подпись на узком экране чуть уменьшается, а не вылезает за край.
            Flexible(
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: ts(15, w: 600, color: color ?? C.ink))),
            ),
          ],
        ),
      ),
    );
  }
}

/// Оформление полей ввода в едином стиле.
InputDecoration inputDecoration({String? hint, String? label, Widget? prefix, String? error, String? counter}) {
  InputBorder b(Color c, [double w = 1]) => SmoothInputBorder(borderSide: BorderSide(color: c, width: w));
  return InputDecoration(
    hintText: hint,
    labelText: label,
    hintStyle: ts(16, color: C.muted),
    labelStyle: ts(15, color: C.muted),
    prefixIcon: prefix,
    errorText: error,
    errorMaxLines: 3,
    counterText: counter,
    filled: true,
    fillColor: C.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: b(C.line),
    enabledBorder: b(C.line),
    focusedBorder: b(C.ink, 1.6),
    errorBorder: b(C.red),
    focusedErrorBorder: b(C.red, 1.6),
  );
}

/// Красная строка с ошибкой под формой.
class ErrorText extends StatelessWidget {
  const ErrorText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: EdgeInsets.only(top: 1), child: Ic('alert', size: 18, color: C.red)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: ts(14, color: C.red, h: 1.35))),
        ],
      ),
    );
  }
}

/// Экран на бумаге с сеткой, с кнопкой «назад» и заголовком.
class PaperPage extends StatelessWidget {
  const PaperPage({super.key, required this.child, this.title, this.trailing, this.bottom});

  final Widget child;
  final String? title;
  final Widget? trailing;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final heading = title;
    final b = bottom;
    return Scaffold(
      backgroundColor: C.paper,
      body: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: GridPainter(color: C.grid))),
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: t('Назад', 'Артка'),
                        icon: const Ic('chevLeft', size: 26),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: heading == null
                            ? const SizedBox()
                            : Text(heading,
                                style: ts(22, w: 700, ls: -0.3), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                      if (trailing case final w?) w,
                    ],
                  ),
                ),
                Expanded(child: child),
                if (b != null)
                  Container(
                    decoration: BoxDecoration(color: C.white, border: Border(top: BorderSide(color: C.line))),
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: SafeArea(top: false, child: b),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Раздел формы: заголовок, пояснение и поле.
class FormBlock extends StatelessWidget {
  const FormBlock({super.key, required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: ts(18, w: 600))),
          if (subtitle case final s?) ...[const SizedBox(height: 2), Text(s, style: ts(13.5, color: C.muted, h: 1.35))],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// Выбор-«таблетка»: категория, вариант. Выбранная тёмная с галочкой.
class PickChip extends StatelessWidget {
  const PickChip({super.key, required this.label, required this.selected, required this.onTap, this.icon});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? C.pure : C.ink;
    return Semantics(
      selected: selected,
      child: Tap(
        color: selected ? C.brand : C.white,
        radius: 999,
        border: Border.all(color: selected ? C.brand : C.line),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        minHeight: 44,
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected)
              Ic('check', size: 16, color: fg, stroke: 2.4)
            else if (icon case final i?)
              Ic(i, size: 16, color: fg),
            if (selected || icon != null) const SizedBox(width: 6),
            Flexible(child: Text(label, style: ts(14, w: 500, color: fg))),
          ],
        ),
      ),
    );
  }
}

/// Кнопка-вариант в ряду «выберите одно»: выбранная залита тёмным.
class ChoicePill extends StatelessWidget {
  const ChoicePill({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Tap(
        color: selected ? C.brand : C.white,
        radius: 999,
        border: Border.all(color: selected ? C.brand : C.line),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        onTap: onTap,
        semanticLabel: label,
        child: SizedBox(
          height: 44,
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(13.5, w: 600, color: selected ? C.pure : C.ink),
            ),
          ),
        ),
      ),
    );
  }
}
