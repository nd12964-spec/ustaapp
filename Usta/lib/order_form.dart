// Создание и правка заказа за 3 шага: что сделать → где и за сколько → проверка и публикация.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_screens.dart';
import 'backend.dart';
import 'catalog_screen.dart';
import 'geo.dart';
import 'icons.dart';
import 'l10n.dart';
import 'kg_map.dart';
import 'models.dart';
import 'mascot.dart';
import 'my_place.dart';
import 'order_logic.dart';
import 'order_screen.dart';
import 'photos.dart';
import 'place_picker.dart';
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
      ..showSnackBar(SnackBar(content: Text(t('Заказ изменён', 'Буйрутма өзгөртүлдү'), style: ts(14, color: C.onInk))));
    return;
  }
  nav.push(MaterialPageRoute<void>(builder: (_) => OrderScreen(orderId: saved.id, justPublished: true)));
}

List<String> get _stepTitles => [
      t('Что нужно сделать', 'Эмне кылуу керек'),
      t('Где и за сколько', 'Кайда жана канчага'),
      t('Проверьте заказ', 'Буйрутманы текшериңиз')
    ];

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
          categoryId:
              widget.categoryId ?? (widget.target?.categoryIds.length == 1 ? widget.target!.categoryIds.first : null),
          // Город из шапки главной, если человек его выбирал.
          districtId: myPlace.chosen ? myPlace.place.id : null,
        );

  /// Точка на карте. Хранится отдельно от заказа и отправляется после сохранения.
  GeoPoint? _point;
  bool _pointTouched = false;

  @override
  void initState() {
    super.initState();
    final id = widget.edit?.id;
    if (id != null) {
      orderRepo.point(id).then((p) {
        if (mounted && !_pointTouched) setState(() => _point = p);
      }, onError: (_) {});
    }
  }

  Future<void> _editPoint() async {
    final city = _d.districtId == null ? null : placeById(_d.districtId!);
    final r = await pickPoint(context, initial: _point, city: city);
    if (r == null || !mounted) return;
    setState(() {
      _point = r.point;
      _pointTouched = true;
      // Город не выбран — берём ближайший к точке.
      final p = r.point;
      if (_d.districtId == null && p != null) _d.districtId = nearestPlace(p.lat, p.lng)?.id;
      _errors = const [];
    });
  }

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
      _desc.text.trim() != (widget.edit?.description ?? widget.text).trim() || _photos.hasChanges || _step > 0;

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
    final ok = await ensureSignedIn(context,
        reason: t('Чтобы опубликовать заказ, войдите по номеру телефона.',
            'Буйрутма жарыялоо үчүн телефон номериңиз менен кириңиз.'));
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final order = await orderRepo.save(_d);
      // Если фото не дойдут, повтор поправит этот же заказ, а не создаст второй.
      _d.id = order.id;
      if (_pointTouched) {
        await orderRepo.setPoint(order.id, _point);
        _pointTouched = false;
      }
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
      if (mounted)
        setState(() => _progress =
            t('Отправляем фото, осталось ${_photos.pending}', 'Сүрөттөр жөнөтүлүүдө, калды: ${_photos.pending}'));
    }

    progress();
    mascot.working();
    try {
      await _photos.sync(
        add: (p, after) => orderRepo.addPhoto(orderId, p, after: after),
        remove: orderRepo.removePhoto,
        onProgress: progress,
      );
    } on BackendFailure catch (e) {
      throw BackendFailure(
        _isEdit
            ? t('Заказ сохранён, но не все фото дошли. ${e.message}',
                'Буйрутма сакталды, бирок бардык сүрөттөр жеткен жок. ${e.message}')
            : t('Заказ опубликован, но не все фото дошли. ${e.message}',
                'Буйрутма жарыяланды, бирок бардык сүрөттөр жеткен жок. ${e.message}'),
      );
    } finally {
      mascot.done();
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
        title: Text(
            _isEdit
                ? t('Не сохранять изменения?', 'Өзгөртүүлөр сакталбасынбы?')
                : t('Выйти без публикации?', 'Жарыялабай чыгасызбы?'),
            style: ts(20, w: 700)),
        content:
            Text(t('Всё, что вы написали, пропадёт.', 'Жазгандарыңыздын баары өчүп калат.'), style: ts(15, h: 1.4)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: Text(t('Остаться', 'Калуу'), style: ts(15, w: 600))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Выйти', 'Чыгуу'), style: ts(15, w: 600, color: C.red)),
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
        title: _isEdit ? t('Изменить заказ', 'Буйрутманы өзгөртүү') : _stepTitles[_step],
        trailing: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Text(t('${_step + 1} из 3', '${_step + 1} / 3'), style: ts(14, w: 600, color: C.muted)),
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
                  SecondaryButton(label: t('Назад', 'Артка'), onTap: _busy ? null : () => _go(_step - 1)),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: PrimaryButton(
                    label: !last
                        ? t('Дальше', 'Кийинки')
                        : _d.id != null && !_isEdit
                            ? t('Повторить', 'Кайталоо')
                            : _isEdit
                                ? t('Сохранить', 'Сактоо')
                                : t('Опубликовать', 'Жарыялоо'),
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
                      Text(t('Не удалось загрузить категории', 'Категориялар жүктөлгөн жок'),
                          style: ts(16, w: 600), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      SecondaryButton(
                        label: t('Повторить', 'Кайталоо'),
                        onTap: () => setState(() {
                          _data = cachedCatalog();
                        }),
                      ),
                    ],
                  ),
                ),
              );
            }
            if (data == null) return Center(child: CircularProgressIndicator(color: C.ink));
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
                ? t('Заказ увидит только этот мастер: ${target.displayName}',
                    'Буйрутманы ушул уста гана көрөт: ${target.displayName}')
                : t('Прямой заказ: его видит только выбранный мастер.', 'Түз буйрутма: аны тандалган уста гана көрөт.'),
          ),
        ),
      FormBlock(
        title: t('Опишите задачу', 'Тапшырманы жазыңыз'),
        subtitle: t('Что сломалось или что построить, размеры, когда удобно. Адрес не пишите',
            'Эмне бузулду же эмне куруу керек, өлчөмдөрү, качан ыңгайлуу. Даректи жазбаңыз'),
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
          decoration: inputDecoration(
              hint: t('Например: течёт смеситель на кухне, нужно заменить. Смеситель куплю сам',
                  'Мисалы: ашканада кран агып жатат, алмаштыруу керек. Кранды өзүм сатып алам')),
        ),
      ),
      FormBlock(
        title: t('Фото', 'Сүрөт'),
        subtitle: t('По желанию, до $maxOrderPhotos. Их увидят только мастера. Не снимайте документы и людей',
            'Каалосоңуз, $maxOrderPhotos сүрөткө чейин. Аларды усталар гана көрөт. Документтерди жана адамдарды тартпаңыз'),
        child: PhotoDraftField(
          draft: _photos,
          enabled: !_busy,
          onPicking: (v) => setState(() => _picking = v),
        ),
      ),
      FormBlock(
        title: t('Категория', 'Категория'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final g in data.groups) ...[
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(g.name, style: ts(14, w: 600, color: C.muted)),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in data.categories.where((c) => c.groupId == g.id))
                    PickChip(
                      label: c.name,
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
                  style: ts(14, w: 600, color: _d.budgetKind == k ? C.onInk : C.ink),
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
        title: t('Город или село', 'Шаар же айыл'),
        subtitle: t('Заказ увидят мастера, которые сюда выезжают. Точный адрес не публикуется',
            'Буйрутманы бул жерге бара турган усталар көрөт. Так дарек жарыяланбайт'),
        child: Builder(builder: (context) {
          final place = _d.districtId == null ? null : placeById(_d.districtId!);
          final tile = Tap(
            color: C.white,
            border: Border.all(color: place == null ? C.line : C.brand, width: place == null ? 1 : 1.5),
            radius: 16,
            minHeight: 58,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            semanticLabel: t('Город или село', 'Шаар же айыл'),
            onTap: () async {
              final picked = await pickPlace(context, current: _d.districtId);
              if (picked != null && mounted) {
                setState(() {
                  _d.districtId = picked;
                  _errors = const [];
                });
              }
            },
            child: Row(
              children: [
                Ic('pin', size: 20, color: place == null ? C.muted : C.brand),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    place == null ? t('Выбрать', 'Тандоо') : placeFullName(place),
                    style: ts(15.5, w: place == null ? 400 : 600, color: place == null ? C.muted : C.ink),
                  ),
                ),
                Ic('chevRight', size: 20, color: C.muted),
              ],
            ),
          );
          if (place == null || place.lat == null) return tile;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              tile,
              const SizedBox(height: 10),
              KgMap(
                key: ValueKey(place.id),
                height: 150,
                interactive: false,
                bounds: boundsOf([place]),
                stateOf: (p) => p.id == place.id ? MarkState.selected : MarkState.none,
              ),
            ],
          );
        }),
      ),
      FormBlock(
        title: t('Точка на карте', 'Картадагы чекит'),
        subtitle: t('По желанию. Точку увидит только мастер, которого вы выберете, — как и ваш номер',
            'Каалооңуз боюнча. Чекитти сиз тандаган уста гана көрөт — номериңиз сыяктуу эле'),
        child: _point == null
            ? SecondaryButton(label: t('Указать на карте', 'Картадан көрсөтүү'), icon: 'pin', onTap: _editPoint)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PointMap(point: _point!, height: 150, showOpen: false),
                  const SizedBox(height: 10),
                  SecondaryButton(label: t('Изменить точку', 'Чекитти өзгөртүү'), icon: 'edit', onTap: _editPoint),
                ],
              ),
      ),
      FormBlock(
        title: t('Бюджет', 'Бюджет'),
        subtitle: t('Если не знаете, сколько стоит, выберите «Предложите цену»',
            'Канча турарын билбесеңиз, «Баа сунуштаңыз» дегенди тандаңыз'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                kind(BudgetKind.offer, t('Предложите цену', 'Баа сунуштаңыз')),
                const SizedBox(width: 8),
                kind(BudgetKind.fixed, t('Точная сумма', 'Так сумма')),
                const SizedBox(width: 8),
                kind(BudgetKind.range, t('От и до', 'Аралык')),
              ],
            ),
            if (_d.budgetKind == BudgetKind.fixed) ...[
              const SizedBox(height: 12),
              amount(_min, t('Сумма, сом', 'Сумма, сом')),
            ],
            if (_d.budgetKind == BudgetKind.range) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: amount(_min, t('От, сом', 'Эң аз, сом'))),
                  const SizedBox(width: 10),
                  Expanded(child: amount(_max, t('До, сом', 'Эң көп, сом'))),
                ],
              ),
            ],
          ],
        ),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _d.isUrgent,
        activeThumbColor: C.pure,
        activeTrackColor: C.orange,
        onChanged: (v) => setState(() => _d.isUrgent = v),
        title: Text(t('Срочно', 'Шашылыш'), style: ts(16, w: 600)),
        subtitle: Text(
            t('Нужно сегодня или завтра. Мастера увидят пометку', 'Бүгүн же эртең керек. Усталар белгини көрүшөт'),
            style: ts(13.5, color: C.muted)),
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
        decoration: smoothDecoration(radius: cardRadius, color: C.glass, border: glassBorder, shadows: softShadow),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Ic(c?.icon ?? 'tool', size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(c?.name ?? '', style: ts(15, w: 600))),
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
                  itemBuilder: (_, i) => ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(width: 64, child: WorkPhotoThumb(photo: _photos.photos[i], icon: 'camera')),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            const DashedDivider(),
            const SizedBox(height: 12),
            _Row(label: t('Где', 'Кайда'), value: district == null ? '' : placeFullName(district)),
            _Row(
              label: t('Точка', 'Чекит'),
              value: _point == null ? t('не указана', 'көрсөтүлгөн жок') : t('указана на карте', 'картада көрсөтүлдү'),
            ),
            _Row(label: t('Бюджет', 'Бюджет'), value: formatBudget(_d.budget)),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          SecondaryButton(label: t('Изменить текст', 'Текстти өзгөртүү'), onTap: _busy ? null : () => _go(0)),
          const SizedBox(width: 8),
          Expanded(
              child:
                  SecondaryButton(label: t('Место и бюджет', 'Жер жана бюджет'), onTap: _busy ? null : () => _go(1))),
        ],
      ),
      const SizedBox(height: 20),
      _Note(
        icon: 'shield',
        text: t('Ваш номер мастера не увидят. Он откроется только тому, кого вы выберете исполнителем.',
            'Номериңизди усталар көрбөйт. Ал аткаруучу катары тандаган адамыңызга гана ачылат.'),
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
      decoration: smoothDecoration(radius: 14, color: C.inkTint),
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
