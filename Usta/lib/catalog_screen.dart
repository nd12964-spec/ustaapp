// Каталог мастеров: категории, поиск, фильтры, избранное и единая карточка мастера.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'catalog_logic.dart';
import 'geo.dart';
import 'icons.dart';
import 'l10n.dart';
import 'listing_logic.dart';
import 'mascot.dart';
import 'models.dart';
import 'order_form.dart';
import 'order_logic.dart';
import 'photos.dart';
import 'place_picker.dart';
import 'review_screens.dart';
import 'theme.dart';
import 'widgets.dart';

/// Все справочники и исполнители, загруженные одним разом.
class CatalogData {
  const CatalogData(this.groups, this.categories, this.districts, this.executors, [this.listings = const []]);

  final List<CategoryGroup> groups;
  final List<WorkCategory> categories;
  final List<District> districts;
  final List<Executor> executors;
  final List<Listing> listings;

  Executor? executor(String id) => executors.where((e) => e.id == id).firstOrNull;

  /// Видимые объявления исполнителя, лучшие выше.
  List<Listing> listingsOf(Executor e) => [
        for (final h in searchListings(listings, [e], const CatalogFilter(), categories: categories)) h.listing,
      ];

  WorkCategory? category(int id) => categories.where((c) => c.id == id).firstOrNull;
  District? district(int id) => placeById(id);

  /// Где работает исполнитель: «Весь Кыргызстан», «Чуйская область, Бишкек и ещё 2».
  String districtNames(Executor e, {int? limit}) => Area.of(e).label(limit: limit);

  String categoryNames(Executor e) =>
      [for (final id in e.categoryIds) category(id)?.name].whereType<String>().join(', ');

  String iconFor(Executor e) => e.categoryIds.isEmpty ? 'user' : (category(e.categoryIds.first)?.icon ?? 'user');
}

Future<CatalogData> loadCatalog() async {
  final r = catalogRepo;
  final results = await Future.wait([r.groups(), r.categories(), r.districts(), r.executors(), r.listings()]);
  return CatalogData(
    results[0] as List<CategoryGroup>,
    results[1] as List<WorkCategory>,
    results[2] as List<District>,
    results[3] as List<Executor>,
    results[4] as List<Listing>,
  );
}

Future<CatalogData>? _cached;

/// Те же данные, но загруженные один раз на всё приложение. Сбрасывается, когда каталог меняется.
/// Нужны экранам заказов: названия категорий, районов и имя мастера.
Future<CatalogData> cachedCatalog() {
  final c = _cached;
  if (c != null) return c;
  if (!_cacheListening) {
    _cacheListening = true;
    catalogRevision.addListener(() => _cached = null);
  }
  final f = loadCatalog();
  _cached = f;
  // Ошибка не запоминается: следующий вызов попробует снова.
  f.catchError((Object _) {
    if (identical(_cached, f)) _cached = null;
    return const CatalogData([], [], [], []);
  });
  return f;
}

bool _cacheListening = false;

String _mastersCount(int n) =>
    '$n ${plural(n, t('исполнитель', 'аткаруучу'), t('исполнителя', 'аткаруучу'), t('исполнителей', 'аткаруучу'))}';

String _kindLine(Executor e) => switch (e.kind) {
      ExecutorKind.brigade => e.brigadeSize != null
          ? t('Бригада из ${e.brigadeSize}', '${e.brigadeSize} кишилик бригада')
          : t('Бригада', 'Бригада'),
      ExecutorKind.master => t('Мастер', 'Уста'),
    };

void _openList(BuildContext context, CatalogData data, CatalogFilter filter, String title) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ExecutorListScreen(data: data, initial: filter, title: title)),
  );
}

void openExecutor(BuildContext context, CatalogData data, Executor e) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ExecutorScreen(data: data, executor: e)));
}

/// Фон экранов: бумага с чертёжной сеткой.
class _Paper extends StatelessWidget {
  const _Paper({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.paper,
      body: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: GridPainter(color: C.grid))),
          SafeArea(bottom: false, child: child),
        ],
      ),
    );
  }
}

// ───────────── Вкладка «Мастера» ─────────────

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  late Future<CatalogData> _future = loadCatalog();

  @override
  void initState() {
    super.initState();
    catalogRevision.addListener(_retry);
  }

  @override
  void dispose() {
    catalogRevision.removeListener(_retry);
    super.dispose();
  }

  void _retry() => setState(() {
        _future = loadCatalog();
      });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<CatalogData>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) return _LoadError(onRetry: _retry);
        final data = snap.data;
        if (data == null) return Center(child: CircularProgressIndicator(color: C.ink));
        return _CatalogBody(data: data);
      },
    );
  }
}

/// Категории на главной: до шести, где больше всего мастеров. Остальные — по «Все».
class HomeCategories extends StatefulWidget {
  const HomeCategories({super.key});

