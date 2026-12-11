// Анкета мастера: «Предложить свои услуги». Создание и редактирование.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_screens.dart';
import 'backend.dart';
import 'catalog_logic.dart';
import 'catalog_screen.dart';
import 'icons.dart';
import 'l10n.dart';
import 'kg_map.dart';
import 'models.dart';
import 'photo_logic.dart';
import 'photos.dart';
import 'place_picker.dart';
import 'profile_logic.dart';
import 'theme.dart';
import 'widgets.dart';

/// Открыть анкету мастера. Сначала попросит войти, если человек ещё не вошёл.
///
/// Навигатор и строку уведомлений берём заранее: кнопка, с которой начали, может
/// исчезнуть с экрана сразу после входа (профиль перестраивается), а продолжить надо.
Future<void> openExecutorForm(BuildContext context) async {
  final nav = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final ok = await ensureSignedIn(context,
      reason: t('Чтобы предложить свои услуги, войдите по номеру телефона.',
          'Кызматыңызды сунуштоо үчүн телефон номериңиз менен кириңиз.'));
  if (!ok || !nav.mounted) return;
  await refreshMyExecutor();
  if (!nav.mounted) return;
  final saved = await nav.push<bool>(MaterialPageRoute(builder: (_) => ExecutorFormScreen(initial: myExecutor.value)));
  if (saved == true) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
            content: Text(
                t('Анкета сохранена. Заказчики видят вас в каталоге',
                    'Анкета сакталды. Буйрутмачылар сизди каталогдон көрүшөт'),
                style: ts(14, color: C.onInk))),
      );
  }
}

const _units = ['', 'м²', 'м', 'м³', 'точка', 'шт', 'час', 'день']; // ru-only

/// Строка цены в анкете: свои поля ввода.
class _PriceRow {
  _PriceRow([PriceFrom? p])
      : title = TextEditingController(text: p?.title ?? ''),
        amount = TextEditingController(text: p == null ? '' : '${p.amountSom}'),
        unit = p?.unit ?? '';

  final TextEditingController title;
  final TextEditingController amount;
  String unit;

  bool get isBlank => title.text.trim().isEmpty && amount.text.trim().isEmpty;

  PriceFrom toPrice() => PriceFrom(title.text.trim(), int.tryParse(amount.text.trim()) ?? 0, unit);

  void dispose() {
    title.dispose();
    amount.dispose();
  }
}

class ExecutorFormScreen extends StatefulWidget {
  const ExecutorFormScreen({super.key, this.initial});

  final Executor? initial;

  @override
  State<ExecutorFormScreen> createState() => _ExecutorFormScreenState();
}

class _ExecutorFormScreenState extends State<ExecutorFormScreen> {
  late Future<CatalogData> _data = loadCatalog();
  late final ExecutorDraft _d = widget.initial == null ? ExecutorDraft() : ExecutorDraft.from(widget.initial!);
  late final _brigade = TextEditingController(text: _d.brigadeSize?.toString() ?? '');
  late final _exp = TextEditingController(text: _d.experienceYears?.toString() ?? '');
  late final _about = TextEditingController(text: _d.about);
  late final List<_PriceRow> _prices = [
    for (final p in _d.prices) _PriceRow(p),
    if (_d.prices.isEmpty) _PriceRow(),
  ];

  late final PhotoDraft _photos = PhotoDraft(widget.initial?.photos ?? const []);
  bool _picking = false;

  List<String> _errors = const [];
  String? _failure;
  String? _progress;
  bool _busy = false;

  bool get _isNew => widget.initial == null;

  /// Отправляет изменения фото. Что уже получилось, при повторе второй раз не делается.
  Future<void> _savePhotos() async {
    if (!_photos.hasChanges) return;
    void progress() {
      if (mounted)
        setState(() => _progress =
            t('Отправляем фото, осталось ${_photos.pending}', 'Сүрөттөр жөнөтүлүүдө, калды ${_photos.pending}'));
    }

    progress();
    try {
      await _photos.sync(
        add: (p, after) => executorRepo.addPhoto(p, after: after),
        remove: executorRepo.removePhoto,
        onProgress: progress,
      );
    } on BackendFailure catch (e) {
      throw BackendFailure(t('Анкета сохранена, но не все фото обновились. ${e.message}',
          'Анкета сакталды, бирок бардык сүрөттөр жаңырган жок. ${e.message}'));
    } finally {
      catalogRevision.value++;
      if (mounted) setState(() => _progress = null);
    }
  }

  @override
  void dispose() {
    _brigade.dispose();
    _exp.dispose();
    _about.dispose();
    for (final p in _prices) {
      p.dispose();
    }
    super.dispose();
  }

  void _collect() {
    _d.brigadeSize = int.tryParse(_brigade.text.trim());
    _d.experienceYears = int.tryParse(_exp.text.trim());
    _d.about = _about.text;
    _d.prices = [
      for (final p in _prices)
        if (!p.isBlank) p.toPrice()
    ];
  }

