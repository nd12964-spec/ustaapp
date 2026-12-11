// Разделы «Стройматериалы» и «Аренда»: три плитки на главной, подкатегории, список магазинов, карточка магазина.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'backend.dart';
import 'catalog_screen.dart';
import 'geo.dart';
import 'icons.dart';
import 'kg_map.dart';
import 'l10n.dart';
import 'models.dart';
import 'my_place.dart';
import 'place_picker.dart';
import 'response_logic.dart';
import 'shop_logic.dart';
import 'theme.dart';
import 'widgets.dart';

void openShopSection(BuildContext context, ShopSection s) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ShopSectionScreen(section: s)));
}

// ───────────── Главная: три раздела ─────────────

/// Три раздела поиска на главной: мастера, стройматериалы, аренда.
class HomeSections extends StatelessWidget {
  const HomeSections({super.key, required this.onFindMaster});

  final VoidCallback onFindMaster;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionCard(
            icon: 'user',
            title: t('Найти мастера', 'Уста табуу'),
            subtitle: t('Ремонт и стройка', 'Оңдоо жана курулуш'),
            colors: tileGradients[0],
            onTap: onFindMaster,
          ),
          const SizedBox(height: 10),
          _SectionCard(
            icon: 'brick',
            title: t('Стройматериалы', 'Курулуш материалдары'),
            subtitle: t('Цемент, кирпич, отделка', 'Цемент, кыш, жасалга'),
            colors: tileGradients[1],
            onTap: () => openShopSection(context, ShopSection.materials),
          ),
          const SizedBox(height: 10),
          _SectionCard(
            icon: 'excavator',
            title: t('Аренда инструментов', 'Шайман ижарасы'),
            subtitle: t('Инструмент и спецтехника', 'Шаймандар жана атайын техника'),
            colors: tileGradients[2],
            onTap: () => openShopSection(context, ShopSection.rental),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.onTap,
  });

  final String icon;
  final String title;
  final String subtitle;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      radius: cardRadius,
      lift: true,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      semanticLabel: '$title. $subtitle',
      child: Container(
        constraints: const BoxConstraints(minHeight: 84),
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        decoration: smoothDecoration(
            radius: cardRadius,
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors)),
        child: Row(
          children: [
            Ic(icon, size: 34, color: C.pure, stroke: 1.9),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: ts(18, w: 700, h: 1.2, color: C.pure)),
                  const SizedBox(height: 3),
                  Text(subtitle, style: ts(13.5, w: 500, h: 1.3, color: C.pure)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Ic('chevRight', size: 22, color: C.pure),
          ],
        ),
      ),
    );
  }
}

// ───────────── Общие куски ─────────────

class _Header extends StatelessWidget {
  const _Header(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: t('Назад', 'Артка'),
            icon: const Ic('chevLeft', size: 26),
            onPressed: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: ts(22, w: 700, ls: -0.3), maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaceChip extends StatelessWidget {
  const _PlaceChip({required this.place, required this.onChanged});

  final PlaceFilter place;
  final ValueChanged<PlaceFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final chosen = place.regionId != null || place.placeId != null;
    return Align(
      alignment: Alignment.centerLeft,
      child: PillChip(
        icon: 'pin',
        label: placeFilterLabel(regionId: place.regionId, placeId: place.placeId),
        active: chosen,
        dropdown: true,
        onTap: () async {
          final picked = await pickPlaceFilter(context, regionId: place.regionId, placeId: place.placeId);
          if (picked != null) onChanged(picked);
        },
      ),
    );
  }
}

class _ShopsLoadError extends StatelessWidget {
  const _ShopsLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          Ic('globe', size: 40, color: C.muted),
          const SizedBox(height: 12),
          Text(t('Не удалось загрузить', 'Жүктөй алган жокпуз'), style: ts(17, w: 600), textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(t('Проверьте интернет и попробуйте ещё раз', 'Интернетти текшерип, кайра аракет кылыңыз'),
              style: ts(14, color: C.muted), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          PrimaryButton(label: t('Повторить', 'Кайталоо'), onTap: onRetry),
        ],
      ),
    );
  }
}

// ───────────── Подкатегории раздела ─────────────

class ShopSectionScreen extends StatefulWidget {
  const ShopSectionScreen({super.key, required this.section});

  final ShopSection section;

  @override
  State<ShopSectionScreen> createState() => _ShopSectionScreenState();
}

class _ShopSectionScreenState extends State<ShopSectionScreen> {
  late Future<List<Shop>> _future = shopRepo.shops();

  /// Место выбирается, когда магазины загрузились (см. defaultShopPlace).
  PlaceFilter? _chosen;

