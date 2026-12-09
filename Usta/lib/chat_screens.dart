// Чат по заказу: список переписок (вкладка «Чаты») и сама переписка с фото, звонком и WhatsApp.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'auth_screens.dart';
import 'backend.dart';
import 'catalog_screen.dart';
import 'chat_logic.dart';
import 'icons.dart';
import 'l10n.dart';
import 'models.dart';
import 'order_logic.dart';
import 'photo_logic.dart';
import 'photos.dart';
import 'response_logic.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> openChat(BuildContext context, int orderId) async {
  await refreshChats();
  if (!context.mounted) return;
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(orderId: orderId)));
}

// ───────────── Вкладка «Чаты» ─────────────

class ChatsTab extends StatelessWidget {
  const ChatsTab({super.key, required this.onFindMaster});

  final VoidCallback onFindMaster;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([auth, myChats]),
      builder: (context, _) {
        final list = myChats.value;
        return RefreshIndicator(
          color: C.ink,
          onRefresh: refreshChats,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
            children: [
              Text(t('Чаты', 'Чаттар'), style: ts(26, w: 700, ls: -0.5)),
              const SizedBox(height: 16),
              if (!auth.isSignedIn)
                _Empty(
                  text: t('Войдите, чтобы видеть переписки по своим заказам.',
                      'Буйрутмаларыңыз боюнча кат алышууну көрүү үчүн кириңиз.'),
                  button: t('Войти', 'Кирүү'),
                  onTap: () => ensureSignedIn(context,
                      reason: t('Чтобы видеть чаты, войдите по номеру телефона.',
                          'Чаттарды көрүү үчүн телефон номериңиз менен кириңиз.')),
                )
              else if (list == null)
                Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Center(child: CircularProgressIndicator(color: C.ink)),
                )
              else if (list.isEmpty)
                _Empty(
                  text: t('Чат с мастером откроется, когда вы выберете его исполнителем заказа. ',
                          'Устаны буйрутманын аткаруучусу кылып тандаганда, аны менен чат ачылат. ') +
                      t('Мастерам чат открывается, когда их выбрали.', 'Усталарга чат аларды тандаганда ачылат.'),
                  button: t('Найти мастера', 'Уста табуу'),
                  onTap: onFindMaster,
                )
              else
                for (final c in list) ...[ChatTile(chat: c), const SizedBox(height: 8)],
            ],
          ),
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text, required this.button, required this.onTap});

  final String text;
  final String button;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: smoothDecoration(radius: 20, color: C.white, border: Border.all(color: C.line)),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: C.inkTint, shape: BoxShape.circle),
            child: const Center(child: Ic('chat', size: 28)),
          ),
          const SizedBox(height: 16),
          Text(t('Пока нет переписок', 'Азырынча кат алышуу жок'), style: ts(18, w: 700)),
          const SizedBox(height: 6),
          Text(text, textAlign: TextAlign.center, style: ts(14, h: 1.45, color: C.muted)),
          const SizedBox(height: 18),
          SecondaryButton(label: button, onTap: onTap),
        ],
      ),
    );
  }
}

class ChatTile extends StatelessWidget {
  const ChatTile({super.key, required this.chat});

  final ChatSummary chat;

