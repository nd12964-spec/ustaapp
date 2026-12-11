// Отзывы: оценка мастера в закрытом заказе, список отзывов о мастере, ответ мастера, жалоба.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_screens.dart';
import 'backend.dart';
import 'icons.dart';
import 'l10n.dart';
import 'mascot.dart';
import 'models.dart';
import 'order_logic.dart';
import 'review_logic.dart';
import 'theme.dart';
import 'widgets.dart';

/// Пять звёзд для показа.
class Stars extends StatelessWidget {
  const Stars({super.key, required this.rating, this.size = 16});

  final int rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: t('Оценка $rating из 5', 'Баа: 5тен $rating'),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: Ic('star', size: size, color: i <= rating ? C.star : C.line, filled: i <= rating),
            ),
        ],
      ),
    );
  }
}

/// Выбор оценки: крупные звёзды и слово под ними.
class StarPicker extends StatelessWidget {
  const StarPicker({super.key, required this.value, required this.onChanged});

  final int? value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final v = value ?? 0;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 1; i <= 5; i++)
              Semantics(
                button: true,
                selected: i == v,
                label: t('$i из 5', '5тен $i'),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onChanged(i);
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Ic('star', size: 38, color: i <= v ? C.star : C.line, filled: i <= v),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(v == 0 ? t('Нажмите на звезду', 'Жылдызды басыңыз') : ratingWords[v]!,
            style: ts(14, w: 600, color: v == 0 ? C.muted : C.ink)),
      ],
    );
  }
}

// ───────────── Отзыв в закрытом заказе ─────────────

/// В закрытом заказе: оценить мастера или посмотреть свой отзыв.
class LeaveReviewBlock extends StatefulWidget {
  const LeaveReviewBlock({super.key, required this.order, required this.executorName});

  final Order order;
  final String executorName;

  @override
  State<LeaveReviewBlock> createState() => _LeaveReviewBlockState();
}

class _LeaveReviewBlockState extends State<LeaveReviewBlock> {
  late int? _rating = widget.order.review?.rating;
  late final _text = TextEditingController(text: widget.order.review?.text ?? '');
  bool _editing = false;
  bool _busy = false;
  List<String> _errors = const [];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final errors = validateReview(_rating, _text.text);
    setState(() => _errors = errors);
    if (errors.isNotEmpty) {
      HapticFeedback.heavyImpact();
      return;
    }
    setState(() => _busy = true);
    try {
      await reviewRepo.leave(widget.order.id, _rating!, _text.text);
      HapticFeedback.mediumImpact();
      mascot.react(_rating! >= 4 ? MascotClip.happy : MascotClip.nod);
      await refreshMyOrders();
      if (mounted) {
        setState(() => _editing = false);
        showSoon(context, t('Спасибо! Отзыв опубликован', 'Рахмат! Пикир жарыяланды'));
      }
    } on BackendFailure catch (e) {
      if (mounted) setState(() => _errors = [e.message]);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.order.review;
    if (r != null && !_editing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(t('Ваш отзыв', 'Сиздин пикир'), style: ts(18, w: 600))),
          const SizedBox(height: 10),
          ReviewTile(review: r),
          if (r.canEdit) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: SecondaryButton(
                label: t('Изменить отзыв', 'Пикирди өзгөртүү'),
                onTap: () => setState(() {
                  _editing = true;
                  _rating = r.rating;
                  _text.text = r.text;
                }),
              ),
            ),
          ],
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: smoothDecoration(radius: cardRadius, color: C.glass, border: glassBorder),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('Как поработал ${widget.executorName}?', '${widget.executorName} кандай иштеди?'),
              style: ts(18, w: 700), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
            t('Отзыв увидят другие заказчики. Мастер сможет ответить.',
                'Пикирди башка буйрутмачылар көрөт. Уста жооп бере алат.'),
            style: ts(13.5, color: C.muted, h: 1.35),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          StarPicker(
            value: _rating,
            onChanged: (v) => setState(() {
              _rating = v;
              _errors = const [];
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 6,
            maxLength: maxReviewText,
            textCapitalization: TextCapitalization.sentences,
            style: ts(16, h: 1.4),
            decoration: inputDecoration(
                hint: t('Что понравилось, что нет: качество, сроки, цена. По желанию',
                    'Эмнеси жакты, эмнеси жакпады: сапаты, мөөнөтү, баасы. Каалооңуз боюнча')),
          ),
          for (final e in _errors) Padding(padding: const EdgeInsets.only(bottom: 8), child: ErrorText(e)),
          PrimaryButton(
              label: r == null ? t('Опубликовать отзыв', 'Пикир жарыялоо') : t('Сохранить', 'Сактоо'),
              busy: _busy,
              onTap: _send),
          if (_editing)
            TextButton(
              onPressed: () => setState(() {
                _editing = false;
                _errors = const [];
              }),
              child: Text(t('Не менять', 'Өзгөртпөө'), style: ts(14, w: 600, color: C.muted)),
            ),
        ],
      ),
    );
  }
}

// ───────────── Отзыв в списке ─────────────

