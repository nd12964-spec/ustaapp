// Уведомления внутри приложения: колокольчик со счётчиком и список.
// Пуш на закрытый телефон добавится вместе с Firebase и поведёт сюда же.

import 'package:flutter/material.dart';

import 'auth_screens.dart';
import 'chat_screens.dart';
import 'backend.dart';
import 'icons.dart';
import 'l10n.dart';
import 'models.dart';
import 'order_logic.dart';
import 'order_screen.dart';
import 'response_screens.dart';
import 'review_screens.dart';
import 'theme.dart';
import 'widgets.dart';

/// Колокольчик на главной: красная точка с числом непрочитанных.
class NoticeBell extends StatelessWidget {
  const NoticeBell({super.key, this.onWave = false});

  /// Колокольчик лежит на «волне» главной: полупрозрачный.
  final bool onWave;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Notice>?>(
      valueListenable: myNotices,
      builder: (context, _, __) {
        final n = unreadNotices;
        return Tap(
          color: onWave ? palette.waveGlass : C.white,
          radius: 16,
          border: Border.all(color: onWave ? palette.waveGlassEdge : C.line),
          semanticLabel:
              n == 0 ? t('Уведомления', 'Эскертмелер') : t('Уведомления, новых: $n', 'Эскертмелер, жаңы: $n'),
          onTap: () => openNotices(context),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(child: Ic('bell', size: 22, color: onWave ? palette.waveInk : C.ink)),
                if (n > 0)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 18),
                      height: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration:
                          smoothDecoration(radius: 999, color: C.badge, border: Border.all(color: C.pure, width: 1.5)),
                      child: Center(
                        child: Text(n > 9 ? '9+' : '$n', style: ts(10.5, w: 700, color: C.pure)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Future<void> openNotices(BuildContext context) async {
  final nav = Navigator.of(context);
  final ok = await ensureSignedIn(context,
      reason: t('Уведомления о заказах и откликах видны после входа.',
          'Буйрутмалар жана сунуштар тууралуу эскертмелер киргенден кийин көрүнөт.'));
  if (!ok || !nav.mounted) return;
  nav.push(MaterialPageRoute<void>(builder: (_) => const NoticesScreen()));
}

/// Открыть то, о чём уведомление: свой заказ или заказ глазами мастера.
Future<void> openNoticeTarget(BuildContext context, Notice n) async {
  if (n.kind == NoticeKind.newMessage && n.orderId != null) {
    await openChat(context, n.orderId!);
    return;
  }
  if (n.kind == NoticeKind.newReview) {
    await refreshMyExecutor();
    if (context.mounted) openMyReviews(context);
    return;
  }
  final id = n.orderId;
  if (id == null) return;
  if (n.isAboutMyOrder) {
    await refreshMyOrders();
    if (!context.mounted) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OrderScreen(orderId: id)));
  } else {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FeedOrderScreen(orderId: id)));
  }
}

class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  /// Что было непрочитанным в момент открытия: эти строки остаются выделенными, пока экран открыт.
  Set<int> _fresh = {};

  @override
  void initState() {
    super.initState();
    _fresh = {
      for (final n in myNotices.value ?? const <Notice>[])
        if (!n.isRead) n.id
    };
    refreshNotices().then((_) {
      if (!mounted) return;
      setState(() => _fresh = {
            ..._fresh,
            for (final n in myNotices.value ?? const <Notice>[])
              if (!n.isRead) n.id
          });
      markNoticesRead();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PaperPage(
      title: t('Уведомления', 'Эскертмелер'),
      child: ValueListenableBuilder<List<Notice>?>(
        valueListenable: myNotices,
        builder: (context, list, _) {
          if (list == null) return Center(child: CircularProgressIndicator(color: C.ink));
          // Пришло новое, пока экран открыт: показать выделенным и отметить прочитанным.
          final arrived = {
            for (final n in list)
              if (!n.isRead) n.id
          }.difference(_fresh);
          if (arrived.isNotEmpty) {
            _fresh = {..._fresh, ...arrived};
            WidgetsBinding.instance.addPostFrameCallback((_) => markNoticesRead());
          }
          return RefreshIndicator(
            color: C.ink,
            onRefresh: refreshNotices,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Column(
                      children: [
                        Ic('bell', size: 40, color: C.muted),
                        const SizedBox(height: 12),
                        Text(t('Уведомлений пока нет', 'Азырынча эскертме жок'), style: ts(17, w: 600)),
                        const SizedBox(height: 6),
                        Text(
                          t('Здесь появятся отклики на ваши заказы, а мастерам — новые заказы по их специальностям.',
                              'Бул жерде буйрутмаларыңызга сунуштар, ал эми усталарга адистиги боюнча жаңы буйрутмалар пайда болот.'),
                          style: ts(14, color: C.muted, h: 1.4),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                for (final n in list) ...[
                  _NoticeTile(notice: n, fresh: _fresh.contains(n.id)),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _NoticeTile extends StatelessWidget {
  const _NoticeTile({required this.notice, required this.fresh});

  final Notice notice;
  final bool fresh;

  static String _icon(NoticeKind k) => switch (k) {
        NoticeKind.newOrder => 'briefcase',
        NoticeKind.directOrder => 'send',
        NoticeKind.newResponse => 'chat',
        NoticeKind.selected => 'check',
        NoticeKind.notSelected => 'user',
        NoticeKind.closeReminder => 'clock',
        NoticeKind.newReview => 'star',
        NoticeKind.newMessage => 'chat',
      };

  @override
  Widget build(BuildContext context) {
    final n = notice;
    final good = n.kind == NoticeKind.selected || n.kind == NoticeKind.newResponse || n.kind == NoticeKind.newReview;
    return Tap(
      color: fresh ? C.white : C.glass,
      radius: 18,
      border: Border.all(color: fresh ? C.orangeBorder : C.line),
      padding: const EdgeInsets.all(12),
      onTap: () => openNoticeTarget(context, n),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: smoothDecoration(radius: 12, color: good ? C.greenTint : C.inkTint),
            child: Center(child: Ic(_icon(n.kind), size: 20, color: good ? C.greenText : C.ink)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(n.title, style: ts(15, w: fresh ? 700 : 600, h: 1.3)),
                if (n.body.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(n.body, style: ts(14, h: 1.4, color: C.muted), maxLines: 3, overflow: TextOverflow.ellipsis),
                ],
                const SizedBox(height: 4),
                Text(formatWhen(n.createdAt, DateTime.now()), style: ts(12.5, color: C.muted)),
              ],
            ),
          ),
          if (fresh)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(top: 6, left: 6),
              decoration: const BoxDecoration(color: C.orange, shape: BoxShape.circle),
            ),
        ],
      ),
    );
  }
}