  Future<void> _save() async {
    _collect();
    final errors = validateExecutorDraft(_d);
    setState(() {
      _errors = errors;
      _failure = null;
    });
    if (errors.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      await executorRepo.saveMine(_d);
      await _savePhotos();
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop(true);
    } on BackendFailure catch (e) {
      if (mounted) setState(() => _failure = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PaperPage(
      title: _isNew ? t('Предложить свои услуги', 'Кызматыңызды сунуштаңыз') : t('Анкета мастера', 'Уста анкетасы'),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_progress ?? _failure case final t?)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _progress != null
                  ? Text(t, style: ts(14, color: C.muted), textAlign: TextAlign.center)
                  : ErrorText(t),
            ),
          PrimaryButton(
            label: _isNew ? t('Опубликовать анкету', 'Анкетаны жарыялоо') : t('Сохранить', 'Сактоо'),
            busy: _busy || _picking,
            onTap: _save,
          ),
        ],
      ),
      child: FutureBuilder<CatalogData>(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(t('Не удалось загрузить список специальностей', 'Адистиктердин тизмеси жүктөлгөн жок'),
                        style: ts(16, w: 600), textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    SecondaryButton(
                        label: t('Повторить', 'Кайталоо'),
                        onTap: () => setState(() {
                              _data = loadCatalog();
                            })),
                  ],
                ),
              ),
            );
          }
          final data = snap.data;
          if (data == null) return Center(child: CircularProgressIndicator(color: C.ink));
          return _form(data);
        },
      ),
    );
  }

  Widget _form(CatalogData data) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        if (_isNew)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Text(
              t('Заполните анкету, и вас увидят заказчики в каталоге. Вы будете получать уведомления о новых заказах по своим специальностям.',
                  'Анкетаны толтуруңуз, ошондо буйрутмачылар сизди каталогдон көрүшөт. Адистиктериңиз боюнча жаңы буйрутмалар тууралуу эскертме аласыз.'),
              style: ts(15, color: C.muted, h: 1.4),
            ),
          ),
        FormBlock(
          title: t('Кто вы', 'Сиз кимсиз'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _Option(
                      label: t('Мастер', 'Уста'),
                      hint: t('Работаю один', 'Жалгыз иштейм'),
                      icon: 'user',
                      selected: _d.kind == ExecutorKind.master,
                      onTap: () => setState(() => _d.kind = ExecutorKind.master),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Option(
                      label: t('Бригада', 'Бригада'),
                      hint: t('Нас несколько', 'Бир нечебиз'),
                      icon: 'brickwall',
                      selected: _d.kind == ExecutorKind.brigade,
                      onTap: () => setState(() => _d.kind = ExecutorKind.brigade),
                    ),
                  ),
                ],
              ),
              if (_d.kind == ExecutorKind.brigade) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _brigade,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                  style: ts(17),
                  decoration: inputDecoration(label: t('Сколько человек в бригаде', 'Бригадада канча киши')),
                ),
              ],
            ],
          ),
        ),
        FormBlock(
          title: t('Что умеете', 'Эмне кыла аласыз'),
          subtitle: t('Отметьте все подходящие. Заказы по ним будут приходить вам',
              'Туура келгендердин баарын белгилеңиз. Алар боюнча буйрутмалар келет'),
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
                        selected: _d.categoryIds.contains(c.id),
                        onTap: () => setState(() {
                          if (!_d.categoryIds.remove(c.id)) _d.categoryIds.add(c.id);
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
        FormBlock(
          title: t('Где работаете', 'Кайда иштейсиз'),
          subtitle: t('Вся страна, области или отдельные города. Заказы придут только отсюда',
              'Бүт өлкө, облустар же айрым шаарлар. Буйрутмалар ушул жерлерден гана келет'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Tap(
                color: C.white,
                border: Border.all(color: _d.area.isEmpty ? C.line : C.brand, width: _d.area.isEmpty ? 1 : 1.5),
                radius: 16,
                minHeight: 58,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                semanticLabel: t('Где работаете', 'Кайда иштейсиз'),
                onTap: () async {
                  final picked = await pickArea(context, _d.area);
                  if (picked != null && mounted) setState(() => _d.area = picked);
                },
                child: Row(
                  children: [
                    Ic('pin', size: 20, color: _d.area.isEmpty ? C.muted : C.brand),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _d.area.isEmpty
                            ? t('Выбрать области или города', 'Облустарды же шаарларды тандоо')
                            : _d.area.label(limit: 3),
                        style: ts(15.5, w: _d.area.isEmpty ? 400 : 600, color: _d.area.isEmpty ? C.muted : C.ink),
                      ),
                    ),
                    Ic('chevRight', size: 20, color: C.muted),
                  ],
                ),
              ),
              if (!_d.area.isEmpty) ...[
                const SizedBox(height: 10),
                KgMap(
                  key: ValueKey(_d.area.hashCode),
                  height: 170,
                  interactive: false,
                  bounds: boundsOf(_d.area.places),
                  stateOf: (p) => _d.area.cities.contains(p.id)
                      ? MarkState.selected
                      : _d.area.covers(p.id)
                          ? MarkState.covered
                          : MarkState.none,
                ),
              ],
            ],
          ),
        ),
        FormBlock(
          title: t('Цены «от»', 'Баалар «баштап»'),
          subtitle: t('По желанию. Заказчику проще написать, когда он видит порядок цен',
              'Каалооңуз боюнча. Баалардын деңгээлин көргөндө буйрутмачыга жазуу оңой'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < _prices.length; i++) _priceRow(i),
              if (_prices.length < maxPrices)
                Align(
                  alignment: Alignment.centerLeft,
                  child: SecondaryButton(
                    label: t('Добавить цену', 'Баа кошуу'),
                    icon: 'plus',
                    onTap: () => setState(() => _prices.add(_PriceRow())),
                  ),
                ),
            ],
          ),
        ),
        FormBlock(
          title: t('Опыт', 'Тажрыйба'),
          child: TextField(
            controller: _exp,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
            style: ts(17),
            decoration: inputDecoration(
                label: t('Сколько лет работаете (по желанию)', 'Канча жылдан бери иштейсиз (каалооңуз боюнча)')),
          ),
        ),
        FormBlock(
          title: t('О себе', 'Өзүңүз жөнүндө'),
          child: TextField(
            controller: _about,
            minLines: 3,
            maxLines: 8,
            maxLength: maxAbout,
            textCapitalization: TextCapitalization.sentences,
            style: ts(16, h: 1.4),
            decoration: inputDecoration(
                hint: t('Что делаете лучше всего, свой инструмент, гарантия на работу',
                    'Эмнени эң жакшы жасайсыз, өз шайманыңыз, иштин кепилдиги')),
          ),
        ),
        FormBlock(
          title: t('Фото работ', 'Иштердин сүрөттөрү'),
          subtitle: t('До $maxPhotos фото, их увидят все. Первое станет обложкой анкеты. ',
                  '$maxPhotos сүрөткө чейин, аларды баары көрөт. Биринчиси анкетанын мукабасы болот. ') +
              t('Снимайте работу, а не людей и не документы', 'Адамдарды же документтерди эмес, ишти тартыңыз'),
          child: PhotoDraftField(
            draft: _photos,
            enabled: !_busy,
            onPicking: (v) => setState(() => _picking = v),
          ),
        ),
        if (!_isNew)
          FormBlock(
            title: t('Видимость', 'Көрүнүү'),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _d.isActive,
              activeThumbColor: C.pure,
              activeTrackColor: C.greenMark,
              onChanged: (v) => setState(() => _d.isActive = v),
              title: Text(t('Показывать меня в каталоге', 'Мени каталогдо көрсөтүү'), style: ts(16, w: 500)),
              subtitle: Text(
                _d.isActive
                    ? t('Заказчики видят анкету, вам приходят заказы',
                        'Буйрутмачылар анкетаны көрөт, сизге буйрутмалар келет')
                    : t('Анкета скрыта, заказы не приходят', 'Анкета жашырылган, буйрутмалар келбейт'),
                style: ts(13.5, color: C.muted),
              ),
            ),
          ),
        for (final e in _errors) Padding(padding: const EdgeInsets.only(bottom: 8), child: ErrorText(e)),
      ],
    );
  }

  Widget _priceRow(int i) {
    final p = _prices[i];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      decoration: smoothDecoration(radius: 16, color: C.glass, border: glassBorder),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                TextField(
                  controller: p.title,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [LengthLimitingTextInputFormatter(80)],
                  style: ts(15),
                  decoration:
                      inputDecoration(label: t('Работа, например «Укладка плитки»', 'Иш, мисалы «Плитка төшөө»')),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: p.amount,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
                        style: ts(15),
                        decoration: inputDecoration(label: t('от, сом', 'баштап, сом')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 120,
                      child: DropdownButtonFormField<String>(
                        initialValue: _units.contains(p.unit) ? p.unit : '',
                        decoration: inputDecoration(label: t('за', 'үчүн')),
                        style: ts(15),
                        items: [
                          for (final u in _units)
                            DropdownMenuItem(value: u, child: Text(u.isEmpty ? t('работу', 'иш') : unitLabel(u))),
                        ],
                        onChanged: (v) => setState(() => p.unit = v ?? ''),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: t('Удалить цену', 'Бааны өчүрүү'),
            icon: Ic('close', size: 18, color: C.muted),
            onPressed: () => setState(() => _prices.removeAt(i).dispose()),
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option(
      {required this.label, required this.hint, required this.icon, required this.selected, required this.onTap});

  final String label;
  final String hint;
  final String icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: Tap(
        color: selected ? C.brand : C.white,
        radius: 16,
        border: Border.all(color: selected ? C.brand : C.line, width: 1.5),
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Ic(icon, size: 22, color: selected ? C.pure : C.ink),
            const SizedBox(height: 8),
            Text(label, style: ts(16, w: 600, color: selected ? C.pure : C.ink)),
            Text(hint, style: ts(13, color: selected ? C.pure.withValues(alpha: 0.75) : C.muted)),
          ],
        ),
      ),
    );
  }
}