  @override
  State<HomeCategories> createState() => _HomeCategoriesState();
}

class _HomeCategoriesState extends State<HomeCategories> {
  late Future<CatalogData> _future = loadCatalog();

  @override
  void initState() {
    super.initState();
    catalogRevision.addListener(_retry);
  }

  @override
  void dispose() {
    catalogRevision.removeListener(_retry);
    super.dispose();
  }

  void _retry() => setState(() {
        _future = loadCatalog();
      });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<CatalogData>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return SecondaryButton(label: t('Не загрузилось. Повторить', 'Жүктөлгөн жок. Кайталоо'), onTap: _retry);
        }
        final data = snap.data;
        if (data == null) {
          return SizedBox(height: _tileHeight, child: Center(child: CircularProgressIndicator(color: C.ink)));
        }
        // При равном числе мастеров — порядок из справочника.
        final order = <int, int>{};
        for (final g in data.groups) {
          for (final c in data.categories.where((c) => c.groupId == g.id)) {
            order[c.id] = order.length;
          }
        }
        final top = [...visibleCategories(data.categories, data.executors)]..sort((a, b) {
            final byCount = b.$2.compareTo(a.$2);
            return byCount != 0 ? byCount : (order[a.$1.id] ?? 0).compareTo(order[b.$1.id] ?? 0);
          });
        if (top.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(t('Мастера скоро появятся', 'Усталар жакында пайда болот'), style: ts(15, color: C.muted)),
          );
        }
        final shown = top.take(8).toList();
        return SizedBox(
          height: _tileHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: shown.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final (c, n) = shown[i];
              return _CategoryTile(
                icon: c.icon,
                title: c.name,
                count: n,
                colors: tileGradients[i % tileGradients.length],
                onTap: () => _openList(context, data, CatalogFilter(categoryId: c.id), c.name),
              );
            },
          ),
        );
      },
    );
  }
}

const double _tileHeight = 132;

/// Цвета плиток услуг: фирменный синий, акцент, бирюзовый, фиолетовый, тёмный.
/// Все достаточно тёмные, чтобы белый текст читался (APCA Lc 75+, см. test/contrast_test.dart).
const tileGradients = [
  [Color(0xFF1A73A0), Color(0xFF004E72)],
  [Color(0xFFCE4C26), Color(0xFFA93A18)],
  [Color(0xFF24866C), Color(0xFF136F56)],
  [Color(0xFF7969CC), Color(0xFF5B48D6)],
  [Color(0xFF2A5F75), Color(0xFF092634)],
];

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.icon,
    required this.title,
    required this.count,
    required this.colors,
    required this.onTap,
  });

  final String icon;
  final String title;
  final int count;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      radius: 22,
      lift: true,
      onTap: onTap,
      semanticLabel:
          '$title, $count ${plural(count, t('мастер', 'уста'), t('мастера', 'уста'), t('мастеров', 'уста'))}',
      child: Container(
        width: 112,
        height: _tileHeight,
        padding: const EdgeInsets.all(12),
        decoration: smoothDecoration(
            radius: 22, gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Ic(icon, size: 32, color: C.pure, stroke: 1.9),
            const Spacer(),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: ts(14, w: 700, h: 1.15, color: C.pure),
            ),
            const SizedBox(height: 2),
            Text(
              '$count ${plural(count, t('мастер', 'уста'), t('мастера', 'уста'), t('мастеров', 'уста'))}',
              style: ts(12.5, w: 600, color: C.pure),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _MascotThink(),
            Ic('globe', size: 40, color: C.muted),
            const SizedBox(height: 12),
            Text(t('Не удалось загрузить мастеров', 'Усталарды жүктөй алган жокпуз'),
                style: ts(17, w: 600), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(t('Проверьте интернет и попробуйте ещё раз', 'Интернетти текшерип, кайра аракет кылыңыз'),
                style: ts(14, color: C.muted), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            PrimaryButton(label: t('Повторить', 'Кайталоо'), onTap: onRetry),
          ],
        ),
      ),
    );
  }
}

class _CatalogBody extends StatelessWidget {
  const _CatalogBody({required this.data});

  final CatalogData data;

