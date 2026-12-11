// Свои заказы: блок на главной, полный список и карточка заказа.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'catalog_screen.dart';
import 'geo.dart';
import 'icons.dart';
import 'l10n.dart';
import 'kg_map.dart';
import 'models.dart';
import 'order_form.dart';
import 'order_logic.dart';
import 'mascot.dart';
import 'photos.dart';
import 'response_logic.dart';
import 'response_screens.dart';
import 'review_screens.dart';
import 'theme.dart';
import 'widgets.dart';

void openOrder(BuildContext context, Order o) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OrderScreen(orderId: o.id)));
}

/// Оранжевая пометка «Срочно».
class UrgentTag extends StatelessWidget {
  const UrgentTag({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: smoothDecoration(radius: 999, color: C.orangeTint, border: Border.all(color: C.orangeBorder)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Ic('zap', size: 13, color: C.amber),
          const SizedBox(width: 4),
          Text(t('Срочно', 'Шашылыш'), style: ts(12, w: 600, color: C.amber)),
        ],
      ),
    );
  }
}

class _StatusTag extends StatelessWidget {
  const _StatusTag({required this.o});

  final Order o;

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = switch (o.status) {
      OrderStatus.open => (t('Ждёт откликов', 'Сунуш күтүүдө'), C.greenTint, C.greenText),
      OrderStatus.assigned => (t('Мастер выбран', 'Уста тандалды'), C.orangeTint, C.amber),
      OrderStatus.closed => (t('Выполнен', 'Аткарылды'), C.inkTint, C.ink),
      OrderStatus.cancelled => (t('Отменён', 'Жокко чыгарылды'), C.inkTint, C.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: smoothDecoration(radius: 999, color: bg),
      child: Text(label, style: ts(12, w: 600, color: fg)),
    );
  }
}

// ───────────── Блок на главной ─────────────

/// «Мои заказы»: кнопка «Создать заказ» и последние заказы.
class MyOrdersSection extends StatelessWidget {
  const MyOrdersSection({super.key});

