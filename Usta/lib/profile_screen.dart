// Вкладка «Профиль»: вход, имя, анкета мастера, язык, выход и удаление аккаунта.

import 'package:flutter/material.dart';

import 'admin_screens.dart';
import 'appearance.dart';
import 'auth_screens.dart';
import 'backend.dart';
import 'catalog_screen.dart';
import 'executor_form.dart';
import 'icons.dart';
import 'l10n.dart';
import 'listing_form.dart';
import 'mascot.dart';
import 'models.dart';
import 'profile_logic.dart';
import 'response_screens.dart';
import 'theme.dart';
import 'widgets.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([auth, myExecutor]),
      builder: (context, _) {
        final a = auth.account;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
          children: [
            if (a == null) const _SignedOut() else _Header(a: a),
            const SizedBox(height: 16),
            if (a != null) ...[
              const _ExecutorCard(),
              const SizedBox(height: 12),
            ],
            const _Card(children: [_LanguageBlock()]),
            const SizedBox(height: 12),
            const _Card(children: [_AppearancePicker(), SizedBox(height: 14), _MascotSwitch()]),
            if (a?.isAdmin ?? false) ...[
              const SizedBox(height: 12),
              _Card(
                children: [
                  Row(
                    children: [
                      const Ic('shield', size: 22),
                      const SizedBox(width: 10),
                      Expanded(child: Text(t('Администратор', 'Администратор'), style: ts(17, w: 600))),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                      t('Сводка, жалобы, блокировка, скрытие заказов, категории, магазины.',
                          'Жыйынтык, даттануулар, бөгөттөө, буйрутмаларды жашыруу, категориялар, дүкөндөр.'),
                      style: ts(14, color: C.muted, h: 1.4)),
                  const SizedBox(height: 12),
                  PrimaryButton(label: t('Открыть админку', 'Админ панелди ачуу'), onTap: () => openAdmin(context)),
                ],
              ),
            ],
            if (a != null) ...[
              const SizedBox(height: 20),
              SecondaryButton(label: t('Выйти', 'Чыгуу'), icon: 'chevLeft', onTap: () => _signOut(context)),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () => _delete(context),
                  child: Text(t('Удалить аккаунт', 'Аккаунтту өчүрүү'), style: ts(14, w: 600, color: C.red)),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              isDemo
                  ? t('Usta 0.2 · демо-режим, данные не сохраняются', 'Usta 0.2 · демо режим, маалыматтар сакталбайт')
                  : 'Usta 0.2',
              textAlign: TextAlign.center,
              style: ts(13, color: C.muted),
            ),
          ],
        );
      },
    );
  }

  Future<void> _signOut(BuildContext context) async {
    try {
      await auth.signOut();
    } on BackendFailure catch (e) {
      if (context.mounted) showSoon(context, e.message);
    }
  }

  Future<void> _delete(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.white,
        title: Text(t('Удалить аккаунт?', 'Аккаунтту өчүрөсүзбү?'), style: ts(20, w: 700)),
        content: Text(
          t('Удалятся имя, анкета мастера, фото работ, избранное и все ваши данные. Восстановить их будет нельзя. ',
                  'Атыңыз, уста анкетаңыз, иштердин сүрөттөрү, тандалмалар жана бардык маалыматыңыз өчүрүлөт. Аларды калыбына келтирүү мүмкүн эмес. ') +
              t('Войти по этому номеру потом можно, но уже как новый пользователь.',
                  'Кийин бул номер менен кире аласыз, бирок жаңы колдонуучу катары.'),
          style: ts(15, h: 1.4),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Отмена', 'Жокко чыгаруу'), style: ts(15, w: 600))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Удалить навсегда', 'Биротоло өчүрүү'), style: ts(15, w: 600, color: C.red)),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    try {
      await auth.deleteAccount();
      favorites.clear();
      if (context.mounted) showSoon(context, t('Аккаунт удалён', 'Аккаунт өчүрүлдү'));
    } on BackendFailure catch (e) {
      if (context.mounted) showSoon(context, e.message);
    }
  }
}

class _SignedOut extends StatelessWidget {
  const _SignedOut();