  @override
  Widget build(BuildContext context) {
    final visible = visibleCategories(data.categories, data.executors);
    final activeCount = data.executors.where((e) => e.isActive).length;
    final listingCount =
        searchListings(data.listings, data.executors, const CatalogFilter(), categories: data.categories).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 48),
      children: [
        Semantics(header: true, child: Text(t('Мастера', 'Усталар'), style: ts(26, w: 700, h: 1.2, ls: -0.5))),
        const SizedBox(height: 2),
        Text(
          [
            t('Бишкек', 'Бишкек'),
            _mastersCount(activeCount),
            if (listingCount > 0) listingsCount(listingCount),
          ].join(' · '),
          style: ts(14, color: C.muted),
        ),
        const SizedBox(height: 14),
        _SearchField(
          onSubmit: (q) => _openList(context, data, CatalogFilter(query: q), t('Поиск', 'Издөө')),
        ),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: favorites,
          builder: (context, _) {
            final n = favorites.ids.length;
            return _RowTile(
              icon: 'heart',
              title: t('Избранные', 'Тандалмалар'),
              trailing: n == 0 ? t('пока пусто', 'азырынча бош') : '$n',
              onTap: () =>
                  _openList(context, data, const CatalogFilter(favoritesOnly: true), t('Избранные', 'Тандалмалар')),
            );
          },
        ),
        const SizedBox(height: 8),
        _RowTile(
          icon: 'user',
          title: t('Все мастера и бригады', 'Бардык усталар жана бригадалар'),
          trailing: '$activeCount',
          onTap: () => _openList(context, data, const CatalogFilter(), t('Все мастера', 'Бардык усталар')),
        ),
        for (final g in data.groups) ...[
          if (visible.any((v) => v.$1.groupId == g.id)) ...[
            const SizedBox(height: 26),
            Semantics(header: true, child: Text(g.name, style: ts(20, w: 600, ls: -0.2))),
            const SizedBox(height: 10),
            for (final (c, n) in visible.where((v) => v.$1.groupId == g.id)) ...[
              _RowTile(
                icon: c.icon,
                title: c.name,
                trailing: '$n',
                onTap: () => _openList(context, data, CatalogFilter(categoryId: c.id), c.name),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ],
    );
  }
}

class _SearchField extends StatefulWidget {
  const _SearchField({required this.onSubmit, this.initial = '', this.onChanged});

  final ValueChanged<String> onSubmit;
  final ValueChanged<String>? onChanged;
  final String initial;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: smoothDecoration(radius: 16, color: C.white, border: Border.all(color: C.line)),
      child: TextField(
        controller: _c,
        textInputAction: TextInputAction.search,
        style: ts(16),
        onChanged: (v) {
          setState(() {});
          widget.onChanged?.call(v);
        },
        onSubmitted: (v) {
          if (v.trim().isNotEmpty || widget.onChanged != null) widget.onSubmit(v.trim());
        },
        decoration: InputDecoration(
          hintText: t('Например: плитка, электрик, забор', 'Мисалы: плитка, электрик, тосмо'),
          hintStyle: ts(16, color: C.muted),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
          prefixIcon: Padding(padding: EdgeInsets.all(14), child: Ic('search', size: 20, color: C.muted)),
          suffixIcon: _c.text.isEmpty
              ? null
              : IconButton(
                  tooltip: t('Очистить', 'Тазалоо'),
                  icon: Ic('close', size: 18, color: C.muted),
                  onPressed: () {
                    _c.clear();
                    setState(() {});
                    widget.onChanged?.call('');
                  },
                ),
        ),
      ),
    );
  }
}

class _RowTile extends StatelessWidget {
  const _RowTile({required this.icon, required this.title, required this.onTap, this.trailing});

  final String icon;
  final String title;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = trailing;
    return Tap(
      color: C.glass,
      radius: 18,
      border: glassBorder,
      shadow: softShadow,
      minHeight: 60,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: smoothDecoration(radius: 12, color: C.inkTint),
            child: Center(child: Ic(icon, size: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: ts(16, w: 500))),
          if (t != null) Text(t, style: ts(14, color: C.muted)),
          const SizedBox(width: 4),
          Ic('chevRight', size: 18, color: C.muted),
        ],
      ),
    );
  }
}

// ───────────── Список исполнителей ─────────────

class ExecutorListScreen extends StatefulWidget {
  const ExecutorListScreen({super.key, required this.data, required this.initial, required this.title});

  final CatalogData data;
  final CatalogFilter initial;
  final String title;

  @override
  State<ExecutorListScreen> createState() => _ExecutorListScreenState();
}

class _ExecutorListScreenState extends State<ExecutorListScreen> {
  late CatalogFilter _f = widget.initial;

  /// Что показывать: объявления или исполнителей. Избранные — это мастера, там только они.
  late bool _listings = !widget.initial.favoritesOnly && widget.data.listings.isNotEmpty;
  int? _maxPrice;
  ListingSort _sort = ListingSort.best;

  void _set(CatalogFilter f) => setState(() => _f = f);