  static const _shown = 3;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Order>?>(
      valueListenable: myOrders,
      builder: (context, orders, _) {
        final list = orders ?? const <Order>[];
        // Сначала открытые, потом остальные; внутри — новые сверху (так отдаёт сервер).
        final sorted = [...list.where((o) => o.isActive), ...list.where((o) => !o.isActive)];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              t('Мои заказы', 'Менин буйрутмаларым'),
              action: list.length > _shown ? t('Все', 'Баары') : null,
              onAction: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const MyOrdersScreen()),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        t('Опишите задачу, и мастера рядом предложат цену. Это бесплатно.',
                            'Тапшырманы жазыңыз, жакын жердеги усталар баа сунушташат. Бул акысыз.'),
                        style: ts(14.5, h: 1.45, color: C.muted),
                      ),
                    ),
                  PrimaryButton(label: t('Создать заказ', 'Буйрутма түзүү'), onTap: () => openOrderForm(context)),
                  for (final o in sorted.take(_shown)) ...[
                    const SizedBox(height: 10),
                    OrderCard(o: o),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Карточка заказа в списке.
class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.o});

  final Order o;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<CatalogData>(
      future: cachedCatalog(),
      builder: (context, snap) {
        final data = snap.data;
        final c = data?.category(o.categoryId);
        final district = data?.district(o.districtId)?.name ?? '';
        return Opacity(
          opacity: o.isActive ? 1 : 0.65,
          child: Tap(
            color: C.glass,
            radius: cardRadius,
            border: glassBorder,
            shadow: softShadow,
            lift: true,
            padding: const EdgeInsets.all(14),
            onTap: () => openOrder(context, o),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Ic(c?.icon ?? 'tool', size: 18, color: C.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        c?.name ?? '',
                        style: ts(13, w: 600, color: C.muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (o.isUrgent && o.isOpen) ...[const UrgentTag(), const SizedBox(width: 6)],
                    _StatusTag(o: o),
                  ],
                ),
                const SizedBox(height: 8),
                Text(o.description, style: ts(15, w: 500, h: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                Text(
                  [district, formatWhen(o.createdAt, DateTime.now())].where((s) => s.isNotEmpty).join(' · '),
                  style: ts(13, color: C.muted),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(child: Text(formatBudget(o.budget), style: ts(15, w: 700))),
                    if (o.isOpen)
                      Text(
                        responsesLabel(o.responsesCount),
                        style: ts(13.5, w: 600, color: o.responsesCount > 0 ? C.greenText : C.muted),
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
}

// ───────────── Все заказы ─────────────

class MyOrdersScreen extends StatelessWidget {
  const MyOrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return PaperPage(
      title: t('Мои заказы', 'Менин буйрутмаларым'),
      child: ValueListenableBuilder<List<Order>?>(
        valueListenable: myOrders,
        builder: (context, orders, _) {
          final list = orders ?? const <Order>[];
          final sorted = [...list.where((o) => o.isActive), ...list.where((o) => !o.isActive)];
          return RefreshIndicator(
            color: C.ink,
            onRefresh: refreshMyOrders,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                if (sorted.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Text(t('Заказов пока нет', 'Азырынча буйрутма жок'),
                        style: ts(16, color: C.muted), textAlign: TextAlign.center),
                  ),
                for (final o in sorted) ...[OrderCard(o: o), const SizedBox(height: 10)],
              ],
            ),
          );
        },
      ),
    );
  }
}

// ───────────── Карточка заказа ─────────────

class OrderScreen extends StatefulWidget {
  const OrderScreen({super.key, required this.orderId, this.justPublished = false});

  final int orderId;

  /// Открыт сразу после публикации: показать, что дальше.
  final bool justPublished;

  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  /// Плашка «Заказ опубликован» видна, пока заказ не начали менять.
  late bool _fresh = widget.justPublished;

  @override
  void initState() {
    super.initState();
    if (widget.justPublished) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => mascot.react(MascotClip.happy, key: 'published-${widget.orderId}'));
    }
  }

  Future<void> _close(BuildContext context, Order o) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.white,
        title: Text(t('Работа выполнена?', 'Иш аткарылдыбы?'), style: ts(20, w: 700)),
        content: Text(
            t('Заказ закроется, и вы сможете сразу оценить мастера. Отзыв поможет другим заказчикам.',
                'Буйрутма жабылат, жана устага дароо баа бере аласыз. Пикириңиз башка буйрутмачыларга жардам берет.'),
            style: ts(15, h: 1.4)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Ещё нет', 'Азырынча жок'), style: ts(15, w: 600))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('Да, закрыть', 'Ооба, жабуу'), style: ts(15, w: 600))),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    try {
      await orderRepo.close(o.id);
      await refreshMyOrders();
      if (context.mounted) showSoon(context, t('Заказ закрыт. Спасибо!', 'Буйрутма жабылды. Рахмат!'));
    } on BackendFailure catch (e) {
      await refreshMyOrders();
      if (context.mounted) showSoon(context, e.message);
    }
  }

  Future<void> _cancel(BuildContext context, Order o) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.white,
        title: Text(t('Отменить заказ?', 'Буйрутманы жокко чыгарасызбы?'), style: ts(20, w: 700)),
        content: Text(
          o.isOpen
              ? t('Мастера перестанут его видеть. Вернуть заказ нельзя, но можно создать новый.',
                  'Усталар аны көрбөй калат. Буйрутманы кайтаруу мүмкүн эмес, бирок жаңысын түзсөңүз болот.')
              : t('Например, если не договорились с мастером. Вернуть заказ нельзя, но можно создать новый.',
                  'Мисалы, уста менен келише албасаңыз. Буйрутманы кайтаруу мүмкүн эмес, бирок жаңысын түзсөңүз болот.'),
          style: ts(15, h: 1.4),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Не отменять', 'Жокко чыгарбоо'), style: ts(15, w: 600))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Отменить заказ', 'Буйрутманы жокко чыгаруу'), style: ts(15, w: 600, color: C.red)),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    try {
      await orderRepo.cancel(o.id);
      await refreshMyOrders();
      if (context.mounted) showSoon(context, t('Заказ отменён', 'Буйрутма жокко чыгарылды'));
    } on BackendFailure catch (e) {
      await refreshMyOrders();
      if (context.mounted) showSoon(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Order>?>(
      valueListenable: myOrders,
      builder: (context, orders, _) {
        final o = orders?.where((o) => o.id == widget.orderId).firstOrNull;
        if (o == null) {
          return PaperPage(
            title: t('Заказ', 'Буйрутма'),
            child: Center(child: Text(t('Заказ не найден', 'Буйрутма табылган жок'), style: ts(16, color: C.muted))),
          );
        }
        return PaperPage(
          title: t('Заказ', 'Буйрутма'),
          bottom: o.status == OrderStatus.assigned
              ? Row(
                  children: [
                    Expanded(
                      child: SecondaryButton(
                        label: t('Отменить', 'Жокко чыгаруу'),
                        color: C.red,
                        onTap: () => _cancel(context, o),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child:
                          PrimaryButton(label: t('Работа выполнена', 'Иш аткарылды'), onTap: () => _close(context, o)),
                    ),
                  ],
                )
              : o.isOpen
                  ? Row(
                      children: [
                        Expanded(
                          child: SecondaryButton(
                            label: t('Изменить', 'Өзгөртүү'),
                            onTap: () {
                              setState(() => _fresh = false);
                              openOrderForm(context, edit: o);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SecondaryButton(
                            label: t('Отменить', 'Жокко чыгаруу'),
                            color: C.red,
                            onTap: () => _cancel(context, o),
                          ),
                        ),
                      ],
                    )
                  : null,
          child: FutureBuilder<CatalogData>(
            future: cachedCatalog(),
            builder: (context, snap) => _body(context, o, snap.data),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, Order o, CatalogData? data) {
    final target =
        o.targetExecutorId == null ? null : data?.executors.where((e) => e.id == o.targetExecutorId).firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        if (_fresh && o.isOpen)
          Container(
            margin: const EdgeInsets.only(bottom: 18),
            padding: const EdgeInsets.all(14),
            decoration: smoothDecoration(radius: 16, color: C.greenTint),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Ic('check', size: 20, color: C.greenText, stroke: 2.4),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    t('Заказ опубликован. Он есть на главной в «Мои заказы».',
                        'Буйрутма жарыяланды. Ал башкы беттеги «Менин буйрутмаларым» бөлүмүндө.'),
                    style: ts(14.5, h: 1.45, color: C.greenText),
                  ),
                ),
              ],
            ),
          ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _StatusTag(o: o),
          ],
        ),
        const SizedBox(height: 12),
        OrderDetails(o: o, data: data),
        if (o.isDirect)
          _Info(
            icon: 'send',
            label: t('Кому', 'Кимге'),
            value: target != null
                ? t('Только мастеру ${target.displayName}', 'Уста ${target.displayName} үчүн гана')
                : t('Мастеру, который сейчас не принимает заказы', 'Азыр буйрутма кабыл албаган устага'),
          ),
        const SizedBox(height: 22),
        _Responses(order: o),
      ],
    );
  }
}

/// Сам заказ: категория, описание, фото, район, бюджет, когда создан. Общий для заказчика и мастера.
class OrderDetails extends StatelessWidget {
  const OrderDetails({super.key, required this.o, required this.data});

  final Order o;
  final CatalogData? data;

  @override
  Widget build(BuildContext context) {
    final c = data?.category(o.categoryId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: smoothDecoration(radius: 12, color: C.inkTint),
              child: Center(child: Ic(c?.icon ?? 'tool', size: 22)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(c?.name ?? '', style: ts(20, w: 700, ls: -0.3))),
            if (o.isUrgent && o.isOpen) const UrgentTag(),
          ],
        ),
        const SizedBox(height: 14),
        Text(o.description, style: ts(16, h: 1.5)),
        if (o.photos.isNotEmpty) ...[
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < o.photos.length; i++)
                Semantics(
                  button: true,
                  label: t(
                      'Фото ${i + 1} из ${o.photos.length}, открыть', '${o.photos.length} ичинен ${i + 1}-сүрөт, ачуу'),
                  child: GestureDetector(
                    onTap: () => openPhotos(context, o.photos, i),
                    child: ClipRSuperellipse(
                      borderRadius: BorderRadius.circular(12),
                      child: WorkPhotoThumb(photo: o.photos[i], icon: 'camera'),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        const DashedDivider(),
        const SizedBox(height: 10),
        _Info(
          icon: 'pin',
          label: t('Где', 'Кайда'),
          value: placeById(o.districtId) == null ? '' : placeFullName(placeById(o.districtId)!),
        ),
        _Info(icon: 'star', label: t('Бюджет', 'Бюджет'), value: formatBudget(o.budget)),
        _Info(icon: 'clock', label: t('Создан', 'Түзүлгөн'), value: formatWhen(o.createdAt, DateTime.now())),
        // Точку сервер отдаёт только автору и выбранному мастеру; остальным блока просто нет.
        OrderPointBlock(orderId: o.id, key: ValueKey('point-${o.id}-${o.status.name}')),
      ],
    );
  }
}

/// Отклики на мой заказ, выбор исполнителя, его номер. Перечитывается, когда приходят новые отклики.
class _Responses extends StatefulWidget {
  const _Responses({required this.order});

  final Order order;

  @override
  State<_Responses> createState() => _ResponsesState();
}

class _ResponsesState extends State<_Responses> {
  late Future<(List<(OrderResponse, Executor)>, CatalogData)> _future = _load();
  String? _selecting;

  Future<(List<(OrderResponse, Executor)>, CatalogData)> _load() async {
    final r = await Future.wait([orderRepo.responses(widget.order.id), cachedCatalog()]);
    return (r[0] as List<(OrderResponse, Executor)>, r[1] as CatalogData);
  }

  void _reload() {
    if (mounted) {
      setState(() {
        _future = _load();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    responsesRevision.addListener(_reload);
  }

  @override
  void didUpdateWidget(_Responses old) {
    super.didUpdateWidget(old);
    if (old.order.status != widget.order.status || old.order.responsesCount != widget.order.responsesCount) _reload();
  }

  @override
  void dispose() {
    responsesRevision.removeListener(_reload);
    super.dispose();
  }

  Future<void> _select(Executor e) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.white,
        title: Text(t('Выбрать исполнителем?', 'Аткаруучу кылып тандайсызбы?'), style: ts(20, w: 700)),
        content: Text(
          t('${e.displayName} станет исполнителем. Приём откликов закроется. Вы увидите номер мастера, ',
                  '${e.displayName} аткаруучу болот. Сунуш кабыл алуу жабылат. Сиз устанын номерин көрөсүз, ') +
              t('а он — ваш. Остальные мастера узнают, что выбран другой.',
                  'ал да сиздикин көрөт. Калган усталар башка уста тандалганын билишет.'),
          style: ts(15, h: 1.4),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: Text(t('Подумать', 'Ойлонуу'), style: ts(15, w: 600))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(t('Выбрать', 'Тандоо'), style: ts(15, w: 600))),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _selecting = e.id);
    try {
      await orderRepo.select(widget.order.id, e.id);
      HapticFeedback.mediumImpact();
      mascot.react(MascotClip.happy);
      await refreshMyOrders();
    } on BackendFailure catch (err) {
      if (mounted) showSoon(context, err.message);
      await refreshMyOrders();
    } finally {
      if (mounted) setState(() => _selecting = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    if (o.status == OrderStatus.cancelled) {
      return Text(
          t('Заказ отменён, мастера его больше не видят.', 'Буйрутма жокко чыгарылды, усталар аны мындан ары көрбөйт.'),
          style: ts(14, h: 1.45, color: C.muted));
    }
    return FutureBuilder<(List<(OrderResponse, Executor)>, CatalogData)>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return SecondaryButton(
              label: t('Отклики не загрузились. Повторить', 'Сунуштар жүктөлгөн жок. Кайталоо'), onTap: _reload);
        }
        final loaded = snap.data;
        if (loaded == null) {
          return SizedBox(height: 80, child: Center(child: CircularProgressIndicator(color: C.ink)));
        }
        final (list, data) = loaded;
        if (o.isOpen) return _open(list, data);
        final chosen = list.where((r) => r.$2.id == o.selectedExecutorId).firstOrNull;
        return _assigned(o, chosen, data);
      },
    );
  }

  Widget _open(List<(OrderResponse, Executor)> list, CatalogData data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
              list.isEmpty ? t('Отклики', 'Сунуштар') : t('Отклики · ${list.length}', 'Сунуштар · ${list.length}'),
              style: ts(18, w: 600)),
        ),
        const SizedBox(height: 8),
        if (list.isEmpty)
          Text(
            t('Откликов пока нет. Заказ видят мастера вашей категории: как только кто-то предложит цену, отклик появится здесь.',
                'Азырынча сунуш жок. Буйрутманы сиздин категориядагы усталар көрөт: кимдир бирөө баа сунуштаганда, сунуш ушул жерде чыгат.'),
            style: ts(14, h: 1.45, color: C.muted),
          )
        else
          Text(
              t('Сравните цены и рейтинг. Нажмите на мастера, чтобы посмотреть его анкету и фото работ.',
                  'Бааларды жана рейтингди салыштырыңыз. Устанын анкетасын жана иштеринин сүрөттөрүн көрүү үчүн аны басыңыз.'),
              style: ts(13.5, h: 1.4, color: C.muted)),
        const SizedBox(height: 12),
        for (final (r, e) in list) ...[
          _ResponseCard(
            response: r,
            executor: e,
            data: data,
            busy: _selecting == e.id,
            onSelect: _selecting == null ? () => _select(e) : null,
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 4),
        Text(
          t('Ваш номер мастера не видят. Он откроется только тому, кого вы выберете исполнителем.',
              'Номериңизди усталар көрбөйт. Ал аткаруучу катары тандаган адамыңызга гана ачылат.'),
          style: ts(13, h: 1.4, color: C.muted),
        ),
      ],
    );
  }

  Widget _assigned(Order o, (OrderResponse, Executor)? chosen, CatalogData data) {
    final closed = o.status == OrderStatus.closed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (needsCloseReminder(o, DateTime.now()))
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(14),
            decoration: smoothDecoration(radius: 16, color: C.orangeTint, border: Border.all(color: C.orangeBorder)),
            child: Text(
              t('Работа выполнена? Нажмите «Работа выполнена» внизу, чтобы закрыть заказ.',
                  'Иш аткарылдыбы? Буйрутманы жабуу үчүн ылдыйдагы «Иш аткарылды» баскычын басыңыз.'),
              style: ts(14.5, h: 1.45, color: C.amber),
            ),
          ),
        Semantics(header: true, child: Text(t('Исполнитель', 'Аткаруучу'), style: ts(18, w: 600))),
        const SizedBox(height: 10),
        if (chosen != null) ...[
          ExecutorTile(data: data, e: chosen.$2),
          const SizedBox(height: 8),
          Text(
              t('Его цена: ${formatSom(chosen.$1.price)} сом · «${chosen.$1.message}»',
                  'Анын баасы: ${formatSom(chosen.$1.price)} сом · «${chosen.$1.message}»'),
              style: ts(14, h: 1.4, color: C.muted)),
          const SizedBox(height: 14),
          ContactCard(
            orderId: o.id,
            title: t('Номер мастера', 'Устанын номери'),
            whatsappText: t('Здравствуйте! Пишу по заказу в Usta: «${orderSnippet(o)}».',
                'Саламатсызбы! Usta колдонмосундагы буйрутма боюнча жазып жатам: «${orderSnippet(o)}».'),
          ),
        ] else
          Text(t('Мастер удалил аккаунт.', 'Уста аккаунтун өчүрдү.'), style: ts(14, color: C.muted)),
        if (closed && chosen != null) ...[
          const SizedBox(height: 22),
          LeaveReviewBlock(
            key: ValueKey('review-${o.review?.id}-${o.review?.reply != null}'),
            order: o,
            executorName: chosen.$2.displayName,
          ),
        ],
      ],
    );
  }
}

