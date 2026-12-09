// Вход по номеру телефона: номер → код → имя и согласие на обработку данных.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'icons.dart';
import 'l10n.dart';
import 'profile_logic.dart';
import 'theme.dart';
import 'widgets.dart';

/// Пускает дальше, только если человек вошёл и заполнил имя.
/// Если нет — открывает вход. Возвращает true, когда можно продолжать.
Future<bool> ensureSignedIn(BuildContext context, {String? reason}) async {
  if (auth.account?.isComplete ?? false) return true;
  final ok = await Navigator.of(context).push<bool>(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => LoginScreen(reason: reason)),
  );
  return ok ?? false;
}

enum _Step { phone, code, name }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.reason});

  /// Зачем просим войти: «Чтобы предложить свои услуги, войдите по номеру».
  final String? reason;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _resendAfter = 60;

  late _Step _step = auth.isSignedIn ? _Step.name : _Step.phone;
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _first = TextEditingController(text: auth.account?.firstName ?? '');
  final _last = TextEditingController(text: auth.account?.lastName ?? '');
  bool _consent = auth.account?.hasConsent ?? false;

  String? _normalized;
  String? _error;
  String? _firstError;
  String? _lastError;
  bool _busy = false;
  int _wait = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on BackendFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _wait = _resendAfter);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  Future<void> _sendCode() async {
    final n = normalizeKgPhone(_phone.text);
    if (n == null) {
      setState(() => _error = t('Номер не похож на кыргызстанский. Пример: 555 123 456',
          'Бул Кыргызстандын номерине окшобойт. Мисалы: 555 123 456'));
      return;
    }
    await _run(() async {
      await auth.sendCode(n);
      _normalized = n;
      _code.clear();
      _startTimer();
      setState(() => _step = _Step.code);
    });
  }

  Future<void> _verify() async {
    final n = _normalized;
    if (n == null) return;
    if (_code.text.trim().length < 6) {
      setState(() => _error = t('Код — 6 цифр', 'Код 6 сандан турат'));
      return;
    }
    await _run(() async {
      await auth.verifyCode(n, _code.text);
      HapticFeedback.mediumImpact();
      if (auth.account?.isComplete ?? false) {
        if (mounted) Navigator.of(context).pop(true);
      } else {
        _first.text = auth.account?.firstName ?? '';
        _last.text = auth.account?.lastName ?? '';
        _consent = auth.account?.hasConsent ?? false;
        setState(() => _step = _Step.name);
      }
    });
  }

  Future<void> _saveName() async {
    setState(() {
      _firstError = validatePersonName(_first.text, field: t('имя', 'атыңызды'));
      _lastError = validatePersonName(_last.text, field: t('фамилию', 'фамилияңызды'), required: false);
      _error = _consent
          ? null
          : t('Без согласия на обработку данных мы не можем создать аккаунт',
              'Маалыматтарды иштетүүгө макулдугуңуз болбосо, аккаунт түзө албайбыз');
    });
    if (_firstError != null || _lastError != null || !_consent) return;
    await _run(() async {
      await auth.saveName(firstName: _first.text, lastName: _last.text, giveConsent: true);
      if (mounted) Navigator.of(context).pop(true);
    });
  }

  void _back() {
    if (_step == _Step.code) {
      setState(() {
        _step = _Step.phone;
        _error = null;
      });
    } else {
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, body, button, action) = switch (_step) {
      _Step.phone => (t('Вход по номеру', 'Номер менен кирүү'), _phoneStep(), t('Получить код', 'Код алуу'), _sendCode),
      _Step.code => (t('Введите код', 'Кодду жазыңыз'), _codeStep(), t('Войти', 'Кирүү'), _verify),
      _Step.name => (t('Как вас зовут', 'Атыңыз ким'), _nameStep(), t('Готово', 'Даяр'), _saveName),
    };
    return PopScope(
      canPop: _step != _Step.code,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: PaperPage(
        title: title,
        bottom: PrimaryButton(label: button, busy: _busy, onTap: action),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            body,
            if (_error case final e?) ...[const SizedBox(height: 14), ErrorText(e)],
          ],
        ),
      ),
    );
  }

  Widget _phoneStep() {
    final reason = widget.reason;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          reason ?? t('Без пароля: пришлём код подтверждения.', 'Сырсөз керек эмес: ырастоо кодун жиберебиз.'),
          style: ts(15, color: C.muted, h: 1.4),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _phone,
          autofocus: true,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumberNational],
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9 +()\-]')),
            LengthLimitingTextInputFormatter(20)
          ],
          style: ts(20, w: 500, ls: 0.5),
          onSubmitted: (_) => _sendCode(),
          decoration: inputDecoration(
            hint: '555 123 456',
            prefix: Padding(
              padding: const EdgeInsets.only(left: 16, right: 8),
              child: Text('+996', style: ts(20, w: 500, color: C.muted)),
            ),
          ).copyWith(prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0)),
        ),
        const SizedBox(height: 16),
        _Note(
          icon: 'send',
          text: isDemo
              ? t('Демо-режим: подойдёт любой номер, код всегда 123456. Сообщение никуда не отправляется.',
                  'Демо-режим: каалаган номер жарайт, код дайыма 123456. Билдирүү эч жакка жөнөтүлбөйт.')
              : t('Код придёт в Telegram. Если Telegram на этом номере нет — придёт SMS.',
                  'Код Telegram аркылуу келет. Бул номерде Telegram жок болсо, SMS келет.'),
        ),
        const SizedBox(height: 10),
        _Note(
          icon: 'shield',
          text: t(
              'Ваш номер не видят другие люди. Мастер и заказчик увидят номера друг друга, только когда заказчик выберет исполнителя.',
              'Номериңизди башка адамдар көрбөйт. Буйрутмачы аткаруучуну тандагандан кийин гана уста менен буйрутмачы бири-биринин номерин көрөт.'),
        ),
      ],
    );
  }

  Widget _codeStep() {
    final shown = formatKgPhone(_normalized ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t('Отправили код на $shown', 'Кодду $shown номерине жибердик'), style: ts(15, color: C.muted, h: 1.4)),
        const SizedBox(height: 18),
        TextField(
          controller: _code,
          autofocus: true,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          textAlign: TextAlign.center,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          style: ts(28, w: 600, ls: 10),
          onChanged: (v) {
            if (v.length == 6) _verify();
          },
          decoration: inputDecoration(hint: '••••••'),
        ),
        if (auth.demoCode case final c?) ...[
          const SizedBox(height: 12),
          _Note(icon: 'info', text: t('Демо-режим: введите $c', 'Демо-режим: $c жазыңыз')),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: SecondaryButton(
                label: _wait > 0
                    ? t('Новый код через $_wait с', 'Жаңы код $_wait сек. кийин')
                    : t('Отправить ещё раз', 'Кайра жөнөтүү'),
                onTap: _wait > 0 || _busy ? null : _sendCode,
                color: _wait > 0 ? C.muted : C.ink,
              ),
            ),
            const SizedBox(width: 10),
            SecondaryButton(label: t('Другой номер', 'Башка номер'), onTap: _busy ? null : _back),
          ],
        ),
      ],
    );
  }

  Widget _nameStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t('Имя увидят мастера и заказчики. Фамилия показывается одной буквой: «Азамат Т.»',
              'Атыңызды усталар жана буйрутмачылар көрөт. Фамилияңыздын биринчи тамгасы гана көрүнөт: «Азамат Т.»'),
          style: ts(15, color: C.muted, h: 1.4),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _first,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.givenName],
          textInputAction: TextInputAction.next,
          inputFormatters: [LengthLimitingTextInputFormatter(60)],
          style: ts(17),
          decoration: inputDecoration(label: t('Имя', 'Аты'), error: _firstError),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _last,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.familyName],
          inputFormatters: [LengthLimitingTextInputFormatter(60)],
          style: ts(17),
          decoration: inputDecoration(label: t('Фамилия (по желанию)', 'Фамилия (каалосоңуз)'), error: _lastError),
        ),
        const SizedBox(height: 18),
        Tap(
          radius: 14,
          onTap: () => setState(() => _consent = !_consent),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: _consent,
                activeColor: C.ink,
                onChanged: (v) => setState(() => _consent = v ?? false),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 11),
                  child: Text(
                    t('Согласен на обработку моих персональных данных: номера телефона и имени. ',
                            'Жеке маалыматтарымды иштетүүгө макулмун: телефон номерим жана атым. ') +
                        t('Принимаю пользовательское соглашение и политику конфиденциальности.',
                            'Колдонуучу келишимин жана купуялык саясатын кабыл алам.'),
                    style: ts(14, h: 1.4),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Tap(
              radius: 10,
              padding: const EdgeInsets.symmetric(vertical: 10),
              onTap: () => showSoon(
                  context,
                  t('Тексты соглашения и политики готовим к закрытому тесту',
                      'Келишим жана саясат тексттери жабык тестке даярдалууда')),
              child: Text(
                t('Прочитать соглашение и политику', 'Келишимди жана саясатты окуу'),
                style: ts(14, w: 600).copyWith(decoration: TextDecoration.underline),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final String icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Ic(icon, size: 18, color: C.muted)),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: ts(13.5, color: C.muted, h: 1.4))),
      ],
    );
  }
}
