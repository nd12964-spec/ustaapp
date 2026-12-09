import 'l10n.dart';

// Маскот: мастер в каске выглядывает из-за правого края экрана и реагирует на события.
//
// Клипы — анимированные WebP из Blender (assets/mascot/, см. docs/MASCOT.md и tool/encode_mascot.py).
// Каждая реакция начинается и заканчивается позой ожидания, поэтому их можно склеивать без рывков:
// выглянул → реакция → ожидание → спрятался.
//
// Правила, чтобы не раздражал:
// - одна и та же подсказка показывается один раз за запуск приложения ([key]);
// - нажатие на маскота сразу прячет его, касания мимо него проходят дальше;
// - в настройках «уменьшить движение» вместо анимации — неподвижная поза;
// - выключатель в профиле, выбор запоминается на телефоне.

import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Клипы маскота. Имя совпадает с файлом в assets/mascot/.
enum MascotClip {
  peekIn,
  idle,
  hide,
  wave,
  point,
  happy,
  think,
  sad,
  nod,
  shake,
  work,
  lookLeft,
  lookUp,
  lookDown,
  peekInBottom,
  idleBottom,
  hideBottom,
}

const _files = {
  MascotClip.peekIn: 'peek_in',
  MascotClip.idle: 'idle',
  MascotClip.hide: 'hide',
  MascotClip.wave: 'wave',
  MascotClip.point: 'point',
  MascotClip.happy: 'happy',
  MascotClip.think: 'think',
  MascotClip.sad: 'sad',
  MascotClip.nod: 'nod',
  MascotClip.shake: 'shake',
  MascotClip.work: 'work',
  MascotClip.lookLeft: 'look_left',
  MascotClip.lookUp: 'look_up',
  MascotClip.lookDown: 'look_down',
  MascotClip.peekInBottom: 'peek_in_bottom',
  MascotClip.idleBottom: 'idle_bottom',
  MascotClip.hideBottom: 'hide_bottom',
};

/// Скорость анимации относительно рендера из Blender: 1.2 — на 20% быстрее.
const mascotSpeed = 1.2;

/// Повторяются по кругу, пока их не сменят.
const _loops = {MascotClip.idle, MascotClip.work, MascotClip.idleBottom};

/// Позы, в которых маскот стоит, пока не пора спрятаться: ожидание, работа, взгляд.
const _holds = {
  MascotClip.idle,
  MascotClip.work,
  MascotClip.idleBottom,
  MascotClip.lookLeft,
  MascotClip.lookUp,
  MascotClip.lookDown,
};

/// После какой реакции куда смотреть: показал на кнопку — смотрит на неё, задумался — вверх,
/// загрустил — вниз. Остальные — обычное ожидание.
const _lookAfter = {
  MascotClip.point: MascotClip.lookLeft,
  MascotClip.think: MascotClip.lookUp,
  MascotClip.sad: MascotClip.lookDown,
};

const _bottomClips = {MascotClip.peekInBottom, MascotClip.idleBottom, MascotClip.hideBottom};

/// Откуда выглядывает.
enum MascotSide { right, bottom }

/// Что маскот делает сейчас: какой клип играет. null — спрятан.
class MascotController extends ChangeNotifier {
  MascotController._();

  static const _prefKey = 'mascot_enabled';

  bool _enabled = true;
  MascotClip? _clip;
  int _play = 0;
  final Set<String> _shown = {};
  final Queue<MascotClip> _queue = Queue();
  Timer? _stay;
  Duration _stayFor = const Duration(seconds: 4);

  bool get enabled => _enabled;
  MascotClip? get clip => _clip;

  /// Растёт при каждом новом запуске клипа: проигрыватель по нему понимает, что надо начать сначала.
  int get play => _play;

  bool get visible => _clip != null;

  MascotSide get side => _bottomClips.contains(_clip) ? MascotSide.bottom : MascotSide.right;