  @override
  Widget build(BuildContext context) {
    return _Card(
      children: [
        Text(t('Профиль', 'Профиль'), style: ts(26, w: 700, ls: -0.5)),
        const SizedBox(height: 8),
        Text(
          t('Смотреть мастеров можно без входа. Чтобы создать заказ или предложить свои услуги, войдите по номеру телефона.',
              'Усталарды кирбей эле көрсөңүз болот. Буйрутма түзүү же кызматыңызды сунуштоо үчүн телефон номериңиз менен кириңиз.'),
          style: ts(15, color: C.muted, h: 1.4),
        ),
        const SizedBox(height: 16),
        PrimaryButton(label: t('Войти по номеру', 'Номер менен кирүү'), onTap: () => ensureSignedIn(context)),
        const SizedBox(height: 10),
        SecondaryButton(
            label: t('Я мастер — предложить услуги', 'Мен устамын — кызмат сунуштоо'),
            onTap: () => openExecutorForm(context)),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.a});

  final Account a;

  @override
  Widget build(BuildContext context) {
    final name = a.fullName.isEmpty ? t('Без имени', 'Аты жок') : a.fullName;
    return Row(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: C.ink, shape: BoxShape.circle),
          child: Center(
            child: Text(
              name.characters.first.toUpperCase(),
              style: ts(24, w: 600, color: C.onInk),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: ts(22, w: 700), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(formatKgPhone(a.phone), style: ts(14, color: C.muted)),
            ],
          ),
        ),
        IconButton(
          tooltip: t('Изменить имя', 'Атын өзгөртүү'),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const LoginScreen())),
          icon: const Ic('edit', size: 22),
        ),
      ],
    );
  }
}

class _ExecutorCard extends StatelessWidget {
  const _ExecutorCard();

  Future<void> _preview(BuildContext context) async {
    final e = myExecutor.value;
    if (e == null) return;
    try {
      final data = await loadCatalog();
      if (context.mounted) openExecutor(context, data, e);
    } on BackendFailure catch (err) {
      if (context.mounted) showSoon(context, err.message);
    }
  }

  Future<void> _toggle(BuildContext context, bool v) async {
    try {
      await executorRepo.setActive(v);
      await refreshMyExecutor();
    } on BackendFailure catch (err) {
      if (context.mounted) showSoon(context, err.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Карточка следит за анкетой сама: она const, и перерисовка профиля её не задевает.
    return ValueListenableBuilder<Executor?>(
      valueListenable: myExecutor,
      builder: (context, e, _) => _content(context, e),
    );
  }

  Widget _content(BuildContext context, Executor? e) {
    if (e == null) {
      return _Card(
        children: [
          Row(
            children: [
              const Ic('tool', size: 22),
              const SizedBox(width: 10),
              Expanded(child: Text(t('Предложить свои услуги', 'Кызматыңызды сунуштаңыз'), style: ts(17, w: 600))),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            t('Для мастеров и бригад. Заполните анкету, и заказчики увидят вас в каталоге, а вам будут приходить заказы.',
                'Усталар жана бригадалар үчүн. Анкетаны толтуруңуз, буйрутмачылар сизди каталогдон көрүшөт, сизге буйрутмалар келет.'),
            style: ts(14, color: C.muted, h: 1.4),
          ),
          const SizedBox(height: 14),
          PrimaryButton(label: t('Заполнить анкету', 'Анкета толтуруу'), onTap: () => openExecutorForm(context)),
        ],
      );
    }
    return _Card(
      children: [
        Row(
          children: [
            const Ic('tool', size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(t('Анкета мастера', 'Уста анкетасы'), style: ts(17, w: 600))),
            if (e.isVerified) const VerifiedBadge(),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: e.isActive,
          activeThumbColor: C.pure,
          activeTrackColor: C.greenMark,
          onChanged: (v) => _toggle(context, v),
          title: Text(t('Видна в каталоге', 'Каталогдо көрүнөт'), style: ts(15, w: 500)),
          subtitle: Text(
            e.isActive
                ? t('Заказчики видят вас, заказы приходят', 'Буйрутмачылар сизди көрөт, буйрутмалар келет')
                : t('Скрыта: вас не видно, заказы не приходят', 'Жашырылган: сиз көрүнбөйсүз, буйрутмалар келбейт'),
            style: ts(13.5, color: C.muted),
          ),
        ),
        const DashedDivider(),
        const SizedBox(height: 12),
        if (!e.isVerified)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Ic('shield', size: 18, color: C.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t('Значок «Проверенный мастер» поднимает вас выше в каталоге. Проверку документов добавим скоро.',
                        '«Текшерилген уста» белгиси сизди каталогдо жогору көтөрөт. Документтерди текшерүүнү жакында кошобуз.'),
                    style: ts(13.5, color: C.muted, h: 1.4),
                  ),
                ),
              ],
            ),
          ),
        PrimaryButton(label: t('Заказы для меня', 'Мага буйрутмалар'), onTap: () => openFeed(context)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
                child: SecondaryButton(
                    label: t('Мои отклики', 'Менин сунуштарым'), onTap: () => openMyResponses(context))),
            const SizedBox(width: 10),
            Expanded(
                child: SecondaryButton(
                    label: t('Мои объявления', 'Менин жарыяларым'), onTap: () => openMyListings(context))),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
                child: SecondaryButton(
                    label: t('Изменить анкету', 'Анкетаны өзгөртүү'), onTap: () => openExecutorForm(context))),
            const SizedBox(width: 10),
            Expanded(
                child:
                    SecondaryButton(label: t('Как меня видят', 'Мени кантип көрүшөт'), onTap: () => _preview(context))),
          ],
        ),
      ],
    );
  }
}