  Future<void> _pickPrice() async {
    final options = <(String, int?)>[
      (t('Любая', 'Каалаган'), null),
      (t('до 500 сом', '500 сомго чейин'), 500),
      (t('до 1 000 сом', '1 000 сомго чейин'), 1000),
      (t('до 3 000 сом', '3 000 сомго чейин'), 3000),
      (t('до 10 000 сом', '10 000 сомго чейин'), 10000),
      (t('до 50 000 сом', '50 000 сомго чейин'), 50000),
    ];
    final picked = await _sheet(
      title: t('Цена «от»', 'Баштапкы баа'),
      subtitle:
          t('Объявления с договорной ценой в этот фильтр не попадают', 'Келишим баадагы жарыялар бул фильтрге кирбейт'),
      labels: [for (final o in options) o.$1],
      selected: options.indexWhere((o) => o.$2 == _maxPrice),
    );
    if (picked != null) setState(() => _maxPrice = options[picked].$2);
  }

  Future<void> _pickSort() async {
    const values = ListingSort.values;
    final picked = await _sheet(
      title: t('Порядок', 'Иреттөө'),
      subtitle: t('«Лучшие»: сначала проверенные, потом по рейтингу, с фото выше',
          '«Адегенде мыктылары»: алгач текшерилгендер, анан рейтинг боюнча, сүрөттүүлөр жогору'),
      labels: [for (final v in values) listingSortLabels[v]!],
      selected: values.indexOf(_sort),
    );
    if (picked != null) setState(() => _sort = values[picked]);
  }

