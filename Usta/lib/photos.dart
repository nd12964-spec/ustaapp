// Фото работ на экране: миниатюра, просмотр во весь экран, выбор с телефона.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'backend.dart';
import 'icons.dart';
import 'l10n.dart';
import 'models.dart';
import 'photo_logic.dart';
import 'theme.dart';
import 'widgets.dart';

/// Картинка с сервера. На телефоне просмотренное хранится в памяти устройства и после перезапуска
/// не скачивается заново (до 200 файлов, лишние удаляются сами). В браузере это делает сам браузер.
ImageProvider _remote(String url, [String? key]) =>
    kIsWeb ? NetworkImage(url) : CachedNetworkImageProvider(url, cacheKey: key == null || key.isEmpty ? null : key);

/// Миниатюра. Пока грузится или если не загрузилась, на её месте штриховка с иконкой.
class WorkPhotoThumb extends StatelessWidget {
  const WorkPhotoThumb({super.key, required this.photo, required this.icon, this.iconSize = 24, this.large = false});

  /// null — фото нет, показать только штриховку.
  final WorkPhoto? photo;
  final String icon;
  final double iconSize;

  /// Показать большую копию: для фото во всю ширину экрана маленькая будет мутной.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final fallback = PhotoBox(height: double.infinity, icon: icon, iconSize: iconSize);
    final p = photo;
    if (p == null) return fallback;
    if ((large ? p.bytes ?? p.thumbBytes : p.thumbBytes ?? p.bytes) case final b?) {
      return Image.memory(b, fit: BoxFit.cover, width: double.infinity, height: double.infinity);
    }
    final url = large ? p.url ?? p.thumbUrl : p.thumbUrl ?? p.url;
    if (url == null) return fallback;
    return Image(
      image: _remote(url, url == p.url ? p.path : thumbPath(p.path)),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : fallback,
      errorBuilder: (_, __, ___) => fallback,
    );
  }
}

void openPhotos(BuildContext context, List<WorkPhoto> photos, int index) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => PhotoViewer(photos: photos, initial: index)),
  );
}

/// Просмотр во весь экран: листать в стороны, увеличивать двумя пальцами.
class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.photos, required this.initial});

  final List<WorkPhoto> photos;
  final int initial;

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final _page = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  /// Пока фото увеличено, палец двигает его, а не листает.
  bool _zoomed = false;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _preloadNext();
  }

  /// Заранее качает следующее фото, но только когда текущее уже готово: иначе они делят интернет.
  Future<void> _preloadNext() async {
    final at = _index;
    for (final i in [at, at + 1]) {
      if (!mounted || _index != at || i >= widget.photos.length) return;
      final p = widget.photos[i];
      if (p.bytes == null && p.url != null) {
        await precacheImage(_remote(p.url!, p.path), context, onError: (_, __) {});
      }
    }
  }

  void _turn(int step) => _page.animateToPage(
        _index + step,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );

  @override
  Widget build(BuildContext context) {
    final n = widget.photos.length;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: t('Закрыть', 'Жабуу'),
                  icon: Ic('close', size: 24, color: C.pure),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const Spacer(),
                if (n > 1) ...[
                  IconButton(
                    tooltip: t('Предыдущее фото', 'Мурунку сүрөт'),
                    icon: Ic('chevLeft', size: 24, color: _index > 0 ? C.pure : Colors.white24),
                    onPressed: _index > 0 ? () => _turn(-1) : null,
                  ),
                  Text(t('${_index + 1} из $n', '${_index + 1} / $n'), style: ts(15, w: 500, color: C.pure)),
                  IconButton(
                    tooltip: t('Следующее фото', 'Кийинки сүрөт'),
                    icon: Ic('chevRight', size: 24, color: _index < n - 1 ? C.pure : Colors.white24),
                    onPressed: _index < n - 1 ? () => _turn(1) : null,
                  ),
                ],
              ],
            ),
            Expanded(
              child: PageView.builder(
                controller: _page,
                physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
                itemCount: n,
                onPageChanged: (i) {
                  setState(() {
                    _index = i;
                    _zoomed = false;
                  });
                  _preloadNext();
                },
                itemBuilder: (_, i) => _ZoomablePhoto(
                  photo: widget.photos[i],
                  onZoom: (z) {
                    if (z != _zoomed) setState(() => _zoomed = z);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({required this.photo, required this.onZoom});

  final WorkPhoto photo;
  final ValueChanged<bool> onZoom;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> {
  final _t = TransformationController();

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photo;
    final error = Center(
      child: Text(t('Фото не загрузилось. Проверьте интернет', 'Сүрөт жүктөлгөн жок. Интернетти текшериңиз'),
          style: ts(15, color: Colors.white70)),
    );
    final Widget image;
    if (p.bytes case final b?) {
      image = Image.memory(b, fit: BoxFit.contain);
    } else if (p.url case final url?) {
      image = Image(
        image: _remote(url, p.path),
        fit: BoxFit.contain,
        // Пока едет большое фото, показываем маленькое: оно обычно уже загружено в карточке.
        frameBuilder: (_, child, frame, sync) => sync || frame != null
            ? child
            : Stack(
                fit: StackFit.expand,
                children: [
                  if (p.thumbUrl case final t?)
                    Image(
                        image: _remote(t, thumbPath(p.path)),
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox()),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(color: C.pure, strokeWidth: 2.5),
                      ),
                    ),
                  ),
                ],
              ),
        errorBuilder: (_, __, ___) => error,
      );
    } else {
      image = error;
    }
    return InteractiveViewer(
      transformationController: _t,
      maxScale: 4,
      onInteractionEnd: (_) => widget.onZoom(_t.value.getMaxScaleOnAxis() > 1.01),
      child: SizedBox.expand(child: image),
    );
  }
}