  void _open(ShopCategory? c, List<Shop> shops, PlaceFilter place) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ShopListScreen(section: widget.section, category: c, shops: shops, place: place),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.section;
    return PaperScaffold(
      child: FutureBuilder<List<Shop>>(
        future: _future,
        builder: (context, snap) {
          final shops = snap.data;
          final place = _chosen ??
              (shops == null
                  ? (regionId: null, placeId: null)
                  : defaultShopPlace(shops, widget.section, myPlace.chosen ? myPlace.place.id : null));
          return ListView(
            padding: const EdgeInsets.only(bottom: 48),
            children: [
              _Header(shopSectionTitle(s)),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: _PlaceChip(place: place, onChanged: (p) => setState(() => _chosen = p)),
              ),
              if (snap.hasError)
                _ShopsLoadError(onRetry: () => setState(() => _future = shopRepo.shops()))
              else if (shops == null)
                Padding(
                  padding: const EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator(color: C.ink)),
                )
              else
                ..._body(shops, place),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _body(List<Shop> shops, PlaceFilter place) {
    final s = widget.section;
    final counts = shopCounts(shops, regionId: place.regionId, placeId: place.placeId);
    final total = findShops(shops, section: s, regionId: place.regionId, placeId: place.placeId).length;
    final groups = shopGroupsOf(s);
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        child: RowTile(
          icon: 'store',
          title: s == ShopSection.materials
              ? t('Все магазины', 'Бардык дүкөндөр')
              : t('Все компании', 'Бардык компаниялар'),
          trailing: '$total',
          onTap: () => _open(null, shops, place),
        ),
      ),
      for (final g in groups) ...[
        if (groups.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
            child: Semantics(header: true, child: Text(g.name, style: ts(20, w: 600, ls: -0.2))),
          ),
        const SizedBox(height: 10),
        for (final c in shopCategoriesOf(g.id))
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: RowTile(
              icon: c.icon,
              title: c.name,
              trailing: '${counts[c.id] ?? 0}',
              onTap: () => _open(c, shops, place),
            ),
          ),
      ],
    ];
  }
}

// ───────────── Список магазинов ─────────────

class ShopListScreen extends StatefulWidget {
  const ShopListScreen({
    super.key,
    required this.section,
    required this.category,
    required this.shops,
    required this.place,
  });

  final ShopSection section;

  /// Подкатегория. null — весь раздел.
  final ShopCategory? category;
  final List<Shop> shops;
  final PlaceFilter place;

  @override
  State<ShopListScreen> createState() => _ShopListScreenState();
}

class _ShopListScreenState extends State<ShopListScreen> {
  late PlaceFilter _place = widget.place;

  @override
  Widget build(BuildContext context) {
    final s = widget.section;
    final c = widget.category;
    final list = findShops(
      widget.shops,
      categoryId: c?.id,
      section: s,
      regionId: _place.regionId,
      placeId: _place.placeId,
    );
    final placeChosen = _place.regionId != null || _place.placeId != null;
    return PaperScaffold(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 48),
        children: [
          _Header(c?.name ?? shopSectionTitle(s)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: _PlaceChip(place: _place, onChanged: (p) => setState(() => _place = p)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Text(shopsCount(s, list.length), style: ts(14, color: C.muted)),
          ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 32, 32, 32),
              child: Column(
                children: [
                  Ic('store', size: 40, color: C.muted),
                  const SizedBox(height: 12),
                  Text(
                    placeChosen
                        ? t('Здесь пока никого нет', 'Бул жерде азырынча эч ким жок')
                        : t('Скоро здесь появятся магазины', 'Жакында бул жерде дүкөндөр пайда болот'),
                    style: ts(17, w: 600),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    placeChosen
                        ? t('Попробуйте искать по всему Кыргызстану', 'Бүт Кыргызстан боюнча издеп көрүңүз')
                        : t('Мы добавляем проверенные магазины и пункты проката',
                            'Текшерилген дүкөндөрдү жана ижара пункттарын кошуп жатабыз'),
                    style: ts(14, h: 1.4, color: C.muted),
                    textAlign: TextAlign.center,
                  ),
                  if (placeChosen) ...[
                    const SizedBox(height: 16),
                    SecondaryButton(
                      label: t('Весь Кыргызстан', 'Бүт Кыргызстан'),
                      onTap: () => setState(() => _place = (regionId: null, placeId: null)),
                    ),
                  ],
                ],
              ),
            )
          else
            for (final shop in list)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: ShopTile(
                  shop: shop,
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ShopScreen(shop: shop))),
                ),
              ),
        ],
      ),
    );
  }
}

class _DeliveryBadge extends StatelessWidget {
  const _DeliveryBadge({required this.section});

  final ShopSection section;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: smoothDecoration(radius: 999, color: C.greenTint),
      child: Text(
        section == ShopSection.materials ? t('Доставка', 'Жеткирүү') : t('Привезут на объект', 'Объектке алып келишет'),
        style: ts(12.5, w: 600, color: C.greenText),
      ),
    );
  }
}

class ShopTile extends StatelessWidget {
  const ShopTile({super.key, required this.shop, required this.onTap});