class ReviewTile extends StatelessWidget {
  const ReviewTile({super.key, required this.review, this.onReply, this.onReport});

  final Review review;

  /// Мастер смотрит отзывы о себе: можно ответить.
  final VoidCallback? onReply;

  /// Чужой отзыв: можно пожаловаться.
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final r = review;
    final reply = r.reply;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: smoothDecoration(radius: 18, color: C.glass, border: glassBorder),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stars(rating: r.rating, size: 15),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  [if (r.author.isNotEmpty) r.author, formatWhen(r.createdAt, DateTime.now())].join(' · '),
                  style: ts(13, color: C.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (onReport != null)
                SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: t('Пожаловаться на отзыв', 'Пикирге даттануу'),
                    onPressed: onReport,
                    icon: Ic('flag', size: 16, color: C.muted),
                  ),
                ),
            ],
          ),
          if (r.text.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(r.text, style: ts(15, h: 1.45)),
          ],
          if (reply != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: smoothDecoration(radius: 12, color: C.inkTint),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t('Ответ мастера', 'Устанын жообу'), style: ts(12.5, w: 600, color: C.muted)),
                  const SizedBox(height: 3),
                  Text(reply, style: ts(14, h: 1.4)),
                ],
              ),
            ),
          ],
          if (onReply != null) ...[
            const SizedBox(height: 8),
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36)),
              onPressed: onReply,
              child: Text(reply == null ? t('Ответить', 'Жооп берүү') : t('Изменить ответ', 'Жоопту өзгөртүү'),
                  style: ts(14, w: 600)),
            ),
          ],
        ],
      ),
    );
  }
}

// ───────────── Жалоба и ответ ─────────────

Future<void> reportReview(BuildContext context, Review r) async {
  final ok = await ensureSignedIn(context,
      reason: t('Чтобы пожаловаться, войдите по номеру телефона.', 'Даттануу үчүн телефон номериңиз менен кириңиз.'));
  if (!ok || !context.mounted) return;
  final reason = await showModalBottomSheet<ReportReason>(
    context: context,
    showDragHandle: true,
    backgroundColor: C.white,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t('Что не так с отзывом?', 'Пикирдин эмнеси туура эмес?'), style: ts(20, w: 700)),
            const SizedBox(height: 4),
            Text(
                t('Жалобу проверит администратор. Автор не узнает, кто пожаловался.',
                    'Даттанууну администратор текшерет. Ким даттанганын автор билбейт.'),
                style: ts(14, color: C.muted, h: 1.35)),
            const SizedBox(height: 8),
            for (final reason in ReportReason.values)
              Tap(
                minHeight: 48,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                onTap: () => Navigator.pop(ctx, reason),
                child: Row(
                  children: [
                    Expanded(child: Text(reportReasonLabels[reason]!, style: ts(16))),
                    Ic('chevRight', size: 18, color: C.muted),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
  if (reason == null || !context.mounted) return;
  try {
    await reviewRepo.report(r.id, reason);
    if (context.mounted) showSoon(context, t('Спасибо, жалоба отправлена', 'Рахмат, даттануу жөнөтүлдү'));
  } on BackendFailure catch (e) {
    if (context.mounted) showSoon(context, e.message);
  }
}

/// Окно ответа мастера. Возвращает обновлённый отзыв или null.
Future<Review?> replyToReview(BuildContext context, Review r) {
  return showModalBottomSheet<Review>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: C.white,
    builder: (ctx) => _ReplySheet(review: r),
  );
}

class _ReplySheet extends StatefulWidget {
  const _ReplySheet({required this.review});

  final Review review;

  @override
  State<_ReplySheet> createState() => _ReplySheetState();
}

class _ReplySheetState extends State<_ReplySheet> {
  late final _c = TextEditingController(text: widget.review.reply ?? '');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final errors = validateReply(_c.text);
    if (errors.isNotEmpty) {
      setState(() => _error = errors.first);
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await reviewRepo.reply(widget.review.id, _c.text);
      if (mounted) Navigator.pop(context, r);
    } on BackendFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t('Ответ на отзыв', 'Пикирге жооп'), style: ts(20, w: 700)),
            const SizedBox(height: 4),
            Text(
                t('Ответ увидят все, кто читает отзывы. Пишите спокойно и по делу.',
                    'Жоопту пикирлерди окугандардын баары көрөт. Сабырдуу жана ишке тиешелүү жазыңыз.'),
                style: ts(14, color: C.muted, h: 1.35)),
            const SizedBox(height: 12),
            TextField(
              controller: _c,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: maxReplyText,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() => _error = null),
              style: ts(16, h: 1.4),
              decoration: inputDecoration(
                  hint: t('Например: спасибо за отзыв! Рад был помочь',
                      'Мисалы: пикириңиз үчүн рахмат! Жардам бергениме кубанычтамын')),
            ),
            if (_error case final e?) Padding(padding: const EdgeInsets.only(bottom: 8), child: ErrorText(e)),
            PrimaryButton(label: t('Опубликовать ответ', 'Жооп жарыялоо'), busy: _busy, onTap: _send),
          ],
        ),
      ),
    );
  }
}