  bool get _hidden => _clip == null || _clip == MascotClip.hide || _clip == MascotClip.hideBottom;

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      _enabled = p.getBool(_prefKey) ?? true;
      notifyListeners();
    } catch (_) {
      // Нет доступа к настройкам телефона: маскот просто включён.
    }
  }

  Future<void> setEnabled(bool v) async {
    _enabled = v;
    if (!v) _hideNow();
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_prefKey, v);
    } catch (_) {}
  }

  /// Показать реакцию у правого края. Если маскот спрятан — сначала выглянет. [key]: такая подсказка
  /// показывается один раз за запуск. [stay] — сколько стоять после реакции перед тем, как спрятаться.
  /// [look] — куда смотреть после реакции (по умолчанию — по смыслу реакции).
  void react(
    MascotClip reaction, {
    String? key,
    Duration stay = const Duration(seconds: 4),
    MascotClip? look,
  }) {
    if (!_enabled) return;
    if (key != null && !_shown.add(key)) return;
    // Выглядывал снизу — убираем сразу: справа он появится заново.
    if (side == MascotSide.bottom) _hideNow();
    _stay?.cancel();
    _queue.clear();
    if (_hidden) _queue.add(MascotClip.peekIn);
    if (reaction != MascotClip.idle) _queue.add(reaction);
    _queue.add(look ?? _lookAfter[reaction] ?? MascotClip.idle);
    _stayFor = stay;
    if (_hidden || _holds.contains(_clip)) _next();
  }

  /// Выглянуть из-за нижнего края (над нижним меню), постоять и спрятаться. Только если маскот
  /// сейчас спрятан: справа его не перебиваем.
  void peekFromBottom({String? key, Duration stay = const Duration(seconds: 3)}) {
    if (!_enabled || !_hidden) return;
    if (key != null && !_shown.add(key)) return;
    _stay?.cancel();
    _queue
      ..clear()
      ..add(MascotClip.peekInBottom)
      ..add(MascotClip.idleBottom);
    _stayFor = stay;
    _next();
  }

  /// Работает (крутит ключ), пока не позовут [done]. Для долгих отправок.
  void working({String? key}) => react(MascotClip.work, key: key, stay: const Duration(minutes: 5));

  /// Работа закончена: короткая радость и спрятаться.
  void done() {
    if (_clip == MascotClip.work) react(MascotClip.happy, stay: const Duration(seconds: 2));
  }

  /// Спрятаться сейчас (нажали на маскота).
  void dismiss() {
    if (_hidden) return;
    _stay?.cancel();
    _queue
      ..clear()
      ..add(side == MascotSide.bottom ? MascotClip.hideBottom : MascotClip.hide);
    _next();
  }

  void _next() {
    if (_queue.isEmpty) return;
    _clip = _queue.removeFirst();
    _play++;
    if (_holds.contains(_clip)) {
      final hide = side == MascotSide.bottom ? MascotClip.hideBottom : MascotClip.hide;
      _stay = Timer(_stayFor, () {
        _queue
          ..clear()
          ..add(hide);
        _next();
      });
    }
    notifyListeners();
  }

  /// Проигрыватель сообщает, что разовый клип закончился ([play] — номер запуска).
  void clipFinished(int play) {
    if (play != _play) return;
    if (_clip == MascotClip.hide || _clip == MascotClip.hideBottom) {
      _clip = null;
      notifyListeners();
      return;
    }
    if (_queue.isEmpty) _queue.add(side == MascotSide.bottom ? MascotClip.idleBottom : MascotClip.idle);
    _next();
  }

  void _hideNow() {
    _stay?.cancel();
    _queue.clear();
    _clip = null;
  }
}

final MascotController mascot = MascotController._();

// ───────────── На экране ─────────────

/// Слой поверх всего приложения. Справа — у края экрана над нижними кнопками;
/// снизу — над нижним меню вкладок, как будто выглядывает из-за него.
/// Подключается в MaterialApp.builder.
class MascotLayer extends StatelessWidget {
  const MascotLayer({super.key, required this.child});

  final Widget child;

  /// Высота маскота у правого края.
  static const double height = 118;

  /// Ширина маскота у нижнего края (кадр 280×206).
  static const double bottomWidth = 120;

