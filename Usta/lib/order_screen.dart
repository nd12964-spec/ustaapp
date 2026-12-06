// Свои заказы: блок на главной, полный список и карточка заказа.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'catalog_screen.dart';
import 'icons.dart';
import 'models.dart';
import 'order_form.dart';
import 'order_logic.dart';
import 'photos.dart';
import 'response_logic.dart';
import 'response_screens.dart';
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
      decoration: BoxDecoration(
        color: C.orangeTint,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: C.orangeBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Ic('zap', size: 13, color: Color(0xFFB54708)),
          const SizedBox(width: 4),
          Text('Срочно', style: ts(12, w: 600, color: const Color(0xFFB54708))),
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
      OrderStatus.open => ('Ждёт откликов', C.greenTint, C.greenText),
      OrderStatus.assigned => ('Мастер выбран', C.orangeTint, const Color(0xFFB54708)),
      OrderStatus.closed => ('Выполнен', C.inkTint, C.ink),
      OrderStatus.cancelled => ('Отменён', C.inkTint, C.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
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
              'Мои заказы',
              action: list.length > _shown ? 'Все' : null,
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
                        'Опишите задачу, и мастера рядом предложат цену. Это бесплатно.',
                        style: ts(14.5, h: 1.45, color: C.muted),
                      ),
                    ),
                  PrimaryButton(label: 'Создать заказ', onTap: () => openOrderForm(context)),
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
        final district = data?.district(o.districtId)?.nameRu ?? '';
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
                        c?.nameRu ?? '',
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
      title: 'Мои заказы',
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
                    child: Text('Заказов пока нет', style: ts(16, color: C.muted), textAlign: TextAlign.center),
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

  Future<void> _close(BuildContext context, Order o) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.white,
        title: Text('Работа выполнена?', style: ts(20, w: 700)),
        content: Text('Заказ закроется. Это нужно, чтобы позже вы могли оставить отзыв о мастере.',
            style: ts(15, h: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Ещё нет', style: ts(15, w: 600))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Да, закрыть', style: ts(15, w: 600))),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    try {
      await orderRepo.close(o.id);
      await refreshMyOrders();
      if (context.mounted) showSoon(context, 'Заказ закрыт. Спасибо!');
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
        title: Text('Отменить заказ?', style: ts(20, w: 700)),
        content: Text(
          o.isOpen
              ? 'Мастера перестанут его видеть. Вернуть заказ нельзя, но можно создать новый.'
              : 'Например, если не договорились с мастером. Вернуть заказ нельзя, но можно создать новый.',
          style: ts(15, h: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Не отменять', style: ts(15, w: 600))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Отменить заказ', style: ts(15, w: 600, color: const Color(0xFFC03A3A))),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    try {
      await orderRepo.cancel(o.id);
      await refreshMyOrders();
      if (context.mounted) showSoon(context, 'Заказ отменён');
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
            title: 'Заказ',
            child: Center(child: Text('Заказ не найден', style: ts(16, color: C.muted))),
          );
        }
        return PaperPage(
          title: 'Заказ',
          bottom: o.status == OrderStatus.assigned
              ? Row(
                  children: [
                    Expanded(
                      child: SecondaryButton(
                        label: 'Отменить',
                        color: const Color(0xFFC03A3A),
                        onTap: () => _cancel(context, o),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: PrimaryButton(label: 'Работа выполнена', onTap: () => _close(context, o)),
                    ),
                  ],
                )
              : o.isOpen
              ? Row(
                  children: [
                    Expanded(
                      child: SecondaryButton(
                        label: 'Изменить',
                        onTap: () {
                          setState(() => _fresh = false);
                          openOrderForm(context, edit: o);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SecondaryButton(
                        label: 'Отменить',
                        color: const Color(0xFFC03A3A),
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
    final target = o.targetExecutorId == null
        ? null
        : data?.executors.where((e) => e.id == o.targetExecutorId).firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        if (_fresh && o.isOpen)
          Container(
            margin: const EdgeInsets.only(bottom: 18),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: C.greenTint, borderRadius: BorderRadius.circular(16)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Ic('check', size: 20, color: C.greenText, stroke: 2.4),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Заказ опубликован. Он есть на главной в «Мои заказы».',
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
            label: 'Кому',
            value: target != null
                ? 'Только мастеру ${target.displayName}'
                : 'Мастеру, который сейчас не принимает заказы',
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
              decoration: BoxDecoration(color: C.inkTint, borderRadius: BorderRadius.circular(12)),
              child: Center(child: Ic(c?.icon ?? 'tool', size: 22)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(c?.nameRu ?? '', style: ts(20, w: 700, ls: -0.3))),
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
                  label: 'Фото ${i + 1} из ${o.photos.length}, открыть',
                  child: GestureDetector(
                    onTap: () => openPhotos(context, o.photos, i),
                    child: ClipRRect(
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
        _Info(icon: 'pin', label: 'Район', value: data?.district(o.districtId)?.nameRu ?? ''),
        _Info(icon: 'star', label: 'Бюджет', value: formatBudget(o.budget)),
        _Info(icon: 'clock', label: 'Создан', value: formatWhen(o.createdAt, DateTime.now())),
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
        title: Text('Выбрать исполнителем?', style: ts(20, w: 700)),
        content: Text(
          '${e.displayName} станет исполнителем. Приём откликов закроется. Вы увидите номер мастера, '
          'а он — ваш. Остальные мастера узнают, что выбран другой.',
          style: ts(15, h: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Подумать', style: ts(15, w: 600))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Выбрать', style: ts(15, w: 600))),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _selecting = e.id);
    try {
      await orderRepo.select(widget.order.id, e.id);
      HapticFeedback.mediumImpact();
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
      return Text('Заказ отменён, мастера его больше не видят.', style: ts(14, h: 1.45, color: C.muted));
    }
    return FutureBuilder<(List<(OrderResponse, Executor)>, CatalogData)>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return SecondaryButton(label: 'Отклики не загрузились. Повторить', onTap: _reload);
        }
        final loaded = snap.data;
        if (loaded == null) {
          return const SizedBox(height: 80, child: Center(child: CircularProgressIndicator(color: C.ink)));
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
          child: Text(list.isEmpty ? 'Отклики' : 'Отклики · ${list.length}', style: ts(18, w: 600)),
        ),
        const SizedBox(height: 8),
        if (list.isEmpty)
          Text(
            'Откликов пока нет. Заказ видят мастера вашей категории: как только кто-то предложит цену, отклик появится здесь.',
            style: ts(14, h: 1.45, color: C.muted),
          )
        else
          Text('Сравните цены и рейтинг. Нажмите на мастера, чтобы посмотреть его анкету и фото работ.',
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
          'Ваш номер мастера не видят. Он откроется только тому, кого вы выберете исполнителем.',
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
            decoration: BoxDecoration(
              color: C.orangeTint,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: C.orangeBorder),
            ),
            child: Text(
              'Работа выполнена? Нажмите «Работа выполнена» внизу, чтобы закрыть заказ.',
              style: ts(14.5, h: 1.45, color: const Color(0xFFB54708)),
            ),
          ),
        Semantics(header: true, child: Text('Исполнитель', style: ts(18, w: 600))),
        const SizedBox(height: 10),
        if (chosen != null) ...[
          ExecutorTile(data: data, e: chosen.$2),
          const SizedBox(height: 8),
          Text('Его цена: ${formatSom(chosen.$1.price)} сом · «${chosen.$1.message}»',
              style: ts(14, h: 1.4, color: C.muted)),
          const SizedBox(height: 14),
          ContactCard(
            orderId: o.id,
            title: 'Номер мастера',
            whatsappText: 'Здравствуйте! Пишу по заказу в Usta: «${orderSnippet(o)}».',
          ),
        ] else
          Text('Мастер удалил аккаунт.', style: ts(14, color: C.muted)),
        if (closed) ...[
          const SizedBox(height: 16),
          Text(
            'Заказ закрыт. Оставить отзыв о мастере можно будет в следующем обновлении приложения.',
            style: ts(14, h: 1.45, color: C.muted),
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
      decoration: BoxDecoration(
        color: C.glass,
        borderRadius: BorderRadius.circular(cardRadius),
        border: glassBorder,
        boxShadow: softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: () => openExecutor(context, data, e),
            child: Row(
              children: [
                ClipRRect(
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
                        Text('Новый мастер, отзывов пока нет', style: ts(13, color: C.muted)),
                    ],
                  ),
                ),
                const Ic('chevRight', size: 18, color: C.muted),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text('${formatSom(r.price)} сом', style: ts(19, w: 700)),
          const SizedBox(height: 4),
          Text(r.message, style: ts(15, h: 1.45)),
          const SizedBox(height: 4),
          Text(formatWhen(r.createdAt, DateTime.now()), style: ts(12.5, color: C.muted)),
          const SizedBox(height: 12),
          PrimaryButton(label: 'Выбрать исполнителем', busy: busy, onTap: onSelect),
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
