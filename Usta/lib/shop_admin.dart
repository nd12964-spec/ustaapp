// Админка → «Магазины»: список, скрыть/вернуть, форма добавления и правки, удаление.
// Права проверяет сервер (admin_* в базе), экран — только удобство.

import 'package:flutter/material.dart';

import 'backend.dart';
import 'geo.dart';
import 'icons.dart';
import 'kg_map.dart';
import 'l10n.dart';
import 'models.dart';
import 'place_picker.dart';
import 'profile_logic.dart' show formatKgPhone;
import 'shop_logic.dart';
import 'theme.dart';
import 'widgets.dart';

class ShopsAdminTab extends StatefulWidget {
  const ShopsAdminTab({super.key});

  @override
  State<ShopsAdminTab> createState() => _ShopsAdminTabState();
}

class _ShopsAdminTabState extends State<ShopsAdminTab> {
  late Future<List<Shop>> _future = shopRepo.adminShops();

  void _reload() => setState(() => _future = shopRepo.adminShops());

  Future<void> _edit([Shop? s]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ShopFormScreen(initial: s == null ? const ShopDraft() : ShopDraft.of(s))),
    );
    if (saved == true) _reload();
  }

  Future<void> _setActive(Shop s, bool active) async {
    try {
      await shopRepo.setActive(s.id, active);
      if (mounted) {
        showSoon(
            context, active ? t('Магазин снова виден', 'Дүкөн кайра көрүнөт') : t('Магазин скрыт', 'Дүкөн жашырылды'));
      }
    } on BackendFailure catch (e) {
      if (mounted) showSoon(context, e.message);
    }
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Shop>>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(snap.error is BackendFailure ? '${snap.error}' : t('Не загрузилось', 'Жүктөлгөн жок'),
                      style: ts(15, color: C.muted), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  SecondaryButton(label: t('Повторить', 'Кайталоо'), onTap: _reload),
                ],
              ),
            ),
          );
        }
        final list = snap.data;
        if (list == null) return Center(child: CircularProgressIndicator(color: C.ink));
        return RefreshIndicator(
          color: C.ink,
          onRefresh: () async {
            _reload();
            await _future;
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              PrimaryButton(label: t('Добавить магазин', 'Дүкөн кошуу'), onTap: () => _edit()),
              const SizedBox(height: 8),
              Text(
                  t('Магазины и пункты проката видны в разделах «Стройматериалы» и «Аренда». Скрытый магазин пропадает оттуда, данные остаются.',
                      'Дүкөндөр жана ижара пункттары «Курулуш материалдары» жана «Ижара» бөлүмдөрүндө көрүнөт. Жашырылган дүкөн ал жерден жоголот, маалыматтар сакталат.'),
                  style: ts(13, color: C.muted, h: 1.35)),
              const SizedBox(height: 10),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 32),
                  child: Text(t('Магазинов пока нет', 'Азырынча дүкөн жок'),
                      style: ts(15, color: C.muted), textAlign: TextAlign.center),
                ),
              for (final s in list) ...[
                Tap(
                  color: C.glass,
                  radius: 16,
                  border: glassBorder,
                  padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                  onTap: () => _edit(s),
                  semanticLabel: t('Изменить ${s.name}', '${s.name} өзгөртүү'),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.name, style: ts(15.5, w: 600, color: s.isActive ? C.ink : C.muted)),
                            const SizedBox(height: 2),
                            Text(
                              [placeById(s.districtId)?.name ?? '', shopCategoryNames(s)].join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: ts(12.5, h: 1.3, color: C.muted),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: s.isActive,
                        activeThumbColor: C.pure,
                        activeTrackColor: C.greenMark,
                        onChanged: (v) => _setActive(s, v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );
      },
    );
  }
}

// ───────────── Форма магазина ─────────────

class ShopFormScreen extends StatefulWidget {
  const ShopFormScreen({super.key, required this.initial});

  final ShopDraft initial;

  @override
  State<ShopFormScreen> createState() => _ShopFormScreenState();
}

