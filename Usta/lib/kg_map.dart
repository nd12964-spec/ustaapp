// Карта Кыргызстана (OpenStreetMap) с городами и определение места по телефону.
//
// Подложка — бесплатные плитки tile.openstreetmap.org. Их правила: подпись «© OpenStreetMap»
// на карте и имя приложения в запросах. При большом числе пользователей нужен свой сервер плиток.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'backend.dart';
import 'geo.dart';
import 'geo_data.dart';
import 'icons.dart';
import 'l10n.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Вся страна с небольшим запасом.
final kgBounds = LatLngBounds(const LatLng(39.15, 69.2), const LatLng(43.3, 80.3));

/// Как отмечен город на карте.
enum MarkState { none, selected, covered }

/// Рамка вокруг набора городов; если их нет — вся страна.
LatLngBounds boundsOf(Iterable<District> places) {
  final pts = [
    for (final p in places)
      if (p.lat != null && p.lng != null) LatLng(p.lat!, p.lng!),
  ];
  if (pts.isEmpty) return kgBounds;
  if (pts.length == 1) {
    final p = pts.first;
    return LatLngBounds(LatLng(p.latitude - 0.12, p.longitude - 0.18), LatLng(p.latitude + 0.12, p.longitude + 0.18));
  }
  return LatLngBounds.fromPoints(pts);
}

class KgMap extends StatelessWidget {
  const KgMap({
    super.key,
    required this.stateOf,
    this.onTapPlace,
    this.bounds,
    this.height = 260,
    this.interactive = true,
    this.controller,
  });

  /// Как отметить каждый город.
  final MarkState Function(District p) stateOf;
  final ValueChanged<District>? onTapPlace;
  final LatLngBounds? bounds;
  final double height;

  /// false — маленькое превью: без жестов, нажатие уходит выше.
  final bool interactive;
  final MapController? controller;

  bool get _single {
    final b = bounds;
    return b != null && (b.north - b.south) < 0.5 && (b.east - b.west) < 0.8;
  }