  /// Высота плавающего меню вкладок и отступ под ним (main.dart, BottomNav):
  /// из-за его верхней кромки маскот и выглядывает.
  static const double navHeight = 68;
  static const double navGap = 12;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: [
        child,
        ListenableBuilder(
          listenable: mascot,
          builder: (context, _) {
            final clip = mascot.clip;
            if (clip == null) return const SizedBox.shrink();
            final player = Semantics(
              label: t('Маскот Usta. Нажмите, чтобы спрятать', 'Usta маскоту. Жашыруу үчүн басыңыз'),
              button: true,
              child: GestureDetector(
                onTap: mascot.dismiss,
                child: _ClipPlayer(clip: clip, play: mascot.play),
              ),
            );
            if (mascot.side == MascotSide.bottom) {
              return Positioned(left: 28, bottom: math.max(pad, navGap) + navHeight, width: bottomWidth, child: player);
            }
            return Positioned(right: 0, bottom: pad + 150, height: height, child: player);
          },
        ),
      ],
    );
  }
}

/// Проигрывает один клип кадр за кадром. Кадры раскодируются по одному — памяти нужно мало.
class _ClipPlayer extends StatefulWidget {
  const _ClipPlayer({required this.clip, required this.play});

  final MascotClip clip;
  final int play;

  @override
  State<_ClipPlayer> createState() => _ClipPlayerState();
}

class _ClipPlayerState extends State<_ClipPlayer> {
  static final Map<MascotClip, Uint8List?> _bytes = {};

  ui.Codec? _codec;
  ui.Image? _frame;
  Timer? _timer;
  int _shown = 0;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(_ClipPlayer old) {
    super.didUpdateWidget(old);
    if (old.play != widget.play) _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codec?.dispose();
    _frame?.dispose();
    super.dispose();
  }

  Future<Uint8List?> _load(MascotClip c) async {
    if (_bytes.containsKey(c)) return _bytes[c];
    try {
      final data = await rootBundle.load('assets/mascot/${_files[c]}.webp');
      return _bytes[c] = data.buffer.asUint8List();
    } catch (_) {
      // Клипа ещё нет (не отрендерен): реакция пропускается.
      return _bytes[c] = null;
    }
  }

  Future<void> _start() async {
    final run = ++_run;
    final play = widget.play;
    final clip = widget.clip;
    _timer?.cancel();
    final bytes = await _load(clip);
    if (!mounted || run != _run) return;
    if (bytes == null) {
      mascot.clipFinished(play);
      return;
    }
    final codec = await ui.instantiateImageCodec(bytes);
    if (!mounted || run != _run) {
      codec.dispose();
      return;
    }
    _codec?.dispose();
    _codec = codec;
    _shown = 0;
    // «Уменьшить движение»: одна поза, без анимации.
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    await _step(run, play, clip, still: still);
  }

  Future<void> _step(int run, int play, MascotClip clip, {required bool still}) async {
    final codec = _codec;
    if (codec == null || run != _run || !mounted) return;
    final f = await codec.getNextFrame();
    if (!mounted || run != _run) {
      f.image.dispose();
      return;
    }
    setState(() {
      _frame?.dispose();
      _frame = f.image;
    });
    _shown++;
    final last = _shown >= codec.frameCount;
    // Неподвижная поза (взгляд): показали и стоим, прятать будет таймер.
    if (codec.frameCount == 1) {
      if (!_holds.contains(clip)) mascot.clipFinished(play);
      return;
    }
    if (still) {
      // Без анимации разовые клипы проходят сразу, ожидание стоит на первом кадре.
      if (!_holds.contains(clip)) mascot.clipFinished(play);
      return;
    }
    final base = f.duration == Duration.zero ? const Duration(milliseconds: 42) : f.duration;
    _timer = Timer(Duration(microseconds: (base.inMicroseconds / mascotSpeed).round()), () {
      if (last && !_loops.contains(clip) && !_holds.contains(clip)) {
        mascot.clipFinished(play);
      } else {
        _step(run, play, clip, still: false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final img = _frame;
    final bottom = _bottomClips.contains(widget.clip);
    if (img == null) {
      return bottom
          ? const SizedBox(width: MascotLayer.bottomWidth, height: MascotLayer.bottomWidth * 206 / 280)
          : const SizedBox(width: MascotLayer.height * 270 / 280, height: MascotLayer.height);
    }
    return RawImage(
      image: img,
      width: bottom ? MascotLayer.bottomWidth : null,
      height: bottom ? null : MascotLayer.height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}
