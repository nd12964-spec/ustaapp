// Анкета мастера: «Предложить свои услуги». Создание и редактирование.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_screens.dart';
import 'backend.dart';
import 'catalog_screen.dart';
import 'icons.dart';
import 'models.dart';
import 'photo_logic.dart';
import 'photos.dart';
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
  final ok = await ensureSignedIn(context, reason: 'Чтобы предложить свои услуги, войдите по номеру телефона.');
  if (!ok || !nav.mounted) return;
  await refreshMyExecutor();
  if (!nav.mounted) return;
  final saved = await nav.push<bool>(MaterialPageRoute(builder: (_) => ExecutorFormScreen(initial: myExecutor.value)));
  if (saved == true) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Анкета сохранена. Заказчики видят вас в каталоге', style: ts(14, color: C.white))),
      );
  }
}

const _units = ['', 'м²', 'м', 'м³', 'точка', 'шт', 'час', 'день'];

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
      if (mounted) setState(() => _progress = 'Отправляем фото, осталось ${_photos.pending}');
    }

    progress();
    try {
      await _photos.sync(
        add: (p, after) => executorRepo.addPhoto(p, after: after),
        remove: executorRepo.removePhoto,
        onProgress: progress,
      );
    } on BackendFailure catch (e) {
      throw BackendFailure('Анкета сохранена, но не все фото обновились. ${e.message}');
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
      title: _isNew ? 'Предложить свои услуги' : 'Анкета мастера',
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
            label: _isNew ? 'Опубликовать анкету' : 'Сохранить',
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
                    Text('Не удалось загрузить список специальностей',
                        style: ts(16, w: 600), textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    SecondaryButton(label: 'Повторить', onTap: () => setState(() {
                        _data = loadCatalog();
                      })),
                  ],
                ),
              ),
            );
          }
          final data = snap.data;
          if (data == null) return const Center(child: CircularProgressIndicator(color: C.ink));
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
              'Заполните анкету, и вас увидят заказчики в каталоге. Вы будете получать уведомления о новых заказах по своим специальностям.',
              style: ts(15, color: C.muted, h: 1.4),
            ),
          ),
        FormBlock(
          title: 'Кто вы',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _Option(
                      label: 'Мастер',
                      hint: 'Работаю один',
                      icon: 'user',
                      selected: _d.kind == ExecutorKind.master,
                      onTap: () => setState(() => _d.kind = ExecutorKind.master),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Option(
                      label: 'Бригада',
                      hint: 'Нас несколько',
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
                  decoration: inputDecoration(label: 'Сколько человек в бригаде'),
                ),
              ],
            ],
          ),
        ),
        FormBlock(
          title: 'Что умеете',
          subtitle: 'Отметьте все подходящие. Заказы по ним будут приходить вам',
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
          title: 'Где работаете',
          subtitle: 'Районы Бишкека и пригорода',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in data.districts)
                PickChip(
                  label: d.nameRu,
                  selected: _d.districtIds.contains(d.id),
                  onTap: () => setState(() {
                    if (!_d.districtIds.remove(d.id)) _d.districtIds.add(d.id);
                  }),
                ),
            ],
          ),
        ),
        FormBlock(
          title: 'Цены «от»',
          subtitle: 'По желанию. Заказчику проще написать, когда он видит порядок цен',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < _prices.length; i++) _priceRow(i),
              if (_prices.length < maxPrices)
                Align(
                  alignment: Alignment.centerLeft,
                  child: SecondaryButton(
                    label: 'Добавить цену',
                    icon: 'plus',
                    onTap: () => setState(() => _prices.add(_PriceRow())),
                  ),
                ),
            ],
          ),
        ),
        FormBlock(
          title: 'Опыт',
          child: TextField(
            controller: _exp,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
            style: ts(17),
            decoration: inputDecoration(label: 'Сколько лет работаете (по желанию)'),
          ),
        ),
        FormBlock(
          title: 'О себе',
          child: TextField(
            controller: _about,
            minLines: 3,
            maxLines: 8,
            maxLength: maxAbout,
            textCapitalization: TextCapitalization.sentences,
            style: ts(16, h: 1.4),
            decoration: inputDecoration(hint: 'Что делаете лучше всего, свой инструмент, гарантия на работу'),
          ),
        ),
        FormBlock(
          title: 'Фото работ',
          subtitle: 'До $maxPhotos фото, их увидят все. Первое станет обложкой анкеты. '
              'Снимайте работу, а не людей и не документы',
          child: PhotoDraftField(
            draft: _photos,
            enabled: !_busy,
            onPicking: (v) => setState(() => _picking = v),
          ),
        ),
        if (!_isNew)
          FormBlock(
            title: 'Видимость',
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _d.isActive,
              activeThumbColor: C.white,
              activeTrackColor: C.green,
              onChanged: (v) => setState(() => _d.isActive = v),
              title: Text('Показывать меня в каталоге', style: ts(16, w: 500)),
              subtitle: Text(
                _d.isActive ? 'Заказчики видят анкету, вам приходят заказы' : 'Анкета скрыта, заказы не приходят',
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
      decoration: BoxDecoration(color: C.glass, borderRadius: BorderRadius.circular(16), border: glassBorder),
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
                  decoration: inputDecoration(label: 'Работа, например «Укладка плитки»'),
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
                        decoration: inputDecoration(label: 'от, сом'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 120,
                      child: DropdownButtonFormField<String>(
                        initialValue: _units.contains(p.unit) ? p.unit : '',
                        decoration: inputDecoration(label: 'за'),
                        style: ts(15),
                        items: [
                          for (final u in _units) DropdownMenuItem(value: u, child: Text(u.isEmpty ? 'работу' : u)),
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
            tooltip: 'Удалить цену',
            icon: const Ic('close', size: 18, color: C.muted),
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
        color: selected ? C.ink : C.white,
        radius: 16,
        border: Border.all(color: selected ? C.ink : C.line, width: 1.5),
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Ic(icon, size: 22, color: selected ? C.white : C.ink),
            const SizedBox(height: 8),
            Text(label, style: ts(16, w: 600, color: selected ? C.white : C.ink)),
            Text(hint, style: ts(13, color: selected ? C.white.withValues(alpha: 0.75) : C.muted)),
          ],
        ),
      ),
    );
  }
}