/// Отклик: мастер, его рейтинг и значок, цена, сообщение, кнопка «Выбрать».
class _ResponseCard extends StatelessWidget {
  const _ResponseCard({
    required this.response,
    required this.executor,
    required this.data,
    required this.busy,
    required this.onSelect,
  });

  final OrderResponse response;
  final Executor executor;
  final CatalogData data;
  final bool busy;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final e = executor, r = response;
    final rating = e.rating;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: smoothDecoration(radius: cardRadius, color: C.glass, border: glassBorder, shadows: softShadow),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: () => openExecutor(context, data, e),
            child: Row(
              children: [
                ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: WorkPhotoThumb(photo: e.photos.firstOrNull, icon: data.iconFor(e)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(e.displayName,
                                style: ts(16, w: 600), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                          if (e.isVerified) ...[const SizedBox(width: 6), const VerifiedBadge(compact: true)],
                        ],
                      ),
                      const SizedBox(height: 2),
                      if (rating != null && e.reviewsCount > 0)
                        RatingLine(rating: rating, reviews: e.reviewsCount)
                      else
                        Text(t('Новый мастер, отзывов пока нет', 'Жаңы уста, азырынча пикир жок'),
                            style: ts(13, color: C.muted)),
                    ],
                  ),
                ),
                Ic('chevRight', size: 18, color: C.muted),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(t('${formatSom(r.price)} сом', '${formatSom(r.price)} сом'), style: ts(19, w: 700)),
          const SizedBox(height: 4),
          Text(r.message, style: ts(15, h: 1.45)),
          const SizedBox(height: 4),
          Text(formatWhen(r.createdAt, DateTime.now()), style: ts(12.5, color: C.muted)),
          const SizedBox(height: 12),
          PrimaryButton(label: t('Выбрать исполнителем', 'Аткаруучу кылып тандоо'), busy: busy, onTap: onSelect),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.icon, required this.label, required this.value});

  final String icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Ic(icon, size: 18, color: C.muted),
          const SizedBox(width: 10),
          SizedBox(width: 72, child: Text(label, style: ts(14, color: C.muted))),
          Expanded(child: Text(value, style: ts(15, w: 600))),
        ],
      ),
    );
  }
}
