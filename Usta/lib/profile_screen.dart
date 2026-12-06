// Вкладка «Профиль»: вход, имя, анкета мастера, язык, выход и удаление аккаунта.

import 'package:flutter/material.dart';

import 'auth_screens.dart';
import 'backend.dart';
import 'catalog_screen.dart';
import 'executor_form.dart';
import 'icons.dart';
import 'listing_form.dart';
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
            if (a != null) ...[
              const SizedBox(height: 20),
              SecondaryButton(label: 'Выйти', icon: 'chevLeft', onTap: () => _signOut(context)),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () => _delete(context),
                  child: Text('Удалить аккаунт', style: ts(14, w: 600, color: const Color(0xFFC03A3A))),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              isDemo ? 'Usta 0.2 · демо-режим, данные не сохраняются' : 'Usta 0.2',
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
        title: Text('Удалить аккаунт?', style: ts(20, w: 700)),
        content: Text(
          'Удалятся имя, анкета мастера, фото работ, избранное и все ваши данные. Восстановить их будет нельзя. '
          'Войти по этому номеру потом можно, но уже как новый пользователь.',
          style: ts(15, h: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Отмена', style: ts(15, w: 600))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Удалить навсегда', style: ts(15, w: 600, color: const Color(0xFFC03A3A))),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    try {
      await auth.deleteAccount();
      favorites.clear();
      if (context.mounted) showSoon(context, 'Аккаунт удалён');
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
        Text('Профиль', style: ts(26, w: 700, ls: -0.5)),
        const SizedBox(height: 8),
        Text(
          'Смотреть мастеров можно без входа. Чтобы создать заказ или предложить свои услуги, войдите по номеру телефона.',
          style: ts(15, color: C.muted, h: 1.4),
        ),
        const SizedBox(height: 16),
        PrimaryButton(label: 'Войти по номеру', onTap: () => ensureSignedIn(context)),
        const SizedBox(height: 10),
        SecondaryButton(label: 'Я мастер — предложить услуги', onTap: () => openExecutorForm(context)),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.a});

  final Account a;

  @override
  Widget build(BuildContext context) {
    final name = a.fullName.isEmpty ? 'Без имени' : a.fullName;
    return Row(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(color: C.ink, shape: BoxShape.circle),
          child: Center(
            child: Text(
              name.characters.first.toUpperCase(),
              style: ts(24, w: 600, color: C.white),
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
          tooltip: 'Изменить имя',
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
              Expanded(child: Text('Предложить свои услуги', style: ts(17, w: 600))),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Для мастеров и бригад. Заполните анкету, и заказчики увидят вас в каталоге, а вам будут приходить заказы.',
            style: ts(14, color: C.muted, h: 1.4),
          ),
          const SizedBox(height: 14),
          PrimaryButton(label: 'Заполнить анкету', onTap: () => openExecutorForm(context)),
        ],
      );
    }
    return _Card(
      children: [
        Row(
          children: [
            const Ic('tool', size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text('Анкета мастера', style: ts(17, w: 600))),
            if (e.isVerified) const VerifiedBadge(),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: e.isActive,
          activeThumbColor: C.white,
          activeTrackColor: C.green,
          onChanged: (v) => _toggle(context, v),
          title: Text('Видна в каталоге', style: ts(15, w: 500)),
          subtitle: Text(
            e.isActive ? 'Заказчики видят вас, заказы приходят' : 'Скрыта: вас не видно, заказы не приходят',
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
                const Ic('shield', size: 18, color: C.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Значок «Проверенный мастер» поднимает вас выше в каталоге. Проверку документов добавим скоро.',
                    style: ts(13.5, color: C.muted, h: 1.4),
                  ),
                ),
              ],
            ),
          ),
        PrimaryButton(label: 'Заказы для меня', onTap: () => openFeed(context)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: SecondaryButton(label: 'Мои отклики', onTap: () => openMyResponses(context))),
            const SizedBox(width: 10),
            Expanded(child: SecondaryButton(label: 'Мои объявления', onTap: () => openMyListings(context))),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: SecondaryButton(label: 'Изменить анкету', onTap: () => openExecutorForm(context))),
            const SizedBox(width: 10),
            Expanded(child: SecondaryButton(label: 'Как меня видят', onTap: () => _preview(context))),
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
    Widget row(String label, {bool selected = false, String? note}) => Tap(
          minHeight: 48,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          onTap: selected ? null : () => showSoon(context, 'Кыргызский интерфейс добавим на неделе 4'),
          child: Row(
            children: [
              Expanded(child: Text(label, style: ts(15, w: selected ? 600 : 400))),
              if (note != null) Text(note, style: ts(13, color: C.muted)),
              if (selected) const Ic('check', size: 20, stroke: 2.4),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Ic('globe', size: 20),
            const SizedBox(width: 8),
            Text('Язык', style: ts(16, w: 600)),
          ],
        ),
        const SizedBox(height: 6),
        row('Русский', selected: true),
        row('Кыргызча', note: 'скоро'),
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
      decoration: BoxDecoration(
        color: C.glass,
        borderRadius: BorderRadius.circular(cardRadius),
        border: glassBorder,
        boxShadow: softShadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