/// Что получилось после выбора: готовые фото и сколько файлов не подошло.
class PickedPhotos {
  const PickedPhotos(this.photos, {this.failed = 0, this.skipped = 0, this.max = maxPhotos});

  final List<PreparedPhoto> photos;

  /// Не открылись как картинка.
  final int failed;

  /// Не поместились в предел.
  final int skipped;
  final int max;

  String? get note {
    if (skipped > 0)
      return t('Можно добавить не больше $max фото. Лишние не взяли: $skipped',
          'Эң көп $max сүрөт кошууга болот. Ашыктары алынган жок: $skipped');
    if (failed > 0)
      return t('Не удалось открыть файлов: $failed. Попробуйте другие фото',
          'Ачылбаган файлдар: $failed. Башка сүрөттөрдү тандаңыз');
    return null;
  }
}

/// Открыть галерею телефона и подготовить выбранное. [room] — сколько ещё можно добавить.
Future<PickedPhotos> pickPhotos(int room, {int max = maxPhotos}) async {
  final files = await ImagePicker().pickMultiImage(
    maxWidth: photoSide.toDouble(),
    maxHeight: photoSide.toDouble(),
    imageQuality: 90,
    limit: room >= 2 ? room : null,
    requestFullMetadata: false,
  );
  final out = <PreparedPhoto>[];
  var failed = 0;
  // По одному: на недорогом телефоне десять снимков сразу не поместятся в память.
  for (final f in files.take(room)) {
    PreparedPhoto? p;
    try {
      final bytes = await f.readAsBytes();
      p = await compute(preparePhoto, bytes);
    } catch (_) {
      p = null;
    }
    if (p == null) {
      failed++;
    } else {
      out.add(p);
    }
  }
  return PickedPhotos(out, failed: failed, skipped: files.length > room ? files.length - room : 0, max: max);
}

/// Фото в форме до сохранения: что уже на сервере, что добавили, что убрали.
/// На сервер изменения уходят только в [sync], когда человек нажал «Сохранить».
class PhotoDraft {
  PhotoDraft(List<WorkPhoto> initial, {this.max = maxPhotos}) : photos = List.of(initial);

  final int max;

  /// Фото на экране по порядку. У новых id отрицательный, а файл лежит в [_fresh].
  final List<WorkPhoto> photos;
  final Map<int, PreparedPhoto> _fresh = {};

  /// Убраны с экрана, но с сервера удалятся только при сохранении.
  final List<WorkPhoto> _removed = [];
  int _counter = 0;

  int get room => max - photos.length;
  int get pending => _fresh.length;
  bool get hasChanges => _fresh.isNotEmpty || _removed.isNotEmpty;

  void add(List<PreparedPhoto> picked) {
    for (final p in picked.take(room)) {
      final id = -(++_counter);
      _fresh[id] = p;
      photos.add(WorkPhoto(id: id, bytes: p.full, thumbBytes: p.thumb));
    }
  }

  void removeAt(int i) {
    final p = photos.removeAt(i);
    if (_fresh.remove(p.id) == null) _removed.add(p);
  }

  /// Удаляет убранное и отправляет новое по три фото сразу: быстрее, чем по одному,
  /// и не забивает слабый интернет. Что уже получилось, при повторе второй раз не делается.
  /// [onProgress] вызывается после каждого отправленного фото.
  Future<void> sync({
    required Future<WorkPhoto> Function(PreparedPhoto photo, Future<void> after) add,
    required Future<void> Function(WorkPhoto photo) remove,
    void Function()? onProgress,
  }) async {
    while (_removed.isNotEmpty) {
      await remove(_removed.first);
      _removed.removeAt(0);
    }
    final queue = [
      for (final p in photos)
        if (_fresh.containsKey(p.id)) p.id
    ];
    for (var from = 0; from < queue.length; from += 3) {
      BackendFailure? failure;
      Future<void> previous = Future.value();
      final batch = <Future<void>>[];
      for (final id in queue.skip(from).take(3)) {
        previous = _send(id, previous, add, onProgress).catchError((Object e) {
          failure ??= e is BackendFailure ? e : BackendFailure(t('Попробуйте ещё раз', 'Дагы бир жолу аракет кылыңыз'));
        });
        batch.add(previous);
      }
      await Future.wait(batch);
      if (failure case final f?) throw f;
    }
  }

