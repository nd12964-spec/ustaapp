// Выбор места «вся страна → область → город». Три случая:
//  * зона работы мастера — можно отметить всю страну, целые области и отдельные города;
//  * город заказа — ровно один населённый пункт;
//  * поиск мастеров — вся страна, одна область или один город.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'catalog_logic.dart';
import 'geo.dart';
import 'geo_data.dart';
import 'icons.dart';
import 'l10n.dart';
import 'kg_map.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

enum _Mode { area, place, filter }

/// Выбор в поиске: ничего — весь Кыргызстан.
typedef PlaceFilter = ({int? regionId, int? placeId});

/// Зона работы мастера. null — передумал.
Future<Area?> pickArea(BuildContext context, Area initial) => Navigator.of(context).push<Area>(
      MaterialPageRoute(builder: (_) => _PlacePickerScreen(mode: _Mode.area, area: initial)),
    );

/// Один населённый пункт (город заказа). null — передумал.
Future<int?> pickPlace(BuildContext context, {int? current}) => Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => _PlacePickerScreen(mode: _Mode.place, placeId: current)),
    );

/// Где искать мастеров. null — передумал.
Future<PlaceFilter?> pickPlaceFilter(BuildContext context, {int? regionId, int? placeId}) =>
    Navigator.of(context).push<PlaceFilter>(
      MaterialPageRoute(
        builder: (_) => _PlacePickerScreen(mode: _Mode.filter, regionId: regionId, placeId: placeId),
      ),
    );

class _PlacePickerScreen extends StatefulWidget {
  const _PlacePickerScreen({required this.mode, this.area = const Area(), this.regionId, this.placeId});

  final _Mode mode;
  final Area area;
  final int? regionId;
  final int? placeId;

  @override
  State<_PlacePickerScreen> createState() => _PlacePickerScreenState();
}