  final Shop shop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final place = placeById(shop.districtId);
    final where = [if (place != null) place.name, if (shop.address.isNotEmpty) shop.address].join(' · ');
    return Tap(
      color: C.glass,
      radius: cardRadius,
      border: glassBorder,
      shadow: softShadow,
      lift: true,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: smoothDecoration(radius: 12, color: C.inkTint),
            child: const Center(child: Ic('store', size: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(shop.name, style: ts(17, w: 600, h: 1.25)),
                const SizedBox(height: 3),
                Text(shopCategoryNames(shop),
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(13.5, h: 1.35, color: C.muted)),
                if (where.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Ic('pin', size: 15, color: C.muted),
                      const SizedBox(width: 4),
                      Expanded(
                        child:
                            Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13.5, color: C.muted)),
                      ),
                    ],
                  ),
                ],
                if (shop.delivery) ...[
                  const SizedBox(height: 8),
                  _DeliveryBadge(section: shopSectionOf(shop)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 4),
          Ic('chevRight', size: 18, color: C.muted),
        ],
      ),
    );
  }
}

// ───────────── Карточка магазина ─────────────

class ShopScreen extends StatelessWidget {
  const ShopScreen({super.key, required this.shop});

  final Shop shop;

  Future<void> _launch(BuildContext context, Uri uri, String fallback) async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(fallback, style: ts(14, color: C.onInk))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final section = shopSectionOf(shop);
    final place = placeById(shop.districtId);
    final point = shop.point;
    final phone = formatPhone(shop.phone);
    final wa = shop.whatsapp.isEmpty ? shop.phone : shop.whatsapp;
    return PaperScaffold(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 48),
        children: [
          _Header(shop.name),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(shopCategoryNames(shop), style: ts(15, h: 1.4, color: C.muted)),
                if (shop.delivery) ...[
                  const SizedBox(height: 10),
                  Align(alignment: Alignment.centerLeft, child: _DeliveryBadge(section: section)),
                ],
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: smoothDecoration(radius: cardRadius, color: C.glass, border: glassBorder),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (place != null) _InfoRow(icon: 'pin', label: t('Где', 'Кайда'), value: placeFullName(place)),
                      if (shop.address.isNotEmpty)
                        _InfoRow(icon: 'home', label: t('Адрес', 'Дарек'), value: shop.address),
                      if (shop.hours.isNotEmpty)
                        _InfoRow(icon: 'clock', label: t('Часы работы', 'Иш убактысы'), value: shop.hours),
                      if (shop.phone.isNotEmpty)
                        _InfoRow(icon: 'phone', label: t('Телефон', 'Телефон'), value: phone, copy: shop.phone),
                    ],
                  ),
                ),
                if (point != null) ...[
                  const SizedBox(height: 16),
                  PointMap(point: point),
                ],
                if (shop.about.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(t('О компании', 'Компания жөнүндө'), style: ts(18, w: 600)),
                  const SizedBox(height: 6),
                  Text(shop.about, style: ts(15.5, h: 1.45)),
                ],
                if (shop.phone.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: PrimaryButton(
                          label: t('Позвонить', 'Чалуу'),
                          color: C.green,
                          onTap: () => _launch(context, callUri(shop.phone),
                              t('Не получилось открыть звонок. Номер: $phone', 'Чалуу ачылган жок. Номер: $phone')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SecondaryButton(
                          label: 'WhatsApp',
                          icon: 'chat',
                          onTap: () => _launch(
                            context,
                            whatsappUri(wa,
                                text: t('Здравствуйте! Пишу из приложения Usta.',
                                    'Саламатсызбы! Usta тиркемесинен жазып жатам.')),
                            t('Не получилось открыть WhatsApp. Номер: $phone', 'WhatsApp ачылган жок. Номер: $phone'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  t('Цены, наличие и доставку уточняйте у продавца. Оплата — напрямую, приложение в ней не участвует.',
                      'Бааны, бар-жогун жана жеткирүүнү сатуучудан тактаңыз. Төлөм түз жүрөт, тиркеме ага катышпайт.'),
                  style: ts(13, h: 1.4, color: C.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value, this.copy});

  final String icon;
  final String label;
  final String value;

  /// Что копировать по долгому нажатию.
  final String? copy;

  @override
  Widget build(BuildContext context) {
    final c = copy;
    return GestureDetector(
      onLongPress: c == null
          ? null
          : () {
              Clipboard.setData(ClipboardData(text: c));
              showSoon(context, t('Номер скопирован', 'Номер көчүрүлдү'));
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: Ic(icon, size: 18, color: C.muted)),
            const SizedBox(width: 10),
            SizedBox(width: 96, child: Text(label, style: ts(14, color: C.muted))),
            Expanded(child: Text(value, style: ts(15, w: 500, h: 1.35))),
          ],
        ),
      ),
    );
  }
}
