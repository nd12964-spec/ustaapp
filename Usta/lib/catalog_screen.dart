// Каталог мастеров: категории, поиск, фильтры, избранное и единая карточка мастера.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'catalog_logic.dart';
import 'icons.dart';
import 'listing_logic.dart';
import 'models.dart';
import 'order_form.dart';
import 'order_logic.dart';
import 'photos.dart';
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
  District? district(int id) => districts.where((d) => d.id == id).firstOrNull;

  String districtNames(Executor e, {int? limit}) {
    final names = [for (final id in e.districtIds) district(id)?.nameRu].whereType<String>().toList();
    if (limit != null && names.length > limit) {
      return '${names.take(limit).join(', ')} и ещё ${names.length - limit}';
    }
    return names.join(', ');
  }

  String categoryNames(Executor e) =>
      [for (final id in e.categoryIds) category(id)?.nameRu].whereType<String>().join(', ');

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

String _mastersCount(int n) => '$n ${plural(n, 'исполнитель', 'исполнителя', 'исполнителей')}';

String _kindLine(Executor e) => switch (e.kind) {
      ExecutorKind.brigade => e.brigadeSize != null ? 'Бригада из ${e.brigadeSize}' : 'Бригада',
      ExecutorKind.master => 'Мастер',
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
        if (data == null) return const Center(child: CircularProgressIndicator(color: C.ink));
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
          return SecondaryButton(label: 'Не загрузилось. Повторить', onTap: _retry);
        }
        final data = snap.data;
        if (data == null) {
          return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator(color: C.ink)));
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
        if (top.isEmpty) return Text('Мастера скоро появятся', style: ts(15, color: C.muted));
        return Column(
          children: [
            for (final (c, n) in top.take(6)) ...[
              _RowTile(
                icon: c.icon,
                title: c.nameRu,
                trailing: '$n',
                onTap: () => _openList(context, data, CatalogFilter(categoryId: c.id), c.nameRu),
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
      },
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
            const Ic('globe', size: 40, color: C.muted),
            const SizedBox(height: 12),
            Text('Не удалось загрузить мастеров', style: ts(17, w: 600), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text('Проверьте интернет и попробуйте ещё раз', style: ts(14, color: C.muted), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            PrimaryButton(label: 'Повторить', onTap: onRetry),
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
        Semantics(header: true, child: Text('Мастера', style: ts(26, w: 700, h: 1.2, ls: -0.5))),
        const SizedBox(height: 2),
        Text(
          [
            'Бишкек',
            _mastersCount(activeCount),
            if (listingCount > 0) listingsCount(listingCount),
          ].join(' · '),
          style: ts(14, color: C.muted),
        ),
        const SizedBox(height: 14),
        _SearchField(
          onSubmit: (q) => _openList(context, data, CatalogFilter(query: q), 'Поиск'),
        ),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: favorites,
          builder: (context, _) {
            final n = favorites.ids.length;
            return _RowTile(
              icon: 'heart',
              title: 'Избранные',
              trailing: n == 0 ? 'пока пусто' : '$n',
              onTap: () => _openList(context, data, const CatalogFilter(favoritesOnly: true), 'Избранные'),
            );
          },
        ),
        const SizedBox(height: 8),
        _RowTile(
          icon: 'user',
          title: 'Все мастера и бригады',
          trailing: '$activeCount',
          onTap: () => _openList(context, data, const CatalogFilter(), 'Все мастера'),
        ),
        for (final g in data.groups) ...[
          if (visible.any((v) => v.$1.groupId == g.id)) ...[
            const SizedBox(height: 26),
            Semantics(header: true, child: Text(g.nameRu, style: ts(20, w: 600, ls: -0.2))),
            const SizedBox(height: 10),
            for (final (c, n) in visible.where((v) => v.$1.groupId == g.id)) ...[
              _RowTile(
                icon: c.icon,
                title: c.nameRu,
                trailing: '$n',
                onTap: () => _openList(context, data, CatalogFilter(categoryId: c.id), c.nameRu),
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
      decoration: BoxDecoration(
        color: C.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: C.line),
      ),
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
          hintText: 'Например: плитка, электрик, забор',
          hintStyle: ts(16, color: C.muted),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
          prefixIcon: const Padding(padding: EdgeInsets.all(14), child: Ic('search', size: 20, color: C.muted)),
          suffixIcon: _c.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Очистить',
                  icon: const Ic('close', size: 18, color: C.muted),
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
            decoration: BoxDecoration(color: C.inkTint, borderRadius: BorderRadius.circular(12)),
            child: Center(child: Ic(icon, size: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: ts(16, w: 500))),
          if (t != null) Text(t, style: ts(14, color: C.muted)),
          const SizedBox(width: 4),
          const Ic('chevRight', size: 18, color: C.muted),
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
    const options = <(String, int?)>[
      ('Любая', null),
      ('до 500 сом', 500),
      ('до 1 000 сом', 1000),
      ('до 3 000 сом', 3000),
      ('до 10 000 сом', 10000),
      ('до 50 000 сом', 50000),
    ];
    final picked = await _sheet(
      title: 'Цена «от»',
      subtitle: 'Объявления с договорной ценой в этот фильтр не попадают',
      labels: [for (final o in options) o.$1],
      selected: options.indexWhere((o) => o.$2 == _maxPrice),
    );
    if (picked != null) setState(() => _maxPrice = options[picked].$2);
  }

  Future<void> _pickSort() async {
    const values = ListingSort.values;
    final picked = await _sheet(
      title: 'Порядок',
      subtitle: '«Лучшие»: сначала проверенные, потом по рейтингу, с фото выше',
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
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: C.white,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Text('Район', style: ts(20, w: 700)),
              const SizedBox(height: 8),
              _ChoiceRow(label: 'Любой район', selected: _f.districtId == null, onTap: () => Navigator.pop(ctx, 0)),
              for (final d in widget.data.districts)
                _ChoiceRow(label: d.nameRu, selected: _f.districtId == d.id, onTap: () => Navigator.pop(ctx, d.id)),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    _set(_f.copyWith(districtId: () => picked == 0 ? null : picked));
  }

  Future<void> _pickRating() async {
    const options = <(String, double?)>[('Любой', null), ('4,0 и выше', 4.0), ('4,5 и выше', 4.5)];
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
              Text('Рейтинг', style: ts(20, w: 700)),
              const SizedBox(height: 4),
              Text('Мастера без отзывов в этот фильтр не попадают', style: ts(14, color: C.muted)),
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
        final district = _f.districtId == null ? null : data.district(_f.districtId!);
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
                        tooltip: 'Назад',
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
                      labels: ['Объявления · ${hits.length}', 'Мастера · ${list.length}'],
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
                        label: district?.nameRu ?? 'Район',
                        active: district != null,
                        dropdown: true,
                        onTap: _pickDistrict,
                      ),
                      _Chip(
                        label: r == null ? 'Рейтинг' : 'от ${fmtRating(r)}',
                        active: r != null,
                        dropdown: true,
                        onTap: _pickRating,
                      ),
                      _Chip(
                        label: 'Проверенные',
                        icon: 'shield',
                        active: _f.verifiedOnly,
                        onTap: () => _set(_f.copyWith(verifiedOnly: !_f.verifiedOnly)),
                      ),
                      if (showListings) ...[
                        _Chip(
                          label: price == null ? 'Цена' : 'до ${formatSom(price)} сом',
                          active: price != null,
                          dropdown: true,
                          onTap: _pickPrice,
                        ),
                      ],
                      if (_f.hasExtraFilters || (showListings && price != null))
                        _Chip(
                          label: 'Сбросить',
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
                            : '${_mastersCount(list.length)} · сначала проверенные, потом по рейтингу',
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
            favoritesOnly ? 'В избранном пока никого' : 'Никого не нашли',
            style: ts(17, w: 600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            favoritesOnly
                ? 'Нажмите на сердечко в карточке мастера, чтобы сохранить его здесь'
                : 'Попробуйте убрать фильтры или изменить запрос. Или опишите задачу в заказе: его увидят все мастера',
            style: ts(14, color: C.muted, h: 1.4),
            textAlign: TextAlign.center,
          ),
          if (!favoritesOnly) ...[
            const SizedBox(height: 16),
            SecondaryButton(
              label: 'Создать заказ',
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
    final fg = active ? C.white : C.ink;
    final i = icon;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Tap(
        color: active ? C.ink : C.white,
        radius: 999,
        border: Border.all(color: active ? C.ink : C.line),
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
      label: 'Проверенный мастер',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 9, vertical: 3),
        decoration: BoxDecoration(color: C.greenTint, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Ic('shield', size: 14, color: C.greenText, stroke: 2),
            if (!compact) ...[
              const SizedBox(width: 4),
              Text('Проверенный', style: ts(12, w: 600, color: C.greenText)),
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
          tooltip: on ? 'Убрать из избранного' : 'В избранное',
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
      return Text('Новый мастер, отзывов пока нет', style: ts(size, color: C.muted));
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
          ClipRRect(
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
                  tooltip: 'Назад',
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
                    ClipRRect(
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
                  title: 'Что делает',
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final id in e.categoryIds)
                        if (data.category(id) case final c?)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(color: C.inkTint, borderRadius: BorderRadius.circular(999)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Ic(c.icon, size: 16),
                                const SizedBox(width: 6),
                                Text(c.nameRu, style: ts(13.5, w: 500)),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
                if (data.listingsOf(e) case final ls when ls.isNotEmpty)
                  _Section(
                    title: 'Объявления',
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
                    title: 'Цены',
                    subtitle: 'Точную цену мастер назовёт, когда увидит заказ',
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
                  title: 'Фото работ',
                  child: e.photoCount == 0
                      ? Text('Мастер ещё не добавил фото', style: ts(14, color: C.muted))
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
                                label: 'Фото ${i + 1} из ${e.photos.length}, открыть',
                                child: GestureDetector(
                                  onTap: () => openPhotos(context, e.photos, i),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: WorkPhotoThumb(photo: e.photos[i], icon: data.iconFor(e)),
                                  ),
                                ),
                              ),
                            // Выдуманные мастера в демо: фото нет, только их число.
                            if (e.photos.isEmpty)
                              for (var i = 0; i < e.photoCount.clamp(0, 9); i++)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: PhotoBox(height: 100, icon: data.iconFor(e), iconSize: 24),
                                ),
                          ],
                        ),
                ),
                _Section(
                  title: 'Отзывы',
                  child: Text(
                    e.reviewsCount == 0
                        ? 'Отзывов пока нет. Их оставляют только после закрытого заказа'
                        : 'Тексты отзывов появятся вместе с заказами. Отзыв можно оставить только после закрытого заказа',
                    style: ts(14, color: C.muted, h: 1.4),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Номер телефона мастера откроется, когда вы выберете его исполнителем заказа.',
                  style: ts(13, color: C.muted, h: 1.4),
                ),
              ],
            ),
          ),
          if (e.id != auth.account?.id)
            Container(
              decoration: const BoxDecoration(
                color: C.white,
                border: Border(top: BorderSide(color: C.line)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: SafeArea(
                top: false,
                child: PrimaryButton(
                  label: 'Предложить заказ',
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
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ListingScreen(data: data, listing: l, executor: e)));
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
          ClipRRect(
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
                      child: Text(e.displayName,
                          style: ts(13.5, w: 500), maxLines: 1, overflow: TextOverflow.ellipsis),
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
                  tooltip: 'Назад',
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
                      Expanded(child: Text(c.nameRu, style: ts(14, color: C.muted))),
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
                Text('Точную цену мастер назовёт, когда увидит заказ', style: ts(13, color: C.muted, h: 1.4)),
                const SizedBox(height: 22),
                _Section(
                  title: e.kind == ExecutorKind.brigade ? 'Бригада' : 'Мастер',
                  child: ExecutorTile(data: data, e: e),
                ),
                if (others.isNotEmpty)
                  _Section(
                    title: 'Ещё у этого исполнителя',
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
                  'Номер телефона мастера откроется, когда вы выберете его исполнителем заказа.',
                  style: ts(13, color: C.muted, h: 1.4),
                ),
              ],
            ),
          ),
          if (e.id != auth.account?.id)
            Container(
              decoration: const BoxDecoration(
                color: C.white,
                border: Border(top: BorderSide(color: C.line)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: SafeArea(
                top: false,
                child: PrimaryButton(
                  label: 'Предложить заказ',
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
      return ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: PhotoBox(height: 160, icon: widget.icon, iconSize: 40),
      );
    }
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 240,
            child: PageView.builder(
              itemCount: photos.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) => Semantics(
                button: true,
                label: 'Фото ${i + 1} из ${photos.length}, открыть',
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
      decoration: BoxDecoration(color: C.inkTint, borderRadius: BorderRadius.circular(14)),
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