  Future<int?> _sheet({
    required String title,
    required List<String> labels,
    required int selected,
    String? subtitle,
  }) {
    return showModalBottomSheet<int>(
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
              Text(title, style: ts(20, w: 700)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle, style: ts(14, color: C.muted, h: 1.35)),
              ],
              const SizedBox(height: 8),
              for (var i = 0; i < labels.length; i++)
                _ChoiceRow(label: labels[i], selected: i == selected, onTap: () => Navigator.pop(ctx, i)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickDistrict() async {
    final picked = await pickPlaceFilter(context, regionId: _f.regionId, placeId: _f.districtId);
    if (picked == null) return;
    _set(_f.copyWith(regionId: () => picked.regionId, districtId: () => picked.placeId));
  }

  Future<void> _pickRating() async {
    final options = <(String, double?)>[
      (t('Любой', 'Каалаган'), null),
      (t('4,0 и выше', '4,0 жана жогору'), 4.0),
      (t('4,5 и выше', '4,5 жана жогору'), 4.5)
    ];
    final picked = await showModalBottomSheet<int>(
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
              Text(t('Рейтинг', 'Рейтинг'), style: ts(20, w: 700)),
              const SizedBox(height: 4),
              Text(t('Мастера без отзывов в этот фильтр не попадают', 'Пикири жок усталар бул фильтрге кирбейт'),
                  style: ts(14, color: C.muted)),
              const SizedBox(height: 8),
              for (var i = 0; i < options.length; i++)
                _ChoiceRow(
                  label: options[i].$1,
                  selected: _f.minRating == options[i].$2,
                  onTap: () => Navigator.pop(ctx, i),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    _set(_f.copyWith(minRating: () => options[picked].$2));
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    return ListenableBuilder(
      listenable: favorites,
      builder: (context, _) {
        final list = searchExecutors(
          data.executors,
          _f,
          categories: data.categories,
          favorites: favorites.ids,
          listings: data.listings,
        );
        final hits = searchListings(
          data.listings,
          data.executors,
          _f,
          categories: data.categories,
          maxPrice: _maxPrice,
          sort: _sort,
          favorites: favorites.ids,
        );
        final showListings = _listings;
        final count = showListings ? hits.length : list.length;
        final placeChosen = _f.regionId != null || _f.districtId != null;
        final r = _f.minRating;
        final price = _maxPrice;
        return _Paper(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: t('Назад', 'Артка'),
                        icon: const Ic('chevLeft', size: 26),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: Text(widget.title,
                            style: ts(22, w: 700, ls: -0.3), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: _SearchField(
                    initial: _f.query,
                    onChanged: (q) => _set(_f.copyWith(query: q)),
                    onSubmit: (q) => _set(_f.copyWith(query: q)),
                  ),
                ),
              ),
              if (!_f.favoritesOnly)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: _Segments(
                      labels: [
                        t('Объявления · ${hits.length}', 'Жарыялар · ${hits.length}'),
                        t('Мастера · ${list.length}', 'Усталар · ${list.length}')
                      ],
                      selected: showListings ? 0 : 1,
                      onSelect: (i) => setState(() => _listings = i == 0),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 60,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                    children: [
                      if (showListings)
                        _Chip(
                          label: listingSortLabels[_sort]!,
                          icon: 'sliders',
                          active: false,
                          dropdown: true,
                          onTap: _pickSort,
                        ),
                      _Chip(
                        label: placeChosen
                            ? placeFilterLabel(regionId: _f.regionId, placeId: _f.districtId)
                            : t('Весь Кыргызстан', 'Бүт Кыргызстан'),
                        icon: 'pin',
                        active: placeChosen,
                        dropdown: true,
                        onTap: _pickDistrict,
                      ),
                      _Chip(
                        label: r == null
                            ? t('Рейтинг', 'Рейтинг')
                            : t('от ${fmtRating(r)}', '${fmtRating(r)} жана жогору'),
                        active: r != null,
                        dropdown: true,
                        onTap: _pickRating,
                      ),
                      _Chip(
                        label: t('Проверенные', 'Текшерилгендер'),
                        icon: 'shield',
                        active: _f.verifiedOnly,
                        onTap: () => _set(_f.copyWith(verifiedOnly: !_f.verifiedOnly)),
                      ),
                      if (showListings) ...[
                        _Chip(
                          label: price == null
                              ? t('Цена', 'Баа')
                              : t('до ${formatSom(price)} сом', '${formatSom(price)} сомго чейин'),
                          active: price != null,
                          dropdown: true,
                          onTap: _pickPrice,
                        ),
                      ],
                      if (_f.hasExtraFilters || (showListings && price != null))
                        _Chip(
                          label: t('Сбросить', 'Тазалоо'),
                          icon: 'close',
                          active: false,
                          onTap: () {
                            _maxPrice = null;
                            _set(CatalogFilter(
                              categoryId: _f.categoryId,
                              favoritesOnly: _f.favoritesOnly,
                              query: _f.query,
                            ));
                          },
                        ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                  child: Text(
                    count == 0
                        ? ''
                        : showListings
                            ? listingsCount(hits.length)
                            : t('${_mastersCount(list.length)} · сначала проверенные, потом по рейтингу',
                                '${_mastersCount(list.length)} · адегенде текшерилгендер, анан рейтинг боюнча'),
                    style: ts(13, color: C.muted),
                  ),
                ),
              ),
              if (count == 0)
                SliverToBoxAdapter(child: _EmptyList(favoritesOnly: _f.favoritesOnly, filter: _f))
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 48),
                  sliver: SliverList.separated(
                    itemCount: count,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) => showListings
                        ? ListingTile(data: data, listing: hits[i].listing, executor: hits[i].executor)
                        : ExecutorTile(data: data, e: list[i]),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _EmptyList extends StatelessWidget {
  const _EmptyList({required this.favoritesOnly, required this.filter});

  final bool favoritesOnly;
  final CatalogFilter filter;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 40),
      child: Column(
        children: [
          Ic(favoritesOnly ? 'heart' : 'search', size: 40, color: C.muted),
          const SizedBox(height: 12),
          Text(
            favoritesOnly
                ? t('В избранном пока никого', 'Тандалмаларда азырынча эч ким жок')
                : t('Никого не нашли', 'Эч ким табылган жок'),
            style: ts(17, w: 600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            favoritesOnly
                ? t('Нажмите на сердечко в карточке мастера, чтобы сохранить его здесь',
                    'Устаны бул жерге сактоо үчүн анын карточкасындагы жүрөкчөнү басыңыз')
                : t('Попробуйте убрать фильтры или изменить запрос. Или опишите задачу в заказе: его увидят все мастера',
                    'Фильтрлерди алып салып же сурамды өзгөртүп көрүңүз. Же ишиңизди буйрутмада жазыңыз: аны бардык усталар көрөт'),
            style: ts(14, color: C.muted, h: 1.4),
            textAlign: TextAlign.center,
          ),
          if (!favoritesOnly) ...[
            const SizedBox(height: 16),
            SecondaryButton(
              label: t('Создать заказ', 'Буйрутма түзүү'),
              onTap: () => openOrderForm(context, text: filter.query, categoryId: filter.categoryId),
            ),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.active, required this.onTap, this.icon, this.dropdown = false});

  final String label;
  final bool active;
  final VoidCallback onTap;
  final String? icon;
  final bool dropdown;

  @override
  Widget build(BuildContext context) {
    final fg = active ? C.pure : C.ink;
    final i = icon;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Tap(
        color: active ? C.brand : C.white,
        radius: 999,
        border: Border.all(color: active ? C.brand : C.line),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        onTap: onTap,
        semanticLabel: label,
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (i != null) ...[Ic(i, size: 16, color: fg), const SizedBox(width: 6)],
              Text(label, style: ts(14, w: 600, color: fg)),
              if (dropdown) ...[const SizedBox(width: 4), Ic('chevDown', size: 16, color: fg)],
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      minHeight: 48,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      onTap: onTap,
      child: Row(
        children: [
          Expanded(child: Text(label, style: ts(16, w: selected ? 600 : 400))),
          if (selected) const Ic('check', size: 20, stroke: 2.4),
        ],
      ),
    );
  }
}

// ───────────── Карточки ─────────────

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: t('Проверенный мастер', 'Текшерилген уста'),
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 9, vertical: 3),
        decoration: smoothDecoration(radius: 999, color: C.greenTint),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Ic('shield', size: 14, color: C.greenText, stroke: 2),
            if (!compact) ...[
              const SizedBox(width: 4),
              Text(t('Проверенный', 'Текшерилген'), style: ts(12, w: 600, color: C.greenText)),
            ],
          ],
        ),
      ),
    );
  }
}

class _FavButton extends StatelessWidget {
  const _FavButton({required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: favorites,
      builder: (context, _) {
        final on = favorites.contains(id);
        return IconButton(
          tooltip:
              on ? t('Убрать из избранного', 'Тандалмалардан алып салуу') : t('В избранное', 'Тандалмаларга кошуу'),
          onPressed: () {
            HapticFeedback.selectionClick();
            favorites.toggle(id);
          },
          icon: Ic('heart', size: 22, color: on ? C.orange : C.muted, filled: on),
        );
      },
    );
  }
}

/// Рейтинг или «Новый мастер», если отзывов ещё нет.
class _Rating extends StatelessWidget {
  const _Rating({required this.e, this.size = 13});

  final Executor e;
  final double size;

  @override
  Widget build(BuildContext context) {
    final r = e.rating;
    if (r == null || e.reviewsCount == 0) {
      return Text(t('Новый мастер, отзывов пока нет', 'Жаңы уста, азырынча пикир жок'),
          style: ts(size, color: C.muted));
    }
    return RatingLine(rating: r, reviews: e.reviewsCount, size: size);
  }
}

/// Карточка исполнителя в списке.
class ExecutorTile extends StatelessWidget {
  const ExecutorTile({super.key, required this.data, required this.e});

  final CatalogData data;
  final Executor e;

  @override
  Widget build(BuildContext context) {
    final price = e.lowestPrice;
    return Tap(
      color: C.glass,
      radius: cardRadius,
      border: glassBorder,
      shadow: softShadow,
      lift: true,
      onTap: () => openExecutor(context, data, e),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRSuperellipse(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 76,
              height: 76,
              child: WorkPhotoThumb(photo: e.photos.firstOrNull, icon: data.iconFor(e), iconSize: 30),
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
                      child: Text(e.displayName, style: ts(16, w: 600), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    if (e.isVerified) ...[const SizedBox(width: 6), const VerifiedBadge(compact: true)],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${_kindLine(e)} · ${data.categoryNames(e)}',
                  style: ts(13, color: C.muted),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                _Rating(e: e),
                const SizedBox(height: 4),
                PlaceLine(data.districtNames(e, limit: 2)),
                if (price != null) ...[
                  const SizedBox(height: 6),
                  Text(formatPriceFrom(price), style: ts(15, w: 700)),
                ],
              ],
            ),
          ),
          _FavButton(id: e.id),
        ],
      ),
    );
  }
}