  @override
  Widget build(BuildContext context) {
    final dark = palette.dark;
    final cities = [
      for (final p in kgPlaces)
        if (p.lat != null && p.lng != null) p,
    ];
    // Отмеченные — поверх остальных.
    cities.sort((a, b) => stateOf(a).index.compareTo(stateOf(b).index) * -1);
    return SizedBox(
      height: height,
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(20),
        child: IgnorePointer(
          ignoring: !interactive,
          child: FlutterMap(
            mapController: controller,
            options: MapOptions(
              // Один город — просто центр и масштаб: подгонка рамки ломается, если карта строится,
              // пока шаг формы ещё не виден и у неё нет размера.
              initialCenter: (bounds ?? kgBounds).center,
              initialZoom: _single ? 11 : 6,
              initialCameraFit: _single
                  ? null
                  : CameraFit.bounds(bounds: bounds ?? kgBounds, padding: const EdgeInsets.all(28)),
              backgroundColor: dark ? const Color(0xFF0B2230) : const Color(0xFFE8EEF1),
              minZoom: 5.5,
              maxZoom: 15,
              cameraConstraint: CameraConstraint.containCenter(
                bounds: LatLngBounds(const LatLng(38.5, 68.5), const LatLng(44, 81)),
              ),
              interactionOptions: InteractionOptions(
                flags: interactive ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'kg.usta.usta',
                tileBuilder: dark ? darkModeTileBuilder : null,
              ),
              MarkerLayer(
                markers: [
                  for (final p in cities)
                    Marker(
                      point: LatLng(p.lat!, p.lng!),
                      width: 140,
                      height: 68,
                      child: _CityMark(
                        place: p,
                        state: stateOf(p),
                        onTap: onTapPlace == null ? null : () => onTapPlace!(p),
                      ),
                    ),
                ],
              ),
              SimpleAttributionWidget(
                source: const Text('OpenStreetMap'),
                backgroundColor: dark ? const Color(0xCC0B2230) : const Color(0xCCFFFFFF),
                onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Точка города: кружок и название. Подпись видна у отмеченных и у Бишкека с Ошем.
class _CityMark extends StatelessWidget {
  const _CityMark({required this.place, required this.state, this.onTap});

  final District place;
  final MarkState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final big = place.id == 1 || place.regionId == 2;
    final on = state != MarkState.none;
    final dot = on ? 16.0 : (big ? 12.0 : 10.0);
    final fill = switch (state) {
      MarkState.selected => C.brand,
      MarkState.covered => C.brand.withValues(alpha: 0.55),
      MarkState.none => C.pure,
    };
    // Подписи только у городов, отмеченных отдельно, и у Бишкека с Ошем: иначе соседние налезают друг на друга.
    final showLabel = state == MarkState.selected || (big && state == MarkState.none);
    void tap() {
      HapticFeedback.selectionClick();
      onTap!();
    }

    // Коробка маркера центрирована на городе: точка — ровно в центре, подпись — под ней.
    // Нажимается только точка (с запасом до 32 px) и подпись: соседние города не перехватывают нажатие.
    return Semantics(
      button: onTap != null,
      selected: on,
      label: place.name,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap == null ? null : tap,
            child: SizedBox(
              width: 32,
              height: 32,
              child: Center(
                child: Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    color: fill,
                    shape: BoxShape.circle,
                    border: Border.all(color: on ? C.pure : const Color(0xFF004E72), width: on ? 2.5 : 2),
                    boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 4, offset: Offset(0, 1))],
                  ),
                  child: state == MarkState.selected
                      ? const Center(child: Ic('check', size: 9, color: C.pure, stroke: 3.4))
                      : null,
                ),
              ),
            ),
          ),
          if (showLabel)
            Positioned(
              top: 50,
              child: GestureDetector(
                onTap: onTap == null ? null : tap,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: smoothDecoration(radius: 6, color: on ? C.brand : const Color(0xE6FFFFFF)),
                  child: Text(
                    place.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(11, w: 700, color: on ? C.pure : const Color(0xFF092634)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Где сейчас телефон. Спрашивает разрешение. [precise] — точно (для точки заказа), иначе примерно.
/// null — не разрешили, геолокация выключена или не получилось (подсказка показывается сама).
Future<GeoPoint?> locateMe(BuildContext context, {bool precise = false}) async {
  void say(String text) {
    if (context.mounted) showSoon(context, text);
  }

  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      say(t('Включите геолокацию в настройках телефона', 'Телефондун жөндөөлөрүнөн геолокацияны күйгүзүңүз'));
      return null;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      say(t('Без разрешения на геолокацию выберите место вручную',
          'Геолокацияга уруксат болбосо, жерди өзүңүз тандаңыз'));
      return null;
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(
        accuracy: precise ? LocationAccuracy.high : LocationAccuracy.low,
        timeLimit: const Duration(seconds: 20),
      ),
    );
    return (lat: pos.latitude, lng: pos.longitude);
  } catch (_) {
    say(t('Не получилось определить место. Выберите вручную', 'Жайгашкан жерди аныктай алган жокпуз. Өзүңүз тандаңыз'));
    return null;
  }
}

/// Ближайший к телефону город или «село области». Координаты никуда не отправляются.
Future<District?> locateNearestPlace(BuildContext context) async {
  final p = await locateMe(context);
  if (p == null) return null;
  final place = nearestPlace(p.lat, p.lng);
  if (place == null && context.mounted) {
    showSoon(context,
        t('Похоже, вы не в Кыргызстане. Выберите город вручную', 'Кыргызстанда эмес окшойсуз. Шаарды өзүңүз тандаңыз'));
  }
  return place;
}

/// Кнопка «Определить по геолокации».
class LocateButton extends StatefulWidget {
  const LocateButton({super.key, required this.onFound, this.label});

  final ValueChanged<District> onFound;
  final String? label;

  @override
  State<LocateButton> createState() => _LocateButtonState();
}

class _LocateButtonState extends State<LocateButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    return SecondaryButton(
      label: _busy ? t('Ищем вас…', 'Сизди издеп жатабыз…') : (widget.label ?? t('Где я сейчас', 'Мен азыр кайдамын')),
      icon: 'pin',
      onTap: _busy
          ? null
          : () async {
              setState(() => _busy = true);
              final p = await locateNearestPlace(context);
              if (!mounted) return;
              setState(() => _busy = false);
              if (p != null) widget.onFound(p);
            },
    );
  }
}

/// Итог выбора точки: [point] null — точку убрали.
typedef PointChoice = ({GeoPoint? point});

/// Поставить точку заказа: карту двигают, метка стоит по центру. null — передумал.
Future<PointChoice?> pickPoint(BuildContext context, {GeoPoint? initial, District? city}) =>
    Navigator.of(context).push<PointChoice>(
      MaterialPageRoute(builder: (_) => _PointPickerScreen(initial: initial, city: city)),
    );

class _PointPickerScreen extends StatefulWidget {
  const _PointPickerScreen({this.initial, this.city});

  final GeoPoint? initial;
  final District? city;

  @override
  State<_PointPickerScreen> createState() => _PointPickerScreenState();
}

class _PointPickerScreenState extends State<_PointPickerScreen> {
  final _map = MapController();
  bool _locating = false;
  String? _error;

  LatLng get _start {
    final i = widget.initial;
    if (i != null) return LatLng(i.lat, i.lng);
    final c = widget.city;
    if (c != null && c.lat != null) return LatLng(c.lat!, c.lng!);
    return const LatLng(42.8761, 74.6037);
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final p = await locateMe(context, precise: true);
    if (!mounted) return;
    setState(() => _locating = false);
    if (p == null) return;
    if (!insideKg(p)) {
      showSoon(context, t('Похоже, вы не в Кыргызстане', 'Кыргызстанда эмес окшойсуз'));
      return;
    }
    _map.move(LatLng(p.lat, p.lng), 17);
  }

  void _done() {
    final c = _map.camera.center;
    final p = (lat: c.latitude, lng: c.longitude);
    if (!insideKg(p)) {
      setState(() => _error = t('Точка должна быть в Кыргызстане', 'Чекит Кыргызстанда болушу керек'));
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop<PointChoice>((point: p));
  }

  @override
  Widget build(BuildContext context) {
    final dark = palette.dark;
    final e = _error;
    return PaperPage(
      title: t('Точка на карте', 'Картадагы чекит'),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (e != null) ...[ErrorText(e), const SizedBox(height: 8)],
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: _locating ? t('Ищем вас…', 'Сизди издеп жатабыз…') : t('Где я сейчас', 'Мен азыр кайдамын'),
                  icon: 'pin',
                  onTap: _locating ? null : _locate,
                ),
              ),
              if (widget.initial != null) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: SecondaryButton(
                    label: t('Убрать точку', 'Чекитти алып салуу'),
                    icon: 'close',
                    color: C.red,
                    onTap: () => Navigator.of(context).pop<PointChoice>((point: null)),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          PrimaryButton(label: t('Поставить точку здесь', 'Чекитти ушул жерге коюу'), onTap: _done),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t('Двигайте карту, чтобы метка встала на место работы. Точку увидит только мастер, которого вы выберете',
                  'Белги иш ордуна туруш үчүн картаны жылдырыңыз. Чекитти сиз тандаган уста гана көрөт'),
              style: ts(14, color: C.muted, h: 1.4),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ClipRSuperellipse(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        initialCenter: _start,
                        initialZoom: widget.initial != null ? 17 : 13,
                        minZoom: 6,
                        maxZoom: 19,
                        backgroundColor: dark ? const Color(0xFF0B2230) : const Color(0xFFE8EEF1),
                        cameraConstraint: CameraConstraint.containCenter(
                          bounds: LatLngBounds(const LatLng(38.5, 68.5), const LatLng(44, 81)),
                        ),
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                        ),
                        onPositionChanged: (_, __) {
                          if (_error != null) setState(() => _error = null);
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'kg.usta.usta',
                          maxNativeZoom: 19,
                          tileBuilder: dark ? darkModeTileBuilder : null,
                        ),
                        SimpleAttributionWidget(
                          source: const Text('OpenStreetMap'),
                          backgroundColor: dark ? const Color(0xCC0B2230) : const Color(0xCCFFFFFF),
                          onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
                        ),
                      ],
                    ),
                    // Метка в центре: острие ровно в центре карты.
                    const IgnorePointer(
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 44),
                          child: _Pin(size: 44),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Метка места: капля фирменного синего с белой точкой.
class _Pin extends StatelessWidget {
  const _Pin({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.location_on, size: size, color: const Color(0xFF004E72), shadows: const [
            Shadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2)),
          ]),
          Positioned(
            top: size * 0.22,
            child: Container(
              width: size * 0.26,
              height: size * 0.26,
              decoration: const BoxDecoration(color: Color(0xFFFFFFFF), shape: BoxShape.circle),
            ),
          ),
        ],
      ),
    );
  }
}