class _LanguageBlock extends StatelessWidget {
  const _LanguageBlock();

  @override
  Widget build(BuildContext context) {
    Widget row(Lang l) {
      final selected = lang == l;
      return Semantics(
        selected: selected,
        child: Tap(
          minHeight: 48,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          onTap: selected ? null : () => language.set(l),
          child: Row(
            children: [
              Expanded(child: Text(langNames[l]!, style: ts(15, w: selected ? 600 : 400))),
              if (selected) const Ic('check', size: 20, stroke: 2.4),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Ic('globe', size: 20),
            const SizedBox(width: 8),
            Text(t('Язык', 'Тил'), style: ts(16, w: 600)),
          ],
        ),
        const SizedBox(height: 6),
        row(Lang.ru),
        row(Lang.ky),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: smoothDecoration(radius: cardRadius, color: C.glass, border: glassBorder, shadows: softShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// Светлая или тёмная тема. «Как в телефоне» — следует за настройкой телефона.
class _AppearancePicker extends StatelessWidget {
  const _AppearancePicker();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appearance,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('Тема', 'Тема'), style: ts(16, w: 500)),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final m in AppearanceMode.values) ...[
                if (m != AppearanceMode.values.first) const SizedBox(width: 8),
                Expanded(
                  child: ChoicePill(
                    label: appearanceLabels[m]!,
                    selected: appearance.mode == m,
                    onTap: () => appearance.setMode(m),
                  ),
                ),
              ],
            ],
          ),
          if (appearance.mode == AppearanceMode.system) ...[
            const SizedBox(height: 8),
            Text(t('Как в настройках телефона', 'Телефондун жөндөөлөрүндөгүдөй'), style: ts(13.5, color: C.muted)),
          ],
        ],
      ),
    );
  }
}

class _MascotSwitch extends StatelessWidget {
  const _MascotSwitch();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: mascot,
      builder: (context, _) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: mascot.enabled,
        activeThumbColor: C.pure,
        activeTrackColor: C.greenMark,
        onChanged: (v) {
          mascot.setEnabled(v);
          if (v) mascot.react(MascotClip.wave);
        },
        title: Text(t('Маскот-помощник', 'Маскот-жардамчы'), style: ts(16, w: 500)),
        subtitle: Text(
          mascot.enabled
              ? t('Выглядывает с подсказками и радуется вместе с вами',
                  'Кеңештер менен көрүнүп, сиз менен бирге кубанат')
              : t('Выключен: подсказок и анимаций нет', 'Өчүк: кеңештер жана анимациялар жок'),
          style: ts(13.5, color: C.muted),
        ),
      ),
    );
  }
}