class _PlacePickerScreenState extends State<_PlacePickerScreen> {
  late bool _country = widget.area.country;
  late final Set<int> _regions = {...widget.area.regions};
  late final Set<int> _cities = {...widget.area.cities};
  final Set<int> _open = {};
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    // Сразу раскрыть область, где уже что-то выбрано.
    final current = widget.placeId;
    if (current != null) {
      final p = placeById(current);
      if (p != null) _open.add(p.regionId);
    }
    for (final c in _cities) {
      final p = placeById(c);
      if (p != null) _open.add(p.regionId);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Area get _area => Area(country: _country, regions: _regions, cities: _cities).normalized();

  MarkState _markOf(District p) => switch (widget.mode) {
        _Mode.area => _cities.contains(p.id)
            ? MarkState.selected
            : _area.covers(p.id)
                ? MarkState.covered
                : MarkState.none,
        _Mode.place => p.id == widget.placeId ? MarkState.selected : MarkState.none,
        _Mode.filter => p.id == widget.placeId
            ? MarkState.selected
            : widget.regionId == p.regionId
                ? MarkState.covered
                : MarkState.none,
      };

  String get _title => switch (widget.mode) {
        _Mode.area => t('Где вы работаете', 'Кайда иштейсиз'),
        _Mode.place => t('Город или село', 'Шаар же айыл'),
        _Mode.filter => t('Где искать', 'Кайдан издейбиз'),
      };

  void _pickPlace(int id) {
    HapticFeedback.selectionClick();
    if (widget.mode == _Mode.place) {
      Navigator.of(context).pop(id);
    } else if (widget.mode == _Mode.filter) {
      Navigator.of(context).pop<PlaceFilter>((regionId: null, placeId: id));
    } else {
      setState(() {
        if (!_cities.remove(id)) _cities.add(id);
      });
    }
  }

  void _pickRegion(Region r) {
    HapticFeedback.selectionClick();
    if (widget.mode == _Mode.filter) {
      Navigator.of(context).pop<PlaceFilter>((regionId: r.id, placeId: null));
      return;
    }
    setState(() {
      if (!_regions.remove(r.id)) _regions.add(r.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = normalizeForSearch(_query);
    final found = q.isEmpty
        ? const <District>[]
        : [
            for (final p in kgPlaces)
              if (p.isCity && normalizeForSearch('${p.nameRu} ${p.nameKy}').contains(q)) p,
          ];
    return PaperPage(
      title: _title,
      bottom: widget.mode == _Mode.area
          ? PrimaryButton(
              label: _area.isEmpty ? t('Готово', 'Даяр') : '${t('Готово', 'Даяр')}: ${_area.label(limit: 1)}',
              onTap: _area.isEmpty ? null : () => Navigator.of(context).pop(_area),
            )
          : null,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          // Карта: города точками, выбранные — синим. Нажатие на точку — как нажатие на город в списке.
          KgMap(
            height: 250,
            stateOf: _markOf,
            onTapPlace: (p) => _pickPlace(p.id),
          ),
          const SizedBox(height: 10),
          LocateButton(
            label: widget.mode == _Mode.area
                ? t('Добавить город, где я сейчас', 'Азыр турган шаарымды кошуу')
                : t('Где я сейчас', 'Мен азыр кайдамын'),
            onFound: (p) {
              setState(() => _open.add(p.regionId));
              if (widget.mode == _Mode.area) {
                if (!_area.covers(p.id)) setState(() => _cities.add(p.id));
                showSoon(context, t('Добавлено: ${placeFullName(p)}', 'Кошулду: ${placeFullName(p)}'));
              } else {
                _pickPlace(p.id);
              }
            },
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _search,
            onChanged: (v) => setState(() => _query = v),
            style: ts(16),
            decoration: inputDecoration(
              hint: t('Найти город', 'Шаарды издөө'),
              prefix: Padding(padding: const EdgeInsets.all(14), child: Ic('search', size: 20, color: C.muted)),
            ),
          ),
          const SizedBox(height: 14),
          if (q.isNotEmpty) ...[
            if (found.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  t('Такого города нет. Выберите область и «Село или посёлок»',
                      'Мындай шаар жок. Облусту жана «Айыл же кыштак» дегенди тандаңыз'),
                  style: ts(15, color: C.muted, h: 1.4),
                ),
              ),
            for (final p in found) _placeRow(p, full: true),
          ] else ...[
            if (widget.mode != _Mode.place) ...[
              _Row(
                icon: 'globe',
                title: t('Весь Кыргызстан', 'Бүт Кыргызстан'),
                subtitle: widget.mode == _Mode.area
                    ? t('Выезжаю в любой город и село', 'Каалаган шаарга жана айылга барам')
                    : null,
                checked: widget.mode == _Mode.area ? _country : widget.regionId == null && widget.placeId == null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  if (widget.mode == _Mode.filter) {
                    Navigator.of(context).pop<PlaceFilter>((regionId: null, placeId: null));
                  } else {
                    setState(() => _country = !_country);
                  }
                },
              ),
              const SizedBox(height: 18),
            ],
            for (final r in kgRegions) ..._region(r),
          ],
        ],
      ),
    );
  }

  /// Область: строка с отметкой «вся область» и раскрывающийся список городов.
  List<Widget> _region(Region r) {
    final places = placesIn(r.id);
    // Бишкек и Ош — сразу город, без раскрытия.
    if (r.isCity && places.length == 1) return [_placeRow(places.first, regionLevel: true)];
    final open = _open.contains(r.id);
    final coveredByCountry = widget.mode == _Mode.area && _country;
    final whole = widget.mode == _Mode.area
        ? (_regions.contains(r.id) || coveredByCountry)
        : widget.mode == _Mode.filter && widget.regionId == r.id;
    final inside = places.where((p) => _cities.contains(p.id) || p.id == widget.placeId).length;
    return [
      _Row(
        icon: open ? 'chevDown' : 'chevRight',
        title: r.name,
        subtitle: inside > 0 && !whole ? t('Выбрано: $inside', 'Тандалды: $inside') : null,
        checked: widget.mode == _Mode.place ? null : whole,
        dimmed: coveredByCountry,
        onTap: () => setState(() => open ? _open.remove(r.id) : _open.add(r.id)),
        onCheck: widget.mode == _Mode.place || coveredByCountry ? null : () => _pickRegion(r),
        checkHint: widget.mode == _Mode.filter ? t('Вся область', 'Бүт облус') : null,
      ),
      if (open)
        Padding(
          padding: const EdgeInsets.only(left: 22),
          child: Column(children: [for (final p in places) _placeRow(p, coveredByRegion: whole)]),
        ),
      const SizedBox(height: 8),
    ];
  }