/// Карта с точкой заказа и кнопкой «Открыть в картах».
class PointMap extends StatelessWidget {
  const PointMap({super.key, required this.point, this.height = 170, this.showOpen = true});

  final GeoPoint point;
  final double height;
  final bool showOpen;

  @override
  Widget build(BuildContext context) {
    final dark = palette.dark;
    final at = LatLng(point.lat, point.lng);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(20),
            child: IgnorePointer(
              child: FlutterMap(
                key: ValueKey(point),
                options: MapOptions(
                  initialCenter: at,
                  initialZoom: 16,
                  backgroundColor: dark ? const Color(0xFF0B2230) : const Color(0xFFE8EEF1),
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'kg.usta.usta',
                    tileBuilder: dark ? darkModeTileBuilder : null,
                  ),
                  MarkerLayer(markers: [
                    Marker(
                        point: at,
                        width: 40,
                        height: 80,
                        child: const Align(alignment: Alignment.topCenter, child: _Pin(size: 40))),
                  ]),
                  SimpleAttributionWidget(
                    source: const Text('OpenStreetMap'),
                    backgroundColor: dark ? const Color(0xCC0B2230) : const Color(0xCCFFFFFF),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showOpen) ...[
          const SizedBox(height: 10),
          SecondaryButton(
            label: t('Открыть в картах', 'Карталардан ачуу'),
            icon: 'globe',
            onTap: () => openInMaps(point),
          ),
        ],
      ],
    );
  }
}