  @override
  Widget build(BuildContext context) {
    final c = chat;
    final last = c.last;
    return FutureBuilder<CatalogData>(
      future: cachedCatalog(),
      builder: (context, snap) {
        final cat = snap.data?.category(c.categoryId);
        return Tap(
          color: C.glass,
          radius: 18,
          border: glassBorder,
          shadow: softShadow,
          padding: const EdgeInsets.all(12),
          onTap: () => openChat(context, c.orderId),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: smoothDecoration(radius: 14, color: C.inkTint),
                child: Center(child: Ic(cat?.icon ?? 'chat', size: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(c.otherName.isEmpty ? t('Собеседник', 'Маектеш') : c.otherName,
                              style: ts(16, w: 600), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        if (last != null)
                          Text(formatWhen(last.createdAt, DateTime.now()), style: ts(12, color: C.muted)),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${c.iAmCustomer ? t('Мастер', 'Уста') : t('Заказчик', 'Буйрутмачы')} · ${orderSnippetText(c.description)}',
                      style: ts(12.5, color: C.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            lastLine(c, auth.account?.id ?? ''),
                            style: ts(14, w: c.unread > 0 ? 600 : 400, color: c.unread > 0 ? C.ink : C.muted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (c.unread > 0)
                          Container(
                            margin: const EdgeInsets.only(left: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: smoothDecoration(radius: 999, color: C.badge),
                            child: Text('${c.unread}', style: ts(12, w: 700, color: C.pure)),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

String orderSnippetText(String description) {
  final t = description.trim().replaceAll(RegExp(r'\s+'), ' ');
  return t.length <= 50 ? t : '${t.substring(0, 49)}…';
}

// ───────────── Переписка ─────────────

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.orderId});

  final int orderId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  List<ChatMessage>? _messages;
  String? _loadError;
  bool _sending = false;
  bool _picking = false;
  Contact? _contact;

  ChatSummary? get _chat => myChats.value?.where((c) => c.orderId == widget.orderId).firstOrNull;

  @override
  void initState() {
    super.initState();
    chatRepo.watch(widget.orderId, _load);
    _load();
    orderRepo.contact(widget.orderId).then((c) {
      if (mounted) setState(() => _contact = c);
    }).catchError((Object _) {});
  }

  @override
  void dispose() {
    chatRepo.watch(null, () {});
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await chatRepo.messages(widget.orderId);
      if (!mounted) return;
      setState(() {
        _messages = list;
        _loadError = null;
      });
      final me = auth.account?.id;
      if (list.any((m) => m.senderId != me && m.readAt == null)) {
        await chatRepo.markRead(widget.orderId);
        refreshNotices();
      }
      refreshChats();
    } on BackendFailure catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  Future<void> _send({PreparedPhoto? photo}) async {
    final text = photo == null ? _input.text : '';
    if (validateMessage(text, hasPhoto: photo != null).isNotEmpty) return;
    setState(() => _sending = true);
    try {
      final m = await chatRepo.send(widget.orderId, text, photo: photo);
      if (photo == null) _input.clear();
      HapticFeedback.lightImpact();
      if (mounted) setState(() => _messages = [...?_messages, m]);
      refreshChats();
    } on BackendFailure catch (e) {
      if (mounted) showSoon(context, e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickPhoto() async {
    setState(() => _picking = true);
    try {
      final picked = await pickPhotos(1, max: 1);
      if (picked.photos.isNotEmpty) await _send(photo: picked.photos.first);
      if (picked.note case final n? when mounted) showSoon(context, n);
    } catch (_) {
      if (mounted) showSoon(context, t('Не получилось открыть фото', 'Сүрөт ачылган жок'));
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _report(ChatMessage m) async {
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
              Text(t('Пожаловаться на сообщение', 'Билдирүүгө даттануу'), style: ts(20, w: 700)),
              const SizedBox(height: 4),
              Text(
                  t('Администратор проверит переписку. Собеседник не узнает, что вы пожаловались.',
                      'Администратор кат алышууну текшерет. Маектешиңиз даттанганыңызды билбейт.'),
                  style: ts(14, color: C.muted, h: 1.35)),
              const SizedBox(height: 8),
              for (final r in ReportReason.values)
                Tap(
                  minHeight: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  onTap: () => Navigator.pop(ctx, r),
                  child: Row(
                    children: [
                      Expanded(child: Text(reportReasonLabels[r]!, style: ts(16))),
                      Ic('chevRight', size: 18, color: C.muted),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (reason == null || !mounted) return;
    try {
      await chatRepo.report(m.id, reason);
      if (mounted) showSoon(context, t('Спасибо, жалоба отправлена', 'Рахмат, даттануу жөнөтүлдү'));
    } on BackendFailure catch (e) {
      if (mounted) showSoon(context, e.message);
    }
  }

  Future<void> _launch(Uri uri) async {
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) {
      final phone = formatPhone(_contact?.phone ?? '');
      showSoon(context, t('Не получилось открыть. Номер: $phone', 'Ачылган жок. Номер: $phone'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<ChatSummary>?>(
      valueListenable: myChats,
      builder: (context, _, __) {
        final chat = _chat;
        final contact = _contact;
        return Scaffold(
          backgroundColor: C.paper,
          body: SafeArea(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(4, 4, 8, 8),
                  decoration: BoxDecoration(color: C.white, border: Border(bottom: BorderSide(color: C.line))),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: t('Назад', 'Артка'),
                        icon: const Ic('chevLeft', size: 26),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(chat?.otherName ?? t('Чат', 'Чат'),
                                style: ts(17, w: 700), maxLines: 1, overflow: TextOverflow.ellipsis),
                            if (chat != null)
                              Text(orderSnippetText(chat.description),
                                  style: ts(12.5, color: C.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                      if (contact != null) ...[
                        IconButton(
                          tooltip: t('Позвонить', 'Чалуу'),
                          icon: const Ic('phone', size: 22),
                          onPressed: () => _launch(callUri(contact.phone)),
                        ),
                        IconButton(
                          tooltip: t('Написать в WhatsApp', 'WhatsApp\'ка жазуу'),
                          icon: const Ic('send', size: 22),
                          onPressed: () => _launch(whatsappUri(contact.phone)),
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(child: _list()),
                if (chat != null && !chat.canWrite)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    color: C.inkTint,
                    child: Text(
                        t('Заказ отменён. Переписку можно читать, но писать нельзя.',
                            'Буйрутма жокко чыгарылды. Кат алышууну окууга болот, бирок жазууга болбойт.'),
                        style: ts(14, color: C.muted),
                        textAlign: TextAlign.center),
                  )
                else
                  _composer(),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _list() {
    final list = _messages;
    if (_loadError case final e? when list == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(e, style: ts(15, color: C.muted), textAlign: TextAlign.center),
              const SizedBox(height: 12),
              SecondaryButton(label: t('Повторить', 'Кайталоо'), onTap: _load),
            ],
          ),
        ),
      );
    }
    if (list == null) return Center(child: CircularProgressIndicator(color: C.ink));
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            t('Напишите первым: договоритесь о времени, адресе и цене. Фото можно прикрепить кнопкой с камерой.',
                'Биринчи жазыңыз: убакыт, дарек жана баа боюнча макулдашыңыз. Сүрөттү камера баскычы менен тиркесеңиз болот.'),
            style: ts(14.5, color: C.muted, h: 1.45),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final me = auth.account?.id;
    final now = DateTime.now();
    // Список перевёрнут: новые снизу, и он сам держится у последнего сообщения.
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      itemCount: list.length,
      itemBuilder: (context, rev) {
        final i = list.length - 1 - rev;
        final m = list[i];
        return Column(
          children: [
            if (startsNewDay(list, i))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(formatDay(m.createdAt, now), style: ts(12.5, w: 600, color: C.muted)),
              ),
            _Bubble(
              message: m,
              mine: m.senderId == me,
              onPhoto: (p) => openPhotos(context, [p], 0),
              onReport: m.senderId == me ? null : () => _report(m),
            ),
          ],
        );
      },
    );
  }

  Widget _composer() {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      decoration: BoxDecoration(color: C.white, border: Border(top: BorderSide(color: C.line))),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: t('Прикрепить фото', 'Сүрөт тиркөө'),
              onPressed: _sending || _picking ? null : _pickPhoto,
              icon: _picking
                  ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: C.ink))
                  : const Ic('camera', size: 24),
            ),
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 5,
                maxLength: maxMessageText,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                style: ts(16, h: 1.35),
                decoration: InputDecoration(
                  hintText: t('Сообщение', 'Билдирүү'),
                  hintStyle: ts(16, color: C.muted),
                  counterText: '',
                  filled: true,
                  fillColor: C.paper,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: const SmoothInputBorder(radius: 20, borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Semantics(
              button: true,
              label: t('Отправить', 'Жөнөтүү'),
              child: GestureDetector(
                onTap: _sending || _input.text.trim().isEmpty ? null : () => _send(),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _input.text.trim().isEmpty ? C.line : C.brand,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: _sending
                        ? SizedBox(
                            width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: C.pure))
                        : Ic('arrowUp', size: 22, color: _input.text.trim().isEmpty ? C.muted : C.pure),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine, required this.onPhoto, this.onReport});

  final ChatMessage message;
  final bool mine;
  final void Function(WorkPhoto) onPhoto;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final fg = mine ? C.pure : C.ink;
    final photo = m.photo;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onReport,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: EdgeInsets.all(photo != null && m.text.isEmpty ? 4 : 10),
          decoration: ShapeDecoration(
            color: mine ? C.brand : C.white,
            shape: RoundedSuperellipseBorder(
              side: mine ? BorderSide.none : BorderSide(color: C.line),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(mine ? 18 : 5),
                bottomRight: Radius.circular(mine ? 5 : 18),
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (photo != null)
                GestureDetector(
                  onTap: () => onPhoto(photo),
                  child: ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(width: 220, height: 220, child: WorkPhotoThumb(photo: photo, icon: 'camera')),
                  ),
                ),
              if (m.text.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  child: Padding(
                    padding: EdgeInsets.only(top: photo != null ? 6 : 0),
                    child: Text(m.text, style: ts(15.5, h: 1.35, color: fg)),
                  ),
                ),
              Padding(
                padding: EdgeInsets.only(top: 3, right: photo != null && m.text.isEmpty ? 6 : 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(formatClock(m.createdAt),
                        style: ts(11, color: mine ? C.pure.withValues(alpha: 0.7) : C.muted)),
                    if (mine) ...[
                      const SizedBox(width: 4),
                      Semantics(
                        label: m.readAt != null ? t('Прочитано', 'Окулду') : t('Доставлено', 'Жеткирилди'),
                        child: Text(m.readAt != null ? '✓✓' : '✓',
                            style: ts(11, w: 700, color: C.pure.withValues(alpha: m.readAt != null ? 1 : 0.7))),
                      ),
                    ],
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