  Future<void> _send(
    int id,
    Future<void> after,
    Future<WorkPhoto> Function(PreparedPhoto, Future<void>) add,
    void Function()? onProgress,
  ) async {
    final fresh = _fresh[id]!;
    final saved = await add(fresh, after);
    _fresh.remove(id);
    // Картинку берём из памяти: заново качать только что отправленное незачем.
    photos[photos.indexWhere((p) => p.id == id)] = WorkPhoto(
      id: saved.id,
      path: saved.path,
      url: saved.url,
      thumbUrl: saved.thumbUrl,
      bytes: fresh.full,
      thumbBytes: fresh.thumb,
    );
    onProgress?.call();
  }
}

/// Блок «Фото» в форме: сетка, выбор из галереи, понятные сообщения. Сам ничего не отправляет.
class PhotoDraftField extends StatefulWidget {
  const PhotoDraftField({super.key, required this.draft, this.enabled = true, this.onPicking});

  final PhotoDraft draft;
  final bool enabled;

  /// Сообщает форме, что идёт выбор и сжатие: сохранять в это время нельзя.
  final ValueChanged<bool>? onPicking;

  @override
  State<PhotoDraftField> createState() => _PhotoDraftFieldState();
}

class _PhotoDraftFieldState extends State<PhotoDraftField> {
  bool _picking = false;
  String? _note;

  void _setPicking(bool v) {
    setState(() => _picking = v);
    widget.onPicking?.call(v);
  }

  Future<void> _add() async {
    _setPicking(true);
    setState(() => _note = null);
    try {
      final picked = await pickPhotos(widget.draft.room, max: widget.draft.max);
      if (!mounted) return;
      setState(() {
        widget.draft.add(picked.photos);
        _note = picked.note;
      });
    } catch (_) {
      if (mounted)
        setState(() => _note = t('Не получилось открыть галерею. Проверьте, разрешён ли доступ к фото',
            'Галерея ачылган жок. Сүрөттөргө уруксат берилгенин текшериңиз'));
    } finally {
      if (mounted) _setPicking(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PhotoEditGrid(
          photos: widget.draft.photos,
          max: widget.draft.max,
          adding: _picking,
          onAdd: widget.enabled ? _add : null,
          onRemove: (i) => setState(() {
            widget.draft.removeAt(i);
            _note = null;
          }),
        ),
        if (_note case final n?) ...[const SizedBox(height: 10), ErrorText(n)],
      ],
    );
  }
}

/// Сетка фото в анкете с крестиками и клеткой «Добавить».
class PhotoEditGrid extends StatelessWidget {
  const PhotoEditGrid({
    super.key,
    required this.photos,
    required this.onRemove,
    required this.onAdd,
    this.adding = false,
    this.max = maxPhotos,
  });

  final List<WorkPhoto> photos;
  final int max;
  final ValueChanged<int> onRemove;

  /// null — добавлять сейчас нельзя (идёт сохранение).
  final VoidCallback? onAdd;
  final bool adding;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var i = 0; i < photos.length; i++)
          Stack(
            fit: StackFit.expand,
            children: [
              Semantics(
                button: true,
                label: t('Фото ${i + 1}, открыть', '${i + 1}-сүрөт, ачуу'),
                child: GestureDetector(
                  onTap: () => openPhotos(context, photos, i),
                  child: ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(14),
                    child: WorkPhotoThumb(photo: photos[i], icon: 'camera'),
                  ),
                ),
              ),
              if (onAdd != null)
                Positioned(
                  top: 0,
                  right: 0,
                  child: IconButton(
                    tooltip: t('Удалить фото ${i + 1}', '${i + 1}-сүрөттү өчүрүү'),
                    onPressed: () => onRemove(i),
                    icon: Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(color: Color(0xB3000000), shape: BoxShape.circle),
                      child: Center(child: Ic('close', size: 14, color: C.pure, stroke: 2.4)),
                    ),
                  ),
                ),
            ],
          ),
        if (photos.length < max)
          Tap(
            color: C.white,
            radius: 14,
            border: Border.all(color: C.line, width: 1.5),
            semanticLabel: t('Добавить фото', 'Сүрөт кошуу'),
            onTap: adding ? null : onAdd,
            child: Center(
              child: adding
                  ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: C.ink, strokeWidth: 2.5))
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Ic('camera', size: 24),
                        const SizedBox(height: 6),
                        Text(t('Добавить', 'Кошуу'), style: ts(13, w: 600)),
                      ],
                    ),
            ),
          ),
      ],
    );
  }
}