/// Открыть точку во внешних картах: на телефоне — выбор приложения (2ГИС, Google, Яндекс), в браузере — OpenStreetMap.
Future<void> openInMaps(GeoPoint p) async {
  final lat = p.lat.toStringAsFixed(6), lng = p.lng.toStringAsFixed(6);
  final geo = Uri.parse('geo:$lat,$lng?q=$lat,$lng');
  final web = Uri.parse('https://www.openstreetmap.org/?mlat=$lat&mlon=$lng#map=17/$lat/$lng');
  try {
    if (!kIsWeb && await launchUrl(geo, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  await launchUrl(web, mode: LaunchMode.externalApplication);
}

/// Точка заказа в карточке заказа: «Где работа» и карта. Если точки нет или она закрыта — ничего.
class OrderPointBlock extends StatefulWidget {
  const OrderPointBlock({super.key, required this.orderId});

  final int orderId;

  @override
  State<OrderPointBlock> createState() => _OrderPointBlockState();
}

class _OrderPointBlockState extends State<OrderPointBlock> {
  late final Future<GeoPoint?> _future = orderRepo.point(widget.orderId).catchError((Object _) => null);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<GeoPoint?>(
      future: _future,
      builder: (context, snap) {
        final p = snap.data;
        if (p == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Ic('pin', size: 18, color: C.brand),
                  const SizedBox(width: 8),
                  Text(t('Точка на карте', 'Картадагы чекит'), style: ts(15, w: 600)),
                ],
              ),
              const SizedBox(height: 10),
              PointMap(point: p),
            ],
          ),
        );
      },
    );
  }
}
