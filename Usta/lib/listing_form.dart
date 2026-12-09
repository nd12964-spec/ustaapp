// Объявления мастера: список своих и форма. Открываются из профиля, из анкеты.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'catalog_logic.dart';
import 'catalog_screen.dart';
import 'icons.dart';
import 'l10n.dart';
import 'listing_logic.dart';
import 'models.dart';
import 'photos.dart';
import 'theme.dart';
import 'widgets.dart';

/// Открыть свои объявления. Нужна анкета мастера: без неё объявлять нечего.
Future<void> openMyListings(BuildContext context) async {
  if (myExecutor.value == null) {
    showSoon(context, t('Сначала заполните анкету мастера', 'Адегенде уста анкетасын толтуруңуз'));
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyListingsScreen()));
}

class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({super.key});

  @override
  State<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends State<MyListingsScreen> {
  late Future<(List<Listing>, CatalogData)> _future = _load();

  Future<(List<Listing>, CatalogData)> _load() async {
    final r = await Future.wait([listingRepo.mine(), cachedCatalog()]);
    return (r[0] as List<Listing>, r[1] as CatalogData);
  }

  void _reload() => setState(() {
        _future = _load();
      });

  Future<void> _open(Listing? l) async {
    final e = myExecutor.value;
    if (e == null) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ListingFormScreen(executor: e, initial: l)),
    );
    if (changed == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(List<Listing>, CatalogData)>(
      future: _future,
      builder: (context, snap) {
        final mine = snap.data?.$1;
        final full = mine != null && mine.length >= maxListings;
        return PaperPage(
          title: t('Мои объявления', 'Менин жарыяларым'),
          bottom: mine == null
              ? null
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (full)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          t('Это предел: $maxListings объявлений. Удалите ненужное, чтобы добавить новое',
                              'Чеги ушул: $maxListings жарыя. Жаңысын кошуу үчүн керексизин өчүрүңүз'),
                          style: ts(14, color: C.muted),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    PrimaryButton(
                        label: t('Добавить объявление', 'Жарыя кошуу'), onTap: full ? null : () => _open(null)),
                  ],
                ),
          child: () {
            if (snap.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(t('Не удалось загрузить объявления', 'Жарыялар жүктөлгөн жок'),
                          style: ts(16, w: 600), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      SecondaryButton(label: t('Повторить', 'Кайталоо'), onTap: _reload),
                    ],
                  ),
                ),
              );
            }
            final data = snap.data;
            if (data == null) return Center(child: CircularProgressIndicator(color: C.ink));
            return _list(data.$1, data.$2);
          }(),
        );
      },
    );
  }

  Widget _list(List<Listing> mine, CatalogData data) {
    return ValueListenableBuilder<Executor?>(
      valueListenable: myExecutor,
      builder: (context, e, _) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            t('Объявление — это отдельная услуга с ценой и фото: «Установка унитаза — от 1 500 сом». ',
                    'Жарыя — баасы жана сүрөтү бар өзүнчө кызмат: «Унитаз орнотуу — 1 500 сомдон». ') +
                t('Заказчики находят объявления в поиске и фильтрах. Где вы работаете — берётся из анкеты.',
                    'Буйрутмачылар жарыяларды издөө жана фильтрлер аркылуу табышат. Кайда иштээриңиз анкетадан алынат.'),
            style: ts(14.5, color: C.muted, h: 1.4),
          ),
          if (e != null && !e.isActive) ...[
            const SizedBox(height: 14),
            _Notice(
                text: t('Анкета скрыта, поэтому объявления сейчас никто не видит. Включите её в профиле.',
                    'Анкета жашырылган, ошондуктан жарыяларды азыр эч ким көрбөйт. Аны профилден күйгүзүңүз.')),
          ],
          const SizedBox(height: 18),
          if (mine.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Ic('briefcase', size: 40, color: C.muted),
                  const SizedBox(height: 12),
                  Text(t('Объявлений пока нет', 'Азырынча жарыя жок'), style: ts(17, w: 600)),
                  const SizedBox(height: 6),
                  Text(
                    t('Добавьте первое: то, что вы делаете чаще всего', 'Биринчисин кошуңуз: эң көп жасаган ишиңизди'),
                    style: ts(14, color: C.muted),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          for (final l in mine) ...[
            _MyListingCard(
              listing: l,
              data: data,
              missingCategory: e != null && !e.categoryIds.contains(l.categoryId),
              onTap: () => _open(l),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: smoothDecoration(radius: 14, color: C.inkTint),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Ic('info', size: 18, color: C.muted),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: ts(13.5, color: C.muted, h: 1.4))),
        ],
      ),
    );
  }
}