// ───────────── Все отзывы о мастере ─────────────

void openReviews(BuildContext context, Executor e) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReviewsScreen(executor: e)));

/// Отзывы обо мне: для мастера из уведомления «Новый отзыв».
void openMyReviews(BuildContext context) {
  final e = myExecutor.value;
  if (e == null) return;
  openReviews(context, e);
}

class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key, required this.executor});

  final Executor executor;

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  late Future<List<Review>> _future = reviewRepo.forExecutor(widget.executor.id);

  void _reload() => setState(() {
        _future = reviewRepo.forExecutor(widget.executor.id);
      });

  bool get _isMe => widget.executor.id == auth.account?.id;

  @override
  Widget build(BuildContext context) {
    return PaperPage(
      title: _isMe ? t('Отзывы обо мне', 'Мен жөнүндө пикирлер') : t('Отзывы', 'Пикирлер'),
      child: FutureBuilder<List<Review>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError)
            return Center(
                child:
                    SecondaryButton(label: t('Не загрузилось. Повторить', 'Жүктөлгөн жок. Кайталоо'), onTap: _reload));
          final list = snap.data;
          if (list == null) return Center(child: CircularProgressIndicator(color: C.ink));
          final sum = reviewSummary(list);
          return RefreshIndicator(
            color: C.ink,
            onRefresh: () async {
              _reload();
              await _future;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                Text(widget.executor.displayName, style: ts(14, color: C.muted)),
                const SizedBox(height: 10),
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Text(
                      _isMe
                          ? t('Отзывов пока нет. Заказчик может оставить отзыв, когда закроет заказ.',
                              'Азырынча пикир жок. Буйрутмачы буйрутманы жапканда пикир калтыра алат.')
                          : t('Отзывов пока нет. Их оставляют только после закрытого заказа.',
                              'Азырынча пикир жок. Пикир буйрутма жабылгандан кийин гана калтырылат.'),
                      style: ts(15, color: C.muted, h: 1.4),
                      textAlign: TextAlign.center,
                    ),
                  )
                else ...[
                  _Summary(average: sum.average!, counts: sum.counts, total: list.length),
                  const SizedBox(height: 16),
                  for (final r in list) ...[
                    ReviewTile(
                      review: r,
                      onReply: _isMe
                          ? () async {
                              final updated = await replyToReview(context, r);
                              if (updated != null) _reload();
                            }
                          : null,
                      onReport: !_isMe && !r.isMine ? () => reportReview(context, r) : null,
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.average, required this.counts, required this.total});

  final double average;
  final List<int> counts;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Column(
          children: [
            Text(fmtRating(average), style: ts(36, w: 700, ls: -1)),
            Stars(rating: average.round(), size: 14),
            const SizedBox(height: 4),
            Text(reviewsLabel(total), style: ts(12.5, color: C.muted)),
          ],
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            children: [
              for (var i = 0; i < 5; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      SizedBox(width: 14, child: Text('${5 - i}', style: ts(12.5, color: C.muted))),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ClipRSuperellipse(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: total == 0 ? 0 : counts[i] / total,
                            minHeight: 7,
                            backgroundColor: C.line,
                            color: C.star,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Раздел «Отзывы» в карточке мастера: последние три и ссылка на все.
class ReviewsPreview extends StatefulWidget {
  const ReviewsPreview({super.key, required this.executor});

  final Executor executor;

  @override
  State<ReviewsPreview> createState() => _ReviewsPreviewState();
}

class _ReviewsPreviewState extends State<ReviewsPreview> {
  late final Future<List<Review>> _future = reviewRepo.forExecutor(widget.executor.id);

  @override
  Widget build(BuildContext context) {
    final e = widget.executor;
    return FutureBuilder<List<Review>>(
      future: _future,
      builder: (context, snap) {
        final list = snap.data;
        if (list == null) {
          return Text(
              snap.hasError
                  ? t('Отзывы не загрузились', 'Пикирлер жүктөлгөн жок')
                  : t('Загружаем отзывы…', 'Пикирлер жүктөлүүдө…'),
              style: ts(14, color: C.muted));
        }
        if (list.isEmpty) {
          return Text(
              t('Отзывов пока нет. Их оставляют только после закрытого заказа',
                  'Азырынча пикир жок. Пикир буйрутма жабылгандан кийин гана калтырылат'),
              style: ts(14, color: C.muted, h: 1.4));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final r in list.take(3)) ...[
              ReviewTile(
                  review: r, onReport: e.id != auth.account?.id && !r.isMine ? () => reportReview(context, r) : null),
              const SizedBox(height: 8),
            ],
            if (list.length > 3 || e.id == auth.account?.id)
              Align(
                alignment: Alignment.centerLeft,
                child: SecondaryButton(
                  label: e.id == auth.account?.id
                      ? t('Все отзывы и ответы', 'Бардык пикирлер жана жооптор')
                      : t('Все отзывы · ${list.length}', 'Бардык пикирлер · ${list.length}'),
                  onTap: () => openReviews(context, e),
                ),
              ),
          ],
        );
      },
    );
  }
}