// ───────────── Единая карточка мастера ─────────────

class ExecutorScreen extends StatelessWidget {
  const ExecutorScreen({super.key, required this.data, required this.executor});

  final CatalogData data;
  final Executor executor;

  @override
  Widget build(BuildContext context) {
    final e = executor;
    final exp = e.experienceYears;
    return _Paper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: t('Назад', 'Артка'),
                  icon: const Ic('chevLeft', size: 26),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const Spacer(),
                _FavButton(id: e.id),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                Row(
                  children: [
                    ClipRSuperellipse(
                      borderRadius: BorderRadius.circular(20),
                      child: SizedBox(
                        width: 84,
                        height: 84,
                        child: WorkPhotoThumb(photo: e.photos.firstOrNull, icon: data.iconFor(e), iconSize: 34),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.displayName, style: ts(22, w: 700, ls: -0.3)),
                          const SizedBox(height: 2),
                          Text(
                            [_kindLine(e), if (exp != null) formatExperience(exp)].join(' · '),
                            style: ts(14, color: C.muted),
                          ),
                          if (e.isVerified) ...[const SizedBox(height: 6), const VerifiedBadge()],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _Rating(e: e, size: 14),
                const SizedBox(height: 8),
                PlaceLine(data.districtNames(e), size: 14),
                if (e.about.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(e.about, style: ts(15, h: 1.45)),
                ],
                const SizedBox(height: 22),
                _Section(
                  title: t('Что делает', 'Эмне кылат'),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final id in e.categoryIds)
                        if (data.category(id) case final c?)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: smoothDecoration(radius: 999, color: C.inkTint),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Ic(c.icon, size: 16),
                                const SizedBox(width: 6),
                                Text(c.name, style: ts(13.5, w: 500)),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
                if (data.listingsOf(e) case final ls when ls.isNotEmpty)
                  _Section(
                    title: t('Объявления', 'Жарыялар'),
                    child: Column(
                      children: [
                        for (final l in ls) ...[
                          ListingTile(data: data, listing: l, executor: e),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                if (e.prices.isNotEmpty)
                  _Section(
                    title: t('Цены', 'Баалар'),
                    subtitle: t(
                        'Точную цену мастер назовёт, когда увидит заказ', 'Так баасын уста буйрутманы көргөндө айтат'),
                    child: Column(
                      children: [
                        for (final p in e.prices)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: Text(p.title, style: ts(15))),
                                const SizedBox(width: 12),
                                Text(formatPriceFrom(p), style: ts(15, w: 700)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                _Section(
                  title: t('Фото работ', 'Иштердин сүрөттөрү'),
                  child: e.photoCount == 0
                      ? Text(t('Мастер ещё не добавил фото', 'Уста азырынча сүрөт кошо элек'),
                          style: ts(14, color: C.muted))
                      : GridView.count(
                          crossAxisCount: 3,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            for (var i = 0; i < e.photos.length; i++)
                              Semantics(
                                button: true,
                                label: t('Фото ${i + 1} из ${e.photos.length}, открыть',
                                    'Сүрөт ${i + 1}/${e.photos.length}, ачуу'),
                                child: GestureDetector(
                                  onTap: () => openPhotos(context, e.photos, i),
                                  child: ClipRSuperellipse(
                                    borderRadius: BorderRadius.circular(12),
                                    child: WorkPhotoThumb(photo: e.photos[i], icon: data.iconFor(e)),
                                  ),
                                ),
                              ),
                            // Выдуманные мастера в демо: фото нет, только их число.
                            if (e.photos.isEmpty)
                              for (var i = 0; i < e.photoCount.clamp(0, 9); i++)
                                ClipRSuperellipse(
                                  borderRadius: BorderRadius.circular(12),
                                  child: PhotoBox(height: 100, icon: data.iconFor(e), iconSize: 24),
                                ),
                          ],
                        ),
                ),
                _Section(title: t('Отзывы', 'Пикирлер'), child: ReviewsPreview(executor: e)),
                const SizedBox(height: 4),
                Text(
                  t('Номер телефона мастера откроется, когда вы выберете его исполнителем заказа.',
                      'Устанын телефон номери аны буйрутмага аткаруучу кылып тандаганыңызда ачылат.'),
                  style: ts(13, color: C.muted, h: 1.4),
                ),
              ],
            ),
          ),
          if (e.id != auth.account?.id)
            Container(
              decoration: BoxDecoration(
                color: C.white,
                border: Border(top: BorderSide(color: C.line)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: SafeArea(
                top: false,
                child: PrimaryButton(
                  label: t('Предложить заказ', 'Буйрутма сунуштоо'),
                  onTap: () => openOrderForm(context, target: e),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = subtitle;
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: ts(18, w: 600))),
          if (s != null) ...[const SizedBox(height: 2), Text(s, style: ts(13, color: C.muted))],
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

// ───────────── Объявления ─────────────

void openListing(BuildContext context, CatalogData data, Listing l) {
  final e = data.executor(l.executorId);
  if (e == null) return;
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => ListingScreen(data: data, listing: l, executor: e)));
}

/// Карточка объявления в выдаче: фото, название, цена, кто делает.
class ListingTile extends StatelessWidget {
  const ListingTile({super.key, required this.data, required this.listing, required this.executor});

  final CatalogData data;
  final Listing listing;
  final Executor executor;

  @override
  Widget build(BuildContext context) {
    final l = listing, e = executor;
    final icon = data.category(l.categoryId)?.icon ?? data.iconFor(e);
    return Tap(
      color: C.glass,
      radius: cardRadius,
      border: glassBorder,
      shadow: softShadow,
      lift: true,
      onTap: () => openListing(context, data, l),
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRSuperellipse(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 88,
              height: 88,
              child: WorkPhotoThumb(
                // Своих фото нет — показываем обложку анкеты, это тоже работы мастера.
                photo: l.photos.firstOrNull ?? e.photos.firstOrNull,
                icon: icon,
                iconSize: 30,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.title, style: ts(16, w: 600, h: 1.25), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(
                  formatListingPrice(l),
                  style: l.priceFrom == null ? ts(14, color: C.muted) : ts(15, w: 700),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Flexible(
                      child: Text(e.displayName, style: ts(13.5, w: 500), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    if (e.isVerified) ...[const SizedBox(width: 6), const VerifiedBadge(compact: true)],
                  ],
                ),
                const SizedBox(height: 2),
                _Rating(e: e, size: 12.5),
                const SizedBox(height: 2),
                PlaceLine(data.districtNames(e, limit: 2), size: 12.5),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Объявление целиком.
class ListingScreen extends StatelessWidget {
  const ListingScreen({super.key, required this.data, required this.listing, required this.executor});

  final CatalogData data;
  final Listing listing;
  final Executor executor;

  @override
  Widget build(BuildContext context) {
    final l = listing, e = executor;
    final c = data.category(l.categoryId);
    final icon = c?.icon ?? data.iconFor(e);
    final others = data.listingsOf(e).where((x) => x.id != l.id).toList();
    return _Paper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: t('Назад', 'Артка'),
                  icon: const Ic('chevLeft', size: 26),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const Spacer(),
                _FavButton(id: e.id),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                _ListingPhotos(photos: l.photos, icon: icon),
                const SizedBox(height: 16),
                Text(l.title, style: ts(22, w: 700, h: 1.25, ls: -0.3)),
                const SizedBox(height: 6),
                Text(
                  formatListingPrice(l),
                  style: l.priceFrom == null ? ts(16, color: C.muted) : ts(20, w: 700),
                ),
                if (c != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Ic(c.icon, size: 16, color: C.muted),
                      const SizedBox(width: 6),
                      Expanded(child: Text(c.name, style: ts(14, color: C.muted))),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                PlaceLine(data.districtNames(e), size: 14),
                if (l.description.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(l.description, style: ts(15, h: 1.45)),
                ],
                const SizedBox(height: 8),
                Text(t('Точную цену мастер назовёт, когда увидит заказ', 'Так баасын уста буйрутманы көргөндө айтат'),
                    style: ts(13, color: C.muted, h: 1.4)),
                const SizedBox(height: 22),
                _Section(
                  title: e.kind == ExecutorKind.brigade ? t('Бригада', 'Бригада') : t('Мастер', 'Уста'),
                  child: ExecutorTile(data: data, e: e),
                ),
                if (others.isNotEmpty)
                  _Section(
                    title: t('Ещё у этого исполнителя', 'Бул аткаруучунун дагы жарыялары'),
                    child: Column(
                      children: [
                        for (final o in others.take(5)) ...[
                          ListingTile(data: data, listing: o, executor: e),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                Text(
                  t('Номер телефона мастера откроется, когда вы выберете его исполнителем заказа.',
                      'Устанын телефон номери аны буйрутмага аткаруучу кылып тандаганыңызда ачылат.'),
                  style: ts(13, color: C.muted, h: 1.4),
                ),
              ],
            ),
          ),
          if (e.id != auth.account?.id)
            Container(
              decoration: BoxDecoration(
                color: C.white,
                border: Border(top: BorderSide(color: C.line)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: SafeArea(
                top: false,
                child: PrimaryButton(
                  label: t('Предложить заказ', 'Буйрутма сунуштоо'),
                  onTap: () => openOrderForm(context, target: e, categoryId: l.categoryId),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Фото объявления: листаются пальцем, по нажатию открываются на весь экран.
class _ListingPhotos extends StatefulWidget {
  const _ListingPhotos({required this.photos, required this.icon});

  final List<WorkPhoto> photos;
  final String icon;

  @override
  State<_ListingPhotos> createState() => _ListingPhotosState();
}

class _ListingPhotosState extends State<_ListingPhotos> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    if (photos.isEmpty) {
      return ClipRSuperellipse(
        borderRadius: BorderRadius.circular(20),
        child: PhotoBox(height: 160, icon: widget.icon, iconSize: 40),
      );
    }
    return Column(
      children: [
        ClipRSuperellipse(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 240,
            child: PageView.builder(
              itemCount: photos.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) => Semantics(
                button: true,
                label: t('Фото ${i + 1} из ${photos.length}, открыть', 'Сүрөт ${i + 1}/${photos.length}, ачуу'),
                child: GestureDetector(
                  onTap: () => openPhotos(context, photos, i),
                  child: WorkPhotoThumb(photo: photos[i], icon: widget.icon, large: true),
                ),
              ),
            ),
          ),
        ),
        if (photos.length > 1) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < photos.length; i++)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: i == _page ? C.ink : C.line,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Переключатель из двух-трёх вариантов, как вкладки.
class _Segments extends StatelessWidget {
  const _Segments({required this.labels, required this.selected, required this.onSelect});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: smoothDecoration(radius: 14, color: C.inkTint),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: i == selected,
                child: Tap(
                  color: i == selected ? C.white : Colors.transparent,
                  radius: 11,
                  minHeight: 40,
                  shadow: i == selected ? softShadow : null,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelect(i);
                  },
                  child: Center(
                    child: Text(
                      labels[i],
                      style: ts(14, w: 600, color: i == selected ? C.ink : C.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Каталог не загрузился: маскот задумчиво чешет каску (один раз за запуск).
class _MascotThink extends StatelessWidget {
  const _MascotThink();

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => mascot.react(MascotClip.think, key: 'offline'));
    return const SizedBox.shrink();
  }
}