class _MyListingCard extends StatelessWidget {
  const _MyListingCard({
    required this.listing,
    required this.data,
    required this.missingCategory,
    required this.onTap,
  });

  final Listing listing;
  final CatalogData data;
  final bool missingCategory;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = listing;
    final (status, color) = missingCategory
        ? (t('Скрыто: специальности нет в анкете', 'Жашырылган: адистик анкетада жок'), C.red)
        : l.isActive
            ? (t('Видно в поиске', 'Издөөдө көрүнөт'), C.greenText)
            : (t('Скрыто вами', 'Сиз жашыргансыз'), C.muted);
    return Tap(
      color: C.glass,
      radius: cardRadius,
      border: glassBorder,
      shadow: softShadow,
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRSuperellipse(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 64,
              height: 64,
              child: WorkPhotoThumb(
                photo: l.photos.firstOrNull,
                icon: data.category(l.categoryId)?.icon ?? 'tool',
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.title, style: ts(15.5, w: 600), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Text(formatListingPrice(l), style: ts(14, w: 600)),
                const SizedBox(height: 4),
                Text(status, style: ts(13, w: 500, color: color)),
              ],
            ),
          ),
          Ic('chevRight', size: 18, color: C.muted),
        ],
      ),
    );
  }
}

// ───────────── Форма объявления ─────────────

class ListingFormScreen extends StatefulWidget {
  const ListingFormScreen({super.key, required this.executor, this.initial});

  final Executor executor;
  final Listing? initial;

  @override
  State<ListingFormScreen> createState() => _ListingFormScreenState();
}

class _ListingFormScreenState extends State<ListingFormScreen> {
  late Future<CatalogData> _data = cachedCatalog();
  late final ListingDraft _d = widget.initial == null
      ? ListingDraft(categoryId: widget.executor.categoryIds.length == 1 ? widget.executor.categoryIds.first : null)
      : ListingDraft.from(widget.initial!);
  late final _title = TextEditingController(text: _d.title);
  late final _desc = TextEditingController(text: _d.description);
  late final _price = TextEditingController(text: _d.priceFrom?.toString() ?? '');
  late bool _hasPrice = widget.initial == null || _d.priceFrom != null;
  late final PhotoDraft _photos = PhotoDraft(widget.initial?.photos ?? const [], max: maxListingPhotos);
  late final String _start = _snapshot();

  List<String> _errors = const [];
  String? _failure;
  String? _progress;
  bool _busy = false;
  bool _picking = false;

  bool get _isNew => widget.initial == null;

  @override
  void initState() {
    super.initState();
    _start; // Снимок до любых правок: с ним сравниваем при выходе.
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _price.dispose();
    super.dispose();
  }

  void _collect() {
    _d.title = _title.text;
    _d.description = _desc.text;
    _d.priceFrom = _hasPrice ? int.tryParse(_price.text.trim()) : null;
    if (!_hasPrice) _d.unit = '';
  }

  String _snapshot() {
    _collect();
    return _d.toJson().toString();
  }

  bool get _dirty => _snapshot() != _start || _photos.hasChanges;