class _ShopFormScreenState extends State<ShopFormScreen> {
  late ShopDraft _d = widget.initial;
  late final _name = TextEditingController(text: _d.name);
  late final _address = TextEditingController(text: _d.address);
  late final _phone = TextEditingController(text: _d.phone.isEmpty ? '' : formatKgPhone(_d.phone));
  late final _wa = TextEditingController(text: _d.whatsapp.isEmpty ? '' : formatKgPhone(_d.whatsapp));
  late final _hours = TextEditingController(text: _d.hours);
  late final _about = TextEditingController(text: _d.about);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _address, _phone, _wa, _hours, _about]) {
      c.dispose();
    }
    super.dispose();
  }

  ShopDraft get _current => _d.copyWith(
        name: _name.text,
        address: _address.text,
        phone: _phone.text,
        whatsapp: _wa.text,
        hours: _hours.text,
        about: _about.text,
      );

  Future<void> _save() async {
    final d = _current;
    final p = d.problem;
    if (p != null) {
      setState(() => _error = p);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await shopRepo.save(d);
      if (!mounted) return;
      showSoon(context, d.id == null ? t('Магазин добавлен', 'Дүкөн кошулду') : t('Сохранено', 'Сакталды'));
      Navigator.of(context).pop(true);
    } on BackendFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final id = _d.id;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.white,
        title: Text(t('Удалить «${_d.name}»?', '«${_d.name}» өчүрүлсүнбү?'), style: ts(20, w: 700)),
        content: Text(
            t('Магазин удалится совсем, вернуть его нельзя. Если нужно временно убрать — лучше скройте его переключателем.',
                'Дүкөн биротоло өчөт, кайтаруу мүмкүн эмес. Убактылуу алып салуу керек болсо, которгуч менен жашырыңыз.'),
            style: ts(15, h: 1.4)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Отмена', 'Жокко чыгаруу'), style: ts(15, w: 600))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('Удалить', 'Өчүрүү'), style: ts(15, w: 600, color: C.red))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await shopRepo.delete(id);
      if (!mounted) return;
      showSoon(context, t('Магазин удалён', 'Дүкөн өчүрүлдү'));
      Navigator.of(context).pop(true);
    } on BackendFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _pickCity() async {
    final id = await pickPlace(context, current: _d.districtId);
    if (id != null) {
      setState(() {
        _d = _current.copyWith(districtId: id);
        _error = null;
      });
    }
  }

  Future<void> _pickPoint() async {
    final city = _d.districtId == null ? null : placeById(_d.districtId!);
    final r = await pickPoint(context, initial: _d.point, city: city);
    if (r == null || !mounted) return;
    setState(() {
      var d = _current.copyWith(point: () => r.point);
      final p = r.point;
      if (d.districtId == null && p != null) {
        final near = nearestPlace(p.lat, p.lng);
        if (near != null) d = d.copyWith(districtId: near.id);
      }
      _d = d;
      _error = null;
    });
  }

  void _toggle(int id) {
    final ids = {..._d.categoryIds};
    if (!ids.remove(id)) ids.add(id);
    setState(() {
      _d = _current.copyWith(categoryIds: ids);
      _error = null;
    });
  }

  Widget _field(TextEditingController c, String label,
      {String? hint, int maxLines = 1, int? maxLength, TextInputType? keyboard}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        maxLines: maxLines,
        minLines: 1,
        maxLength: maxLength,
        keyboardType: keyboard,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        style: ts(16),
        decoration: inputDecoration(label: label, hint: hint),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final city = _d.districtId == null ? null : placeById(_d.districtId!);
    final point = _d.point;
    return PaperPage(
      title: _d.id == null ? t('Новый магазин', 'Жаңы дүкөн') : t('Магазин', 'Дүкөн'),
      trailing: _d.id == null
          ? null
          : IconButton(
              tooltip: t('Удалить', 'Өчүрүү'),
              icon: Ic('close', size: 22, color: C.red),
              onPressed: _busy ? null : _delete,
            ),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error case final e?) ...[ErrorText(e), const SizedBox(height: 8)],
          PrimaryButton(label: t('Сохранить', 'Сактоо'), busy: _busy, onTap: _busy ? null : _save),
        ],
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          FormBlock(
            title: t('Название и контакты', 'Аталышы жана байланыш'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field(_name, t('Название', 'Аталышы'), maxLength: ShopDraft.maxName),
                _field(_phone, t('Телефон', 'Телефон'), hint: '+996 555 123 456', keyboard: TextInputType.phone),
                _field(_wa, t('WhatsApp, если другой номер', 'WhatsApp, башка номер болсо'),
                    hint: t('Пусто — тот же номер', 'Бош — ошол эле номер'), keyboard: TextInputType.phone),
                _field(_hours, t('Часы работы', 'Иш убактысы'),
                    hint: t('Пн–Сб 9:00–18:00', 'Дш–Иш 9:00–18:00'), maxLength: ShopDraft.maxHours),
              ],
            ),
          ),
          FormBlock(
            title: t('Что продаёт или сдаёт', 'Эмне сатат же ижарага берет'),
            subtitle: t('Можно выбрать несколько', 'Бир нечесин тандаса болот'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final section in ShopSection.values)
                  for (final g in shopGroupsOf(section)) ...[
                    Text(g.name, style: ts(14, w: 600, color: C.muted)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in shopCategoriesOf(g.id))
                          PickChip(
                            label: c.name,
                            icon: c.icon,
                            selected: _d.categoryIds.contains(c.id),
                            onTap: () => _toggle(c.id),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
              ],
            ),
          ),
          FormBlock(
            title: t('Где находится', 'Кайда жайгашкан'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SecondaryButton(
                  label: city == null ? t('Выбрать город', 'Шаарды тандоо') : placeFullName(city),
                  icon: 'pin',
                  onTap: _pickCity,
                ),
                const SizedBox(height: 12),
                _field(_address, t('Адрес', 'Дарек'),
                    hint: t('ул. Ауэзова, 1/2', 'Ауэзов көч., 1/2'), maxLength: ShopDraft.maxAddress),
                if (point != null) ...[
                  PointMap(point: point, height: 150, showOpen: false),
                  const SizedBox(height: 10),
                ],
                SecondaryButton(
                  label: point == null
                      ? t('Указать на карте', 'Картадан көрсөтүү')
                      : t('Изменить точку', 'Чекитти өзгөртүү'),
                  icon: point == null ? 'pin' : 'edit',
                  onTap: _pickPoint,
                ),
              ],
            ),
          ),
          FormBlock(
            title: t('Описание', 'Сүрөттөмө'),
            subtitle: t('Ассортимент, цены «от», условия аренды и залога',
                'Ассортимент, баасы «баштап», ижара жана күрөө шарттары'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field(_about, t('Описание', 'Сүрөттөмө'), maxLines: 5, maxLength: ShopDraft.maxAbout),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _d.delivery,
                  activeThumbColor: C.pure,
                  activeTrackColor: C.greenMark,
                  title: Text(t('Есть доставка на объект', 'Объектке жеткирүү бар'), style: ts(16)),
                  onChanged: (v) => setState(() => _d = _current.copyWith(delivery: v)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
