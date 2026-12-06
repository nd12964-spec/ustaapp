// Пуш-уведомления через Firebase. Работают только в Android-приложении с настоящим сервером
// и только если при сборке переданы настройки Firebase (они из google-services.json, это не секрет):
//
//   --dart-define=FIREBASE_API_KEY=... --dart-define=FIREBASE_APP_ID=...
//   --dart-define=FIREBASE_SENDER_ID=... --dart-define=FIREBASE_PROJECT_ID=...
//
// Без них приложение работает как раньше: уведомления видны только внутри, по колокольчику.

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'backend.dart';
import 'models.dart';
import 'notice_screen.dart';

const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
const _appId = String.fromEnvironment('FIREBASE_APP_ID');
const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

/// Пуши включены в этой сборке.
bool get pushAvailable =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android &&
    !isDemo &&
    _apiKey.isNotEmpty &&
    _appId.isNotEmpty &&
    _senderId.isNotEmpty &&
    _projectId.isNotEmpty;

/// Навигатор приложения: по нажатию на пуш открываем заказ с любого экрана.
final GlobalKey<NavigatorState> appNavigator = GlobalKey<NavigatorState>();

String? _token;
String? _registeredFor;

/// Запускается один раз после старта приложения.
Future<void> initPush() async {
  if (!pushAvailable) return;
  try {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: _apiKey,
        appId: _appId,
        messagingSenderId: _senderId,
        projectId: _projectId,
      ),
    );
  } catch (e) {
    debugPrint('push: firebase init failed: $e');
    return;
  }
  final m = FirebaseMessaging.instance;
  // Классический токен телефона: его принимает отправка FCM v1 в send-push. Новый способ
  // (register/onRegistered, адрес установки) переносить, когда проверим его на сервере отправки.
  // ignore: deprecated_member_use
  m.onTokenRefresh.listen((t) {
    _token = t;
    _registeredFor = null;
    _sync();
  });
  FirebaseMessaging.onMessageOpenedApp.listen(_open);
  beforeSignOut = _forget;
  auth.addListener(_sync);
  await _sync();
  // Приложение было закрыто, и его открыли нажатием на пуш.
  final first = await m.getInitialMessage();
  if (first != null) WidgetsBinding.instance.addPostFrameCallback((_) => _open(first));
}

/// Вошёл — спросить разрешение (Android 13+ показывает окно один раз) и запомнить телефон на сервере.
Future<void> _sync() async {
  final a = auth.account;
  if (a == null || !a.isComplete || _registeredFor == a.id) return;
  try {
    final m = FirebaseMessaging.instance;
    final settings = await m.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;
    // ignore: deprecated_member_use
    final t = _token ??= await m.getToken();
    if (t == null) return;
    await noticeRepo.registerDevice(t, 'android');
    _registeredFor = a.id;
  } catch (e) {
    // Нет связи или Google-сервисов на телефоне: пуши не придут, внутри приложения всё видно.
    debugPrint('push: register failed: $e');
  }
}

/// Перед выходом: этот телефон больше не получает пуши этого аккаунта.
Future<void> _forget() async {
  final t = _token;
  _registeredFor = null;
  if (t != null) await noticeRepo.unregisterDevice(t);
}

void _open(RemoteMessage msg) {
  refreshNotices();
  final kind = noticeKindNames[msg.data['kind']];
  final orderId = int.tryParse('${msg.data['order_id'] ?? ''}');
  final context = appNavigator.currentContext;
  if (kind == null || orderId == null || context == null) return;
  openNoticeTarget(
    context,
    Notice(
      id: int.tryParse('${msg.data['notice_id'] ?? ''}') ?? 0,
      kind: kind,
      orderId: orderId,
      title: msg.notification?.title ?? '',
      createdAt: DateTime.now(),
    ),
  );
}