  Future<void> _save() async {
    _collect();
    final errors = [
      ...validateListingDraft(_d, allowedCategories: widget.executor.categoryIds),
      if (_hasPrice && _d.priceFrom == null)
        t('Укажите цену или выберите «Договорная»', 'Бааны жазыңыз же «Келишим баа» тандаңыз'),
    ];
    setState(() {
      _errors = errors;
      _failure = null;
    });
    if (errors.isNotEmpty) {
      HapticFeedback.heavyImpact();
      return;
    }
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    try {
      final saved = await listingRepo.save(_d);
      // Если фото не дойдут, повтор поправит это же объявление, а не создаст второе.
      _d.id = saved.id;
      await _savePhotos(saved.id);
      HapticFeedback.mediumImpact();
      if (mounted) nav.pop(true);
    } on BackendFailure catch (e) {
      if (mounted) setState(() => _failure = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _savePhotos(int listingId) async {
    if (!_photos.hasChanges) return;
    void progress() {
      if (mounted)
        setState(() => _progress =
            t('Отправляем фото, осталось ${_photos.pending}', 'Сүрөттөр жөнөтүлүүдө, калды ${_photos.pending}'));
    }

    progress();
    try {
      await _photos.sync(
        add: (p, after) => listingRepo.addPhoto(listingId, p, after: after),
        remove: listingRepo.removePhoto,
        onProgress: progress,
      );
    } on BackendFailure catch (e) {
      throw BackendFailure(t('Объявление сохранено, но не все фото дошли. ${e.message}',
          'Жарыя сакталды, бирок бардык сүрөттөр жеткен жок. ${e.message}'));
    } finally {
      catalogRevision.value++;
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _delete() async {
    final l = widget.initial;
    if (l == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.white,
        title: Text(t('Удалить объявление?', 'Жарыяны өчүрөсүзбү?'), style: ts(20, w: 700)),
        content: Text(
            t('Оно пропадёт из поиска вместе с фото. Вернуть нельзя.',
                'Ал сүрөттөрү менен кошо издөөдөн жоголот. Кайтарууга болбойт.'),
            style: ts(15, h: 1.4)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Не удалять', 'Өчүрбөө'), style: ts(15, w: 600))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Удалить', 'Өчүрүү'), style: ts(15, w: 600, color: C.red)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await listingRepo.delete(l);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
            SnackBar(content: Text(t('Объявление удалено', 'Жарыя өчүрүлдү'), style: ts(14, color: C.onInk))));
      nav.pop(true);
    } on BackendFailure catch (e) {
      if (mounted) setState(() => _failure = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onBack() async {
    if (_busy) return;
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
            _isNew
                ? t('Выйти без сохранения?', 'Сактабай чыгасызбы?')
                : t('Не сохранять изменения?', 'Өзгөртүүлөрдү сактабайсызбы?'),
            style: ts(20, w: 700)),
        content: Text(t('Всё, что вы написали, пропадёт.', 'Жазгандарыңыздын баары жоголот.'), style: ts(15, h: 1.4)),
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
    if (leave == true && nav.mounted) nav.pop();
  }

  void _clearErrors() {
    if (_errors.isNotEmpty || _failure != null) {
      setState(() {
        _errors = const [];
        _failure = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: PaperPage(
        title: _isNew ? t('Новое объявление', 'Жаңы жарыя') : t('Объявление', 'Жарыя'),
        bottom: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Ошибки над кнопкой: в конце длинной формы их бы не увидели.
            for (final e in [..._errors, if (_failure case final f?) f])
              Padding(padding: const EdgeInsets.only(bottom: 8), child: ErrorText(e)),
            if (_progress case final p?)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(p, style: ts(14, color: C.muted), textAlign: TextAlign.center),
              ),
            PrimaryButton(
              label: _isNew ? t('Опубликовать', 'Жарыялоо') : t('Сохранить', 'Сактоо'),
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
                child: SecondaryButton(
                  label: t('Не загрузилось. Повторить', 'Жүктөлгөн жок. Кайталоо'),
                  onTap: () => setState(() {
                    _data = cachedCatalog();
                  }),
                ),
              );
            }
            final data = snap.data;
            if (data == null) return Center(child: CircularProgressIndicator(color: C.ink));
            return _form(data);
          },
        ),
      ),
    );
  }

  Widget _form(CatalogData data) {
    final cats = [for (final id in widget.executor.categoryIds) data.category(id)].whereType<WorkCategory>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        FormBlock(
          title: t('Специальность', 'Адистик'),
          subtitle: t('Из вашей анкеты. Нужна другая — сначала добавьте её в анкету',
              'Анкетаңыздан. Башкасы керек болсо, адегенде аны анкетага кошуңуз'),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in cats)
                PickChip(
                  label: c.name,
                  icon: c.icon,
                  selected: _d.categoryId == c.id,
                  onTap: () {
                    setState(() => _d.categoryId = c.id);
                    _clearErrors();
                  },
                ),
            ],
          ),
        ),
        FormBlock(
          title: t('Название', 'Аталышы'),
          subtitle: t('Что именно вы делаете. Его видят в поиске', 'Так эмне кыласыз. Аны издөөдө көрүшөт'),
          child: TextField(
            controller: _title,
            maxLength: maxListingTitle,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => _clearErrors(),
            style: ts(16),
            decoration: inputDecoration(
                hint: t('Например: Установка унитаза и раковины', 'Мисалы: Унитаз жана раковина орнотуу')),
          ),
        ),
        FormBlock(
          title: t('Цена', 'Баа'),
          subtitle: t(
              'Цена «от»: точную вы назовёте, когда увидите заказ', 'Баа «баштап»: тагын буйрутманы көргөндө айтасыз'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: PickChip(
                      label: t('Цена от', 'Баасы'),
                      selected: _hasPrice,
                      onTap: () {
                        setState(() => _hasPrice = true);
                        _clearErrors();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PickChip(
                      label: t('Договорная', 'Келишим баа'),
                      selected: !_hasPrice,
                      onTap: () {
                        setState(() => _hasPrice = false);
                        _clearErrors();
                      },
                    ),
                  ),
                ],
              ),
              if (_hasPrice) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _price,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
                        onChanged: (_) => _clearErrors(),
                        style: ts(16),
                        decoration: inputDecoration(label: t('от, сом', 'баштап, сом')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 130,
                      child: DropdownButtonFormField<String>(
                        initialValue: priceUnits.contains(_d.unit) ? _d.unit : '',
                        decoration: inputDecoration(label: t('за', 'үчүн')),
                        style: ts(15),
                        items: [
                          for (final u in priceUnits)
                            DropdownMenuItem(value: u, child: Text(u.isEmpty ? t('работу', 'иш') : unitLabel(u))),
                        ],
                        onChanged: (v) => setState(() => _d.unit = v ?? ''),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        FormBlock(
          title: t('Описание', 'Сүрөттөмө'),
          subtitle: t('По желанию: что входит в работу, сроки, гарантия',
              'Каалооңуз боюнча: ишке эмне кирет, мөөнөтү, кепилдик'),
          child: TextField(
            controller: _desc,
            minLines: 3,
            maxLines: 8,
            maxLength: maxListingDescription,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => _clearErrors(),
            style: ts(16, h: 1.4),
            decoration: inputDecoration(
                hint: t('Например: демонтаж старого, установка, подключение. Гарантия год',
                    'Мисалы: эскисин бузуу, орнотуу, туташтыруу. Кепилдик бир жыл')),
          ),
        ),
        FormBlock(
          title: t('Фото', 'Сүрөт'),
          subtitle: t('До $maxListingPhotos фото именно этой работы. Первое станет обложкой. ',
                  'Дал ушул иштин $maxListingPhotos сүрөтүнө чейин. Биринчиси мукаба болот. ') +
              t('Без фото покажем обложку анкеты', 'Сүрөт жок болсо, анкетанын мукабасын көрсөтөбүз'),
          child: PhotoDraftField(
            draft: _photos,
            enabled: !_busy,
            onPicking: (v) => setState(() => _picking = v),
          ),
        ),
        if (!_isNew) ...[
          FormBlock(
            title: t('Видимость', 'Көрүнүү'),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _d.isActive,
              activeThumbColor: C.pure,
              activeTrackColor: C.greenMark,
              onChanged: (v) => setState(() => _d.isActive = v),
              title: Text(t('Показывать в поиске', 'Издөөдө көрсөтүү'), style: ts(16, w: 500)),
              subtitle: Text(
                _d.isActive
                    ? t('Заказчики видят объявление', 'Буйрутмачылар жарыяны көрүшөт')
                    : t('Скрыто, но не удалено: можно включить снова',
                        'Жашырылган, бирок өчүрүлгөн эмес: кайра күйгүзсө болот'),
                style: ts(13.5, color: C.muted),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: SecondaryButton(
                label: t('Удалить объявление', 'Жарыяны өчүрүү'), color: C.red, onTap: _busy ? null : _delete),
          ),
        ],
      ],
    );
  }
}
