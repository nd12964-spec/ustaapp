// Создание и правка заказа за 3 шага: что сделать → где и за сколько → проверка и публикация.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_screens.dart';
import 'backend.dart';
import 'catalog_screen.dart';
import 'icons.dart';
import 'models.dart';
import 'order_logic.dart';
import 'order_screen.dart';
import 'photos.dart';
import 'theme.dart';
import 'widgets.dart';

/// Открыть форму. [text] — уже написанное (например, в строке ИИ), [target] — прямой заказ мастеру,
/// [edit] — правка своего открытого заказа, [categoryId] — категория, если она уже известна (из объявления).
Future<void> openOrderForm(
  BuildContext context, {
  String text = '',
  Executor? target,
  Order? edit,
  int? categoryId,
}) async {
  final nav = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final saved = await nav.push<Order>(
    MaterialPageRoute(
      builder: (_) => OrderFormScreen(text: text, target: target, edit: edit, categoryId: categoryId),
    ),
  );
  if (saved == null || !nav.mounted) return;
  if (edit != null) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Заказ изменён', style: ts(14, color: C.white))));
    return;
  }
  nav.push(MaterialPageRoute<void>(builder: (_) => OrderScreen(orderId: saved.id, justPublished: true)));
}

const _stepTitles = ['Что нужно сделать', 'Где и за сколько', 'Проверьте заказ'];

class OrderFormScreen extends StatefulWidget {
  const OrderFormScreen({super.key, this.text = '', this.target, this.edit, this.categoryId});

  final String text;
  final int? categoryId;
  final Executor? target;
  final Order? edit;

  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  late Future<CatalogData> _data = cachedCatalog();
  late final OrderDraft _d = widget.edit != null
      ? OrderDraft.from(widget.edit!)
      : OrderDraft(
          description: widget.text,
          targetExecutorId: widget.target?.id,
          // Категория из объявления, или у мастера одна специальность — сразу её и ставим.
          categoryId: widget.categoryId ??
              (widget.target?.categoryIds.length == 1 ? widget.target!.categoryIds.first : null),
        );
  late final _desc = TextEditingController(text: _d.description);
  late final _min = TextEditingController(text: _d.budgetMin?.toString() ?? '');
  late final _max = TextEditingController(text: _d.budgetMax?.toString() ?? '');
  late final PhotoDraft _photos = PhotoDraft(widget.edit?.photos ?? const [], max: maxOrderPhotos);
  final _scroll = ScrollController();

  int _step = 0;
  List<String> _errors = const [];
  String? _failure;
  String? _progress;
  bool _busy = false;
  bool _picking = false;

  bool get _isEdit => widget.edit != null;

  bool get _dirty =>
      _desc.text.trim() != (widget.edit?.description ?? widget.text).trim() ||
      _photos.hasChanges ||
      _step > 0;