  Widget _placeRow(District p, {bool full = false, bool regionLevel = false, bool coveredByRegion = false}) {
    final covered = widget.mode == _Mode.area && (_country || coveredByRegion);
    final checked = switch (widget.mode) {
      _Mode.area => covered || _cities.contains(p.id),
      _Mode.place => p.id == widget.placeId,
      _Mode.filter => p.id == widget.placeId,
    };
    return Padding(
      padding: EdgeInsets.only(bottom: regionLevel ? 8 : 4),
      child: _Row(
        icon: regionLevel ? 'pin' : null,
        title: full ? placeFullName(p) : (regionLevel ? p.name : placeShortName(p)),
        subtitle: regionLevel ? t('Город', 'Шаар') : null,
        checked: widget.mode == _Mode.place ? (checked ? true : null) : checked,
        dimmed: covered,
        compact: !regionLevel,
        onTap: covered ? null : () => _pickPlace(p.id),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    this.icon,
    this.subtitle,
    this.checked,
    this.dimmed = false,
    this.compact = false,
    this.onTap,
    this.onCheck,
    this.checkHint,
  });

  final String title;
  final String? icon;
  final String? subtitle;

  /// null — без отметки (выбор одного города: строка просто нажимается).
  final bool? checked;

  /// Уже входит в выбранную страну или область.
  final bool dimmed;
  final bool compact;
  final VoidCallback? onTap;

  /// Отдельное нажатие на отметку (у области: «вся область»), строка при этом раскрывает города.
  final VoidCallback? onCheck;
  final String? checkHint;

  @override
  Widget build(BuildContext context) {
    final c = checked;
    final i = icon;
    final sub = subtitle;
    final hint = checkHint;
    final mark = c == null
        ? null
        : Container(
            width: 24,
            height: 24,
            decoration: smoothDecoration(
              radius: 7,
              color: c ? (dimmed ? C.ink38 : C.brand) : C.white,
              border: Border.all(color: c ? Colors.transparent : C.ink38, width: 1.5),
            ),
            child: c ? const Center(child: Ic('check', size: 16, color: C.pure, stroke: 2.6)) : null,
          );
    return Semantics(
      checked: c,
      child: Tap(
        color: compact ? Colors.transparent : C.white,
        border: compact ? null : glassBorder,
        radius: 16,
        minHeight: compact ? 48 : 58,
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 14),
        onTap: onTap,
        child: Row(
          children: [
            if (i != null) ...[Ic(i, size: 20, color: C.muted), const SizedBox(width: 10)],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: ts(compact ? 15.5 : 16, w: compact ? 500 : 600, color: dimmed ? C.muted : C.ink)),
                  if (sub != null) Text(sub, style: ts(13, color: C.muted)),
                ],
              ),
            ),
            if (mark != null)
              onCheck == null
                  ? mark
                  : Semantics(
                      button: true,
                      label: hint ?? t('Отметить всю область', 'Бүт облусту белгилөө'),
                      child: InkResponse(
                        onTap: onCheck,
                        radius: 24,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (hint != null) ...[
                                Text(hint, style: ts(13, w: 600, color: C.brand)),
                                const SizedBox(width: 6),
                              ],
                              mark,
                            ],
                          ),
                        ),
                      ),
                    ),
          ],
        ),
      ),
    );
  }
}
