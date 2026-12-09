// Отклики со стороны мастера: лента заказов, заказ и отклик, «Мои отклики».
// И общий для обеих сторон блок с номером второй стороны после выбора исполнителя.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'backend.dart';
import 'catalog_screen.dart';
import 'chat_screens.dart';
import 'icons.dart';
import 'l10n.dart';
import 'models.dart';
import 'mascot.dart';
import 'order_logic.dart';
import 'order_screen.dart';
import 'photos.dart';
import 'response_logic.dart';
import 'theme.dart';
import 'widgets.dart';

void openFeed(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FeedScreen()));

void openMyResponses(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyResponsesScreen()));

void openFeedOrder(BuildContext context, Order o) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FeedOrderScreen(orderId: o.id, initial: o)));

/// Перечитывает данные, когда меняются отклики. Общая основа экранов этого файла.
mixin _Reloading<W extends StatefulWidget, T> on State<W> {
  late Future<T> future = load();

  Future<T> load();

  void reload() {
    if (mounted) {
      setState(() {
        future = load();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    responsesRevision.addListener(reload);
  }

  @override
  void dispose() {
    responsesRevision.removeListener(reload);
    super.dispose();
  }
}

// ───────────── Номер второй стороны ─────────────

/// Имя, номер и кнопки «Позвонить» и WhatsApp. Номер сервер отдаёт только двум сторонам и только после выбора.
class ContactCard extends StatefulWidget {
  const ContactCard({super.key, required this.orderId, required this.title, this.whatsappText = ''});

  final int orderId;
  final String title;

  /// Первое сообщение в WhatsApp, его можно поправить перед отправкой.
  final String whatsappText;

  @override
  State<ContactCard> createState() => _ContactCardState();
}

class _ContactCardState extends State<ContactCard> {
  late Future<Contact> _future = orderRepo.contact(widget.orderId);

  Future<void> _open(Uri uri, String fallback) async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(fallback, style: ts(14, color: C.onInk))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: smoothDecoration(radius: cardRadius, color: C.greenTint),
      child: FutureBuilder<Contact>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ErrorText(snap.error is BackendFailure
                    ? '${snap.error}'
                    : t('Не удалось получить номер', 'Номерди алуу мүмкүн болгон жок')),
                const SizedBox(height: 10),
                SecondaryButton(
                  label: t('Повторить', 'Кайталоо'),
                  onTap: () => setState(() {
                    _future = orderRepo.contact(widget.orderId);
                  }),
                ),
              ],
            );
          }
          final c = snap.data;
          if (c == null) {
            return SizedBox(height: 80, child: Center(child: CircularProgressIndicator(color: C.ink)));
          }
          final phone = formatPhone(c.phone);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: ts(13, w: 600, color: C.greenText)),
              const SizedBox(height: 6),
              Text(c.name.isEmpty ? t('Без имени', 'Аты жок') : c.name, style: ts(18, w: 700)),
              const SizedBox(height: 2),
              GestureDetector(
                onLongPress: () {
                  Clipboard.setData(ClipboardData(text: c.phone));
                  showSoon(context, t('Номер скопирован', 'Номер көчүрүлдү'));
                },
                child: Text(phone, style: ts(17, w: 500, ls: 0.3)),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: PrimaryButton(
                      label: t('Позвонить', 'Чалуу'),
                      color: C.green,
                      onTap: () => _open(callUri(c.phone),
                          t('Не получилось открыть звонок. Номер: $phone', 'Чалуу ачылган жок. Номер: $phone')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SecondaryButton(
                      label: 'WhatsApp',
                      icon: 'chat',
                      onTap: () => _open(
                        whatsappUri(c.phone, text: widget.whatsappText),
                        t('Не получилось открыть WhatsApp. Номер: $phone', 'WhatsApp ачылган жок. Номер: $phone'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SecondaryButton(
                  label: t('Написать в чате', 'Чатка жазуу'),
                  icon: 'chat',
                  onTap: () => openChat(context, widget.orderId)),
              const SizedBox(height: 10),
              Text(
                t('Договоритесь о времени, адресе и цене. Удобнее в чате: переписка останется в заказе.',
                    'Убакытты, даректи жана бааны макулдашыңыз. Чатта ыңгайлуураак: кат алышуу буйрутмада сакталат.'),
                style: ts(13, h: 1.4, color: C.greenText),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Короткая выдержка из описания заказа для первого сообщения.
String orderSnippet(Order o) {
  final t = o.description.trim().replaceAll(RegExp(r'\s+'), ' ');
  return t.length <= 60 ? t : '${t.substring(0, 57)}…';
}

// ───────────── Лента заказов ─────────────

/// Блок «Новые заказы» на главной у мастера: до трёх последних.
class FeedPreview extends StatefulWidget {
  const FeedPreview({super.key});

  @override
  State<FeedPreview> createState() => _FeedPreviewState();
}

class _FeedPreviewState extends State<FeedPreview> with _Reloading<FeedPreview, List<FeedItem>> {
  @override
  Future<List<FeedItem>> load() => responseRepo.feed();

  @override
  void initState() {
    super.initState();
    myExecutor.addListener(reload);
  }

  @override
  void dispose() {
    myExecutor.removeListener(reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<FeedItem>>(
      future: future,
      builder: (context, snap) {
        final me = myExecutor.value;
        final items = me == null ? const <FeedItem>[] : filterFeed(snap.data ?? const [], me);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(t('Новые заказы', 'Жаңы буйрутмалар'),
                action: t('Все', 'Баары'), onAction: () => openFeed(context)),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (snap.hasError)
                    SecondaryButton(label: t('Не загрузилось. Повторить', 'Жүктөлгөн жок. Кайталоо'), onTap: reload)
                  else if (snap.data == null)
                    SizedBox(height: 80, child: Center(child: CircularProgressIndicator(color: C.ink)))
                  else if (items.isEmpty)
                    Text(
                      t('Новых заказов по вашим специальностям пока нет. Как только заказчик опубликует, он появится здесь.',
                          'Адистиктериңиз боюнча жаңы буйрутмалар азырынча жок. Буйрутмачы жарыялаары менен бул жерде пайда болот.'),
                      style: ts(14.5, h: 1.45, color: C.muted),
                    )
                  else
                    for (final i in items.take(3)) ...[
                      FeedCard(item: i),
                      const SizedBox(height: 10),
                    ],
                  const SizedBox(height: 4),
                  SecondaryButton(label: t('Мои отклики', 'Менин сунуштарым'), onTap: () => openMyResponses(context)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> with _Reloading<FeedScreen, List<FeedItem>> {
  bool _myDistricts = false;
  bool _urgent = false;

  @override
  Future<List<FeedItem>> load() => responseRepo.feed();

  @override
  Widget build(BuildContext context) {
    return PaperPage(
      title: t('Заказы для вас', 'Сиз үчүн буйрутмалар'),
      trailing: TextButton(
        onPressed: () => openMyResponses(context),
        child: Text(t('Мои отклики', 'Менин сунуштарым'), style: ts(14, w: 600)),
      ),
      child: FutureBuilder<List<FeedItem>>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
                child:
                    SecondaryButton(label: t('Не загрузилось. Повторить', 'Жүктөлгөн жок. Кайталоо'), onTap: reload));
          }
          final all = snap.data;
          final me = myExecutor.value;
          if (all == null || me == null) return Center(child: CircularProgressIndicator(color: C.ink));
          final items = filterFeed(all, me, myDistricts: _myDistricts, urgentOnly: _urgent);
          return RefreshIndicator(
            color: C.ink,
            onRefresh: () async {
              reload();
              await future;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                Text(
                  t('Открытые заказы по вашим специальностям и заказы лично вам. Откликайтесь ценой и сообщением.',
                      'Адистиктериңиз боюнча ачык буйрутмалар жана сизге жеке буйрутмалар. Баа жана билдирүү менен сунуш бериңиз.'),
                  style: ts(14, h: 1.4, color: C.muted),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    PickChip(
                      label: t('В моей зоне', 'Менин аймагымда'),
                      selected: _myDistricts,
                      onTap: () => setState(() => _myDistricts = !_myDistricts),
                    ),
                    PickChip(
                      label: t('Срочные', 'Шашылыш'),
                      icon: 'zap',
                      selected: _urgent,
                      onTap: () => setState(() => _urgent = !_urgent),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Column(
                      children: [
                        Ic('briefcase', size: 40, color: C.muted),
                        const SizedBox(height: 12),
                        Text(t('Заказов пока нет', 'Азырынча буйрутма жок'), style: ts(17, w: 600)),
                        const SizedBox(height: 6),
                        Text(
                          all.isEmpty
                              ? t('Новые заказы по вашим специальностям появятся здесь',
                                  'Адистиктериңиз боюнча жаңы буйрутмалар бул жерде пайда болот')
                              : t('Уберите фильтры, чтобы увидеть все', 'Баарын көрүү үчүн фильтрлерди алып салыңыз'),
                          style: ts(14, color: C.muted),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                for (final i in items) ...[FeedCard(item: i), const SizedBox(height: 10)],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Заказ в ленте мастера.
class FeedCard extends StatelessWidget {
  const FeedCard({super.key, required this.item, this.state});

  final FeedItem item;

  /// В «Моих откликах»: что стало с откликом. В ленте — null.
  final ResponseState? state;

  @override
  Widget build(BuildContext context) {
    final o = item.order;
    final mine = item.mine;
    final st = state;
    return FutureBuilder<CatalogData>(
      future: cachedCatalog(),
      builder: (context, snap) {
        final data = snap.data;
        final c = data?.category(o.categoryId);
        final district = data?.district(o.districtId)?.name ?? '';
        return Tap(
          color: C.glass,
          radius: cardRadius,
          border: glassBorder,
          shadow: softShadow,
          lift: true,
          padding: const EdgeInsets.all(14),
          onTap: () => openFeedOrder(context, o),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Ic(c?.icon ?? 'tool', size: 18, color: C.muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(c?.name ?? '',
                        style: ts(13, w: 600, color: C.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  if (o.isDirect && st == null) ...[
                    _Tag(t('Вам лично', 'Сизге жеке'), C.inkTint, C.ink),
                    const SizedBox(width: 6)
                  ],
                  if (o.isUrgent && o.isOpen) const UrgentTag(),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(o.description,
                        style: ts(15, w: 500, h: 1.4), maxLines: 3, overflow: TextOverflow.ellipsis),
                  ),
                  if (o.photos.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    ClipRSuperellipse(
                      borderRadius: BorderRadius.circular(10),
                      child:
                          SizedBox(width: 56, height: 56, child: WorkPhotoThumb(photo: o.photos.first, icon: 'camera')),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                [district, formatWhen(o.createdAt, DateTime.now()), if (st == null) responsesLabel(o.responsesCount)]
                    .where((s) => s.isNotEmpty)
                    .join(' · '),
                style: ts(13, color: C.muted),
              ),
              const SizedBox(height: 4),
              Text(formatBudget(o.budget), style: ts(15, w: 700)),
              if (st != null) ...[
                const SizedBox(height: 8),
                _StateTag(st),
              ] else if (mine != null) ...[
                const SizedBox(height: 8),
                _Tag(t('Вы откликнулись: ${formatSom(mine.price)} сом', 'Сиздин сунуш: ${formatSom(mine.price)} сом'),
                    C.greenTint, C.greenText),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.bg, this.fg);

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: smoothDecoration(radius: 999, color: bg),
      child: Text(text, style: ts(12, w: 600, color: fg)),
    );
  }
}

class _StateTag extends StatelessWidget {
  const _StateTag(this.state);

  final ResponseState state;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (state) {
      ResponseState.chosen || ResponseState.done => (C.greenTint, C.greenText),
      ResponseState.waiting => (C.orangeTint, C.amber),
      _ => (C.inkTint, C.muted),
    };
    return _Tag(responseStateLabels[state]!, bg, fg);
  }
}

// ───────────── Заказ глазами мастера ─────────────

class FeedOrderScreen extends StatefulWidget {
  const FeedOrderScreen({super.key, required this.orderId, this.initial});

  final int orderId;

  /// Заказ, как он был в списке, чтобы сразу было что показать. Свежее состояние экран загружает сам.
  final Order? initial;

  @override
  State<FeedOrderScreen> createState() => _FeedOrderScreenState();
}

class _FeedOrderScreenState extends State<FeedOrderScreen> with _Reloading<FeedOrderScreen, FeedItem?> {
  final _price = TextEditingController();
  final _message = TextEditingController();
  bool _editing = false;
  bool _busy = false;
  List<String> _errors = const [];

  /// Свежий заказ и мой отклик: из ленты, а если заказ уже не открыт — из моих откликов.
  @override
  Future<FeedItem?> load() async {
    final id = widget.orderId;
    final results = await Future.wait([responseRepo.feed(), responseRepo.mine()]);
    final feed = results[0] as List<FeedItem>;
    final mine = results[1] as List<(OrderResponse, Order)>;
    final fromMine = mine.where((m) => m.$2.id == id).firstOrNull;
    final fromFeed = feed.where((i) => i.order.id == id).firstOrNull;
    if (fromFeed != null) return fromFeed;
    if (fromMine != null) return (order: fromMine.$2, mine: fromMine.$1);
    return null;
  }

  @override
  void dispose() {
    _price.dispose();
    _message.dispose();
    super.dispose();
  }

  void _startEdit(OrderResponse? r, Order o) {
    _price.text = r?.price.toString() ?? (o.budget.kind == BudgetKind.fixed ? '${o.budget.min}' : '');
    _message.text = r?.message ?? '';
    setState(() {
      _editing = true;
      _errors = const [];
    });
  }

  Future<void> _send(Order o) async {
    final d = ResponseDraft(orderId: o.id, price: int.tryParse(_price.text.trim()), message: _message.text);
    final errors = validateResponse(d);
    setState(() => _errors = errors);
    if (errors.isNotEmpty) {
      HapticFeedback.heavyImpact();
      return;
    }
    setState(() => _busy = true);
    try {
      await responseRepo.send(d);
      HapticFeedback.mediumImpact();
      mascot.react(MascotClip.nod);
      if (mounted) {
        setState(() => _editing = false);
        showSoon(
            context,
            t('Отклик отправлен. Заказчик увидит цену, сообщение и ваш рейтинг',
                'Сунуш жөнөтүлдү. Буйрутмачы бааны, билдирүүнү жана рейтингиңизди көрөт'));
      }
    } on BackendFailure catch (e) {
      if (mounted) setState(() => _errors = [e.message]);
      reload();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _withdraw(Order o) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.white,
        title: Text(t('Отозвать отклик?', 'Сунушту кайтарып аласызбы?'), style: ts(20, w: 700)),
        content: Text(
            t('Заказчик больше не увидит вашу цену. Откликнуться снова можно, пока заказ открыт.',
                'Буйрутмачы мындан ары бааңызды көрбөйт. Буйрутма ачык турганда кайра сунуш бере аласыз.'),
            style: ts(15, h: 1.4)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Оставить', 'Калтыруу'), style: ts(15, w: 600))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Отозвать', 'Кайтарып алуу'), style: ts(15, w: 600, color: C.red)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await responseRepo.withdraw(o.id);
      if (mounted) showSoon(context, t('Отклик отозван', 'Сунуш кайтарылып алынды'));
    } on BackendFailure catch (e) {
      if (mounted) showSoon(context, e.message);
      reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<FeedItem?>(
      future: future,
      builder: (context, snap) {
        final item = snap.data;
        final loaded = snap.connectionState == ConnectionState.done && !snap.hasError;
        final o = item?.order ?? widget.initial;
        if (o == null) {
          return PaperPage(
            title: t('Заказ', 'Буйрутма'),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: snap.hasError
                    ? SecondaryButton(label: t('Не загрузилось. Повторить', 'Жүктөлгөн жок. Кайталоо'), onTap: reload)
                    : !loaded
                        ? CircularProgressIndicator(color: C.ink)
                        : Text(
                            t('Заказ больше недоступен: заказчик выбрал исполнителя или отменил его.',
                                'Буйрутма мындан ары жеткиликсиз: буйрутмачы аткаруучуну тандады же аны жокко чыгарды.'),
                            style: ts(15, h: 1.45, color: C.muted),
                            textAlign: TextAlign.center,
                          ),
              ),
            ),
          );
        }
        final mine = item?.mine;
        final uid = auth.account?.id ?? '';
        final state = mine == null ? null : responseState(o, uid);
        final canRespond = loaded && item != null && o.isOpen;
        final showForm = canRespond && (mine == null || _editing);
        return PaperPage(
          title: t('Заказ', 'Буйрутма'),
          bottom: showForm
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final e in _errors) Padding(padding: const EdgeInsets.only(bottom: 8), child: ErrorText(e)),
                    PrimaryButton(
                      label: mine == null ? t('Откликнуться', 'Сунуш берүү') : t('Сохранить отклик', 'Сунушту сактоо'),
                      busy: _busy,
                      onTap: () => _send(o),
                    ),
                  ],
                )
              : null,
          child: FutureBuilder<CatalogData>(
            future: cachedCatalog(),
            builder: (context, cat) => ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                OrderDetails(o: o, data: cat.data),
                const SizedBox(height: 22),
                if (snap.hasError)
                  SecondaryButton(label: t('Не загрузилось. Повторить', 'Жүктөлгөн жок. Кайталоо'), onTap: reload)
                else if (!loaded)
                  SizedBox(height: 80, child: Center(child: CircularProgressIndicator(color: C.ink)))
                else if (item == null)
                  Text(
                      t('Заказ больше не принимает отклики: заказчик выбрал исполнителя или отменил его.',
                          'Буйрутма мындан ары сунуш кабыл албайт: буйрутмачы аткаруучуну тандады же аны жокко чыгарды.'),
                      style: ts(14.5, h: 1.45, color: C.muted))
                else if (state == ResponseState.chosen || state == ResponseState.done) ...[
                  _MascotOnce(clip: MascotClip.happy, keyName: 'chosen-${o.id}'),
                  Text(
                    state == ResponseState.done
                        ? t('Заказ выполнен и закрыт', 'Буйрутма аткарылып, жабылды')
                        : t('Вас выбрали исполнителем', 'Сизди аткаруучу катары тандашты'),
                    style: ts(18, w: 700),
                  ),
                  const SizedBox(height: 12),
                  ContactCard(
                    orderId: o.id,
                    title: t('Заказчик', 'Буйрутмачы'),
                    whatsappText: t('Здравствуйте! Я мастер из Usta, по вашему заказу «${orderSnippet(o)}».',
                        'Саламатсызбы! Мен Usta колдонмосундагы устамын, «${orderSnippet(o)}» буйрутмаңыз боюнча жазып жатам.'),
                  ),
                ] else if (state == ResponseState.other || state == ResponseState.cancelled) ...[
                  _MascotOnce(clip: MascotClip.sad, keyName: 'other-${o.id}'),
                  Text(
                    state == ResponseState.other
                        ? t('Заказчик выбрал другого мастера. Спасибо за отклик: заказы по вашим специальностям ждут в ленте.',
                            'Буйрутмачы башка устаны тандады. Сунушуңуз үчүн рахмат: адистиктериңиз боюнча буйрутмалар лентада күтүп турат.')
                        : t('Заказчик отменил заказ.', 'Буйрутмачы буйрутманы жокко чыгарды.'),
                    style: ts(14.5, h: 1.45, color: C.muted),
                  ),
                ] else if (showForm)
                  _form(o)
                else if (mine != null)
                  _myResponse(o, mine),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _myResponse(Order o, OrderResponse r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(t('Ваш отклик', 'Сиздин сунуш'), style: ts(18, w: 600))),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: smoothDecoration(radius: 16, color: C.glass, border: glassBorder),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('${formatSom(r.price)} сом', '${formatSom(r.price)} сом'), style: ts(18, w: 700)),
              const SizedBox(height: 6),
              Text(r.message, style: ts(15, h: 1.45)),
              const SizedBox(height: 8),
              const _StateTag(ResponseState.waiting),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: SecondaryButton(label: t('Изменить', 'Өзгөртүү'), onTap: () => _startEdit(r, o))),
            const SizedBox(width: 10),
            Expanded(
                child: SecondaryButton(label: t('Отозвать', 'Кайтарып алуу'), color: C.red, onTap: () => _withdraw(o))),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          t('Номер заказчика откроется, если он выберет вас. Ваш номер он тоже увидит только тогда.',
              'Буйрутмачынын номери ал сизди тандаганда ачылат. Ал да сиздин номериңизди ошондо гана көрөт.'),
          style: ts(13, h: 1.4, color: C.muted),
        ),
      ],
    );
  }

  Widget _form(Order o) {
    if (!_editing && _price.text.isEmpty && o.budget.kind == BudgetKind.fixed) {
      _price.text = '${o.budget.min}';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(t('Ваш отклик', 'Сиздин сунуш'), style: ts(18, w: 600))),
        const SizedBox(height: 4),
        Text(
            t('Заказчик увидит цену, сообщение, ваш рейтинг и значок «Проверенный»',
                'Буйрутмачы бааны, билдирүүнү, рейтингиңизди жана «Текшерилген» белгисин көрөт'),
            style: ts(13.5, h: 1.35, color: C.muted)),
        const SizedBox(height: 12),
        TextField(
          controller: _price,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
          onChanged: (_) => setState(() => _errors = const []),
          style: ts(17),
          decoration: inputDecoration(label: t('Ваша цена, сом', 'Сиздин баа, сом')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _message,
          minLines: 3,
          maxLines: 6,
          maxLength: maxResponseMessage,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() => _errors = const []),
          style: ts(16, h: 1.4),
          decoration: inputDecoration(
              hint: t('Например: могу завтра с утра, материал ваш, гарантия на работу',
                  'Мисалы: эртең эртең менен келе алам, материал сизден, ишке кепилдик берем')),
        ),
        if (_editing)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() {
                _editing = false;
                _errors = const [];
              }),
              child: Text(t('Не менять', 'Өзгөртпөө'), style: ts(14, w: 600, color: C.muted)),
            ),
          ),
      ],
    );
  }
}

// ───────────── Мои отклики ─────────────

class MyResponsesScreen extends StatefulWidget {
  const MyResponsesScreen({super.key});

  @override
  State<MyResponsesScreen> createState() => _MyResponsesScreenState();
}

class _MyResponsesScreenState extends State<MyResponsesScreen>
    with _Reloading<MyResponsesScreen, List<(OrderResponse, Order)>> {
  @override
  Future<List<(OrderResponse, Order)>> load() => responseRepo.mine();

  @override
  Widget build(BuildContext context) {
    final uid = auth.account?.id ?? '';
    return PaperPage(
      title: t('Мои отклики', 'Менин сунуштарым'),
      child: FutureBuilder<List<(OrderResponse, Order)>>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
                child:
                    SecondaryButton(label: t('Не загрузилось. Повторить', 'Жүктөлгөн жок. Кайталоо'), onTap: reload));
          }
          final list = snap.data;
          if (list == null) return Center(child: CircularProgressIndicator(color: C.ink));
          // Сначала где выбрали меня, потом ждущие ответа, потом остальные.
          int rank(ResponseState s) => switch (s) {
                ResponseState.chosen => 0,
                ResponseState.waiting => 1,
                ResponseState.done => 2,
                _ => 3,
              };
          final sorted = [...list]
            ..sort((a, b) => rank(responseState(a.$2, uid)).compareTo(rank(responseState(b.$2, uid))));
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              if (sorted.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    children: [
                      Ic('send', size: 40, color: C.muted),
                      const SizedBox(height: 12),
                      Text(t('Вы ещё не откликались', 'Сиз али сунуш берген жоксуз'), style: ts(17, w: 600)),
                      const SizedBox(height: 6),
                      Text(
                          t('Откройте ленту заказов и предложите свою цену',
                              'Буйрутмалар лентасын ачып, өз бааңызды сунуштаңыз'),
                          style: ts(14, color: C.muted),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      SecondaryButton(label: t('Лента заказов', 'Буйрутмалар лентасы'), onTap: () => openFeed(context)),
                    ],
                  ),
                ),
              for (final (r, o) in sorted) ...[
                FeedCard(item: (order: o, mine: r), state: responseState(o, uid)),
                const SizedBox(height: 10),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Невидимый: при первом показе один раз просит маскота отреагировать.
class _MascotOnce extends StatelessWidget {
  const _MascotOnce({required this.clip, required this.keyName});

  final MascotClip clip;
  final String keyName;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => mascot.react(clip, key: keyName));
    return const SizedBox.shrink();
  }
}