  @override
  void dispose() {
    _desc.dispose();
    _min.dispose();
    _max.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _collect() {
    _d.description = _desc.text;
    _d.budgetMin = int.tryParse(_min.text.trim());
    _d.budgetMax = int.tryParse(_max.text.trim());
  }

  void _go(int step) {
    setState(() {
      _step = step;
      _errors = const [];
      _failure = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _next() {
    _collect();
    final errors = _step == 0 ? validateOrderWhat(_d) : validateOrderWhereBudget(_d);
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      HapticFeedback.heavyImpact();
      return;
    }
    FocusScope.of(context).unfocus();
    _go(_step + 1);
  }

  Future<void> _publish() async {
    _collect();
    final errors = validateOrderDraft(_d);
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      return;
    }
    final nav = Navigator.of(context);
    final ok = await ensureSignedIn(context, reason: 'Чтобы опубликовать заказ, войдите по номеру телефона.');
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final order = await orderRepo.save(_d);
      // Если фото не дойдут, повтор поправит этот же заказ, а не создаст второй.
      _d.id = order.id;
      await _savePhotos(order.id);
      await refreshMyOrders();
      HapticFeedback.mediumImpact();
      if (mounted) nav.pop(order);
    } on BackendFailure catch (e) {
      await refreshMyOrders();
      if (mounted) setState(() => _failure = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _savePhotos(int orderId) async {
    if (!_photos.hasChanges) return;
    void progress() {
      if (mounted) setState(() => _progress = 'Отправляем фото, осталось ${_photos.pending}');
    }

    progress();
    try {
      await _photos.sync(
        add: (p, after) => orderRepo.addPhoto(orderId, p, after: after),
        remove: orderRepo.removePhoto,
        onProgress: progress,
      );
    } on BackendFailure catch (e) {
      throw BackendFailure(
        '${_isEdit ? 'Заказ сохранён' : 'Заказ опубликован'}, но не все фото дошли. ${e.message}',
      );
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _onBack() async {
    if (_busy) return;
    if (_step > 0) {
      _go(_step - 1);
      return;
    }
    final nav = Navigator.of(context);
    if (!_dirty) {
      nav.pop();
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.white,
        title: Text(_isEdit ? 'Не сохранять изменения?' : 'Выйти без публикации?', style: ts(20, w: 700)),
        content: Text('Всё, что вы написали, пропадёт.', style: ts(15, h: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Остаться', style: ts(15, w: 600))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Выйти', style: ts(15, w: 600, color: const Color(0xFFC03A3A))),
          ),
        ],
      ),
    );
    if (leave == true && mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final last = _step == 2;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: PaperPage(
        title: _isEdit ? 'Изменить заказ' : _stepTitles[_step],
        trailing: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Text('${_step + 1} из 3', style: ts(14, w: 600, color: C.muted)),
        ),
        bottom: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Ошибки над кнопкой: в конце длинного списка человек бы их не увидел.
            for (final e in [..._errors, if (_failure case final f?) f])
              Padding(padding: const EdgeInsets.only(bottom: 8), child: ErrorText(e)),
            if (_progress case final p?)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(p, style: ts(14, color: C.muted), textAlign: TextAlign.center),
              ),
            Row(
              children: [
                if (_step > 0) ...[
                  SecondaryButton(label: 'Назад', onTap: _busy ? null : () => _go(_step - 1)),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: PrimaryButton(
                    label: !last
                        ? 'Дальше'
                        : _d.id != null && !_isEdit
                            ? 'Повторить'
                            : _isEdit
                                ? 'Сохранить'
                                : 'Опубликовать',
                    busy: _busy || _picking,
                    onTap: last ? _publish : _next,
                  ),
                ),
              ],
            ),
          ],
        ),
        child: FutureBuilder<CatalogData>(
          future: _data,
          builder: (context, snap) {
            final data = snap.data;
            if (snap.hasError || (data != null && data.categories.isEmpty)) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Не удалось загрузить категории', style: ts(16, w: 600), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      SecondaryButton(
                        label: 'Повторить',
                        onTap: () => setState(() {
                          _data = cachedCatalog();
                        }),
                      ),
                    ],
                  ),
                ),
              );
            }
            if (data == null) return const Center(child: CircularProgressIndicator(color: C.ink));
            return ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                ...switch (_step) {
                  0 => _what(data),
                  1 => _whereBudget(data),
                  _ => _review(data),
                },
              ],
            );
          },
        ),
      ),
    );
  }

  // ───────────── Шаг 1 ─────────────

  List<Widget> _what(CatalogData data) {
    final target = widget.target ??
        (_d.targetExecutorId == null ? null : data.executors.where((e) => e.id == _d.targetExecutorId).firstOrNull);
    return [
      if (target != null || (widget.edit?.isDirect ?? false))
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: _Note(
            icon: 'send',
            text: target != null
                ? 'Заказ увидит только этот мастер: ${target.displayName}'
                : 'Прямой заказ: его видит только выбранный мастер.',
          ),
        ),
      FormBlock(
        title: 'Опишите задачу',
        subtitle: 'Что сломалось или что построить, размеры, когда удобно. Адрес не пишите',
        child: TextField(
          controller: _desc,
          minLines: 4,
          maxLines: 10,
          maxLength: maxDescription,
          textCapitalization: TextCapitalization.sentences,
          style: ts(16, h: 1.4),
          onChanged: (_) {
            if (_errors.isNotEmpty) setState(() => _errors = const []);
          },
          decoration: inputDecoration(hint: 'Например: течёт смеситель на кухне, нужно заменить. Смеситель куплю сам'),
        ),
      ),
      FormBlock(
        title: 'Фото',
        subtitle: 'По желанию, до $maxOrderPhotos. Их увидят только мастера. Не снимайте документы и людей',
        child: PhotoDraftField(
          draft: _photos,
          enabled: !_busy,
          onPicking: (v) => setState(() => _picking = v),
        ),
      ),
      FormBlock(
        title: 'Категория',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final g in data.groups) ...[
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(g.nameRu, style: ts(14, w: 600, color: C.muted)),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in data.categories.where((c) => c.groupId == g.id))
                    PickChip(
                      label: c.nameRu,
                      icon: c.icon,
                      selected: _d.categoryId == c.id,
                      onTap: () => setState(() {
                        _d.categoryId = c.id;
                        _errors = const [];
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    ];
  }

  // ───────────── Шаг 2 ─────────────

  List<Widget> _whereBudget(CatalogData data) {
    Widget kind(BudgetKind k, String label) => Expanded(
          child: Semantics(
            selected: _d.budgetKind == k,
            child: Tap(
              color: _d.budgetKind == k ? C.ink : C.white,
              radius: 14,
              border: Border.all(color: _d.budgetKind == k ? C.ink : C.line, width: 1.5),
              minHeight: 48,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              onTap: () => setState(() {
                _d.budgetKind = k;
                _errors = const [];
              }),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: ts(14, w: 600, color: _d.budgetKind == k ? C.white : C.ink),
                ),
              ),
            ),
          ),
        );
    Widget amount(TextEditingController c, String label) => TextField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
          style: ts(17),
          onChanged: (_) {
            if (_errors.isNotEmpty) setState(() => _errors = const []);
          },
          decoration: inputDecoration(label: label),
        );
    return [
      FormBlock(
        title: 'Район',
        subtitle: 'Точный адрес не публикуется. Его вы скажете выбранному мастеру сами',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final d in data.districts)
              PickChip(
                label: d.nameRu,
                selected: _d.districtId == d.id,
                onTap: () => setState(() {
                  _d.districtId = d.id;
                  _errors = const [];
                }),
              ),
          ],
        ),
      ),
      FormBlock(
        title: 'Бюджет',
        subtitle: 'Если не знаете, сколько стоит, выберите «Предложите цену»',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                kind(BudgetKind.offer, 'Предложите цену'),
                const SizedBox(width: 8),
                kind(BudgetKind.fixed, 'Точная сумма'),
                const SizedBox(width: 8),
                kind(BudgetKind.range, 'От и до'),
              ],
            ),
            if (_d.budgetKind == BudgetKind.fixed) ...[
              const SizedBox(height: 12),
              amount(_min, 'Сумма, сом'),
            ],
            if (_d.budgetKind == BudgetKind.range) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: amount(_min, 'От, сом')),
                  const SizedBox(width: 10),
                  Expanded(child: amount(_max, 'До, сом')),
                ],
              ),
            ],
          ],
        ),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _d.isUrgent,
        activeThumbColor: C.white,
        activeTrackColor: C.orange,
        onChanged: (v) => setState(() => _d.isUrgent = v),
        title: Text('Срочно', style: ts(16, w: 600)),
        subtitle: Text('Нужно сегодня или завтра. Мастера увидят пометку', style: ts(13.5, color: C.muted)),
      ),
      const SizedBox(height: 16),
    ];
  }

  // ───────────── Шаг 3 ─────────────

  List<Widget> _review(CatalogData data) {
    final c = _d.categoryId == null ? null : data.category(_d.categoryId!);
    final district = _d.districtId == null ? null : data.district(_d.districtId!);
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: C.glass,
          borderRadius: BorderRadius.circular(cardRadius),
          border: glassBorder,
          boxShadow: softShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Ic(c?.icon ?? 'tool', size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(c?.nameRu ?? '', style: ts(15, w: 600))),
                if (_d.isUrgent) const UrgentTag(),
              ],
            ),
            const SizedBox(height: 10),
            Text(_d.description.trim(), style: ts(15, h: 1.45)),
            if (_photos.photos.isNotEmpty) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 64,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _photos.photos.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(width: 64, child: WorkPhotoThumb(photo: _photos.photos[i], icon: 'camera')),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            const DashedDivider(),
            const SizedBox(height: 12),
            _Row(label: 'Район', value: district?.nameRu ?? ''),
            _Row(label: 'Бюджет', value: formatBudget(_d.budget)),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          SecondaryButton(label: 'Изменить текст', onTap: _busy ? null : () => _go(0)),
          const SizedBox(width: 8),
          Expanded(child: SecondaryButton(label: 'Район и бюджет', onTap: _busy ? null : () => _go(1))),
        ],
      ),
      const SizedBox(height: 20),
      const _Note(
        icon: 'shield',
        text: 'Ваш номер мастера не увидят. Он откроется только тому, кого вы выберете исполнителем.',
      ),
      const SizedBox(height: 16),
    ];
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 80, child: Text(label, style: ts(14, color: C.muted))),
          Expanded(child: Text(value, style: ts(15, w: 600))),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final String icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: C.inkTint, borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Ic(icon, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: ts(14, h: 1.45))),
        ],
      ),
    );
  }
}
