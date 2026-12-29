import 'dart:async';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';

import '../l10n.dart';
import '../theme.dart';
import 'files_io.dart' if (dart.library.js_interop) 'files_web.dart';
import 'media_widgets.dart';

/// A photo or video that was chosen or just taken.
class Picked {
  final Uint8List bytes;
  final String mime;
  final String? path; // videos: the file, to play it and read its length
  final int durationMs;
  final Uint8List? thumb;
  const Picked(this.bytes, this.mime, {this.path, this.durationMs = 0, this.thumb});

  bool get video => mime.startsWith('video/');
}

bool get _phone => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

String mimeOfName(String name) => switch (name.split('.').last.toLowerCase()) {
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'mp4' || 'm4v' => 'video/mp4',
      'mov' => 'video/quicktime',
      'webm' => 'video/webm',
      'mkv' => 'video/x-matroska',
      '3gp' => 'video/3gpp',
      _ => 'image/jpeg',
    };

Future<Picked> _video(Uint8List bytes, String mime, String? path) async {
  final (ms, thumb) = path == null ? (0, null) : await videoInfo(path);
  return Picked(bytes, mime, path: path, durationMs: ms, thumb: thumb);
}

/// Photos and videos from this device. On a phone Naaksu shows them itself;
/// a computer has its own file window.
Future<List<Picked>> pickMedia(BuildContext context, {bool videos = true, int max = 10}) async {
  if (_phone) {
    final got = await Navigator.of(context, rootNavigator: true)
        .push<List<Picked>>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => GalleryPage(videos: videos, max: max)));
    return got ?? const [];
  }
  final files = await FilePicker.pickFiles(type: videos ? FileType.media : FileType.image);
  final out = <Picked>[];
  for (final f in files.take(max)) {
    final mime = mimeOfName(f.name);
    final bytes = await f.readAsBytes();
    out.add(mime.startsWith('video/') ? await _video(bytes, mime, kIsWeb ? null : f.path) : Picked(bytes, mime));
  }
  return out;
}

/// One photo, for a profile, a group or a status.
Future<Uint8List?> pickOnePhoto(BuildContext context) async => (await pickMedia(context, videos: false, max: 1)).firstOrNull?.bytes;

/// The phone's photos and videos, newest first, album by album.
class GalleryPage extends StatefulWidget {
  final bool videos;
  final int max;
  const GalleryPage({super.key, required this.videos, required this.max});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> with WidgetsBindingObserver {
  static const _page = 90;
  PermissionState? _access;
  List<AssetPathEntity> _albums = [];
  AssetPathEntity? _album;
  final _items = <AssetEntity>[];
  final _chosen = <AssetEntity>[];
  int _next = 0;
  bool _loading = false, _end = false, _busy = false;
  int _run = 0; // a newer load makes the older one's answer stale

  RequestType get _type => widget.videos ? RequestType.common : RequestType.image;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from the phone's settings, maybe with permission now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _access != null && !_access!.hasAccess) _open();
  }

  Future<void> _open() async {
    final access = await PhotoManager.requestPermissionExtend(
      requestOption: PermissionRequestOption(androidPermission: AndroidPermission(type: _type, mediaLocation: false)),
    );
    if (!mounted) return;
    setState(() => _access = access);
    if (!access.hasAccess) return;
    final albums = await PhotoManager.getAssetPathList(
      type: _type,
      filterOption: FilterOptionGroup(orders: [const OrderOption(type: OrderOptionType.createDate, asc: false)]),
    );
    if (!mounted) return;
    _albums = albums;
    _show(albums.firstOrNull);
  }

  void _show(AssetPathEntity? album) {
    setState(() {
      _album = album;
      _items.clear();
      _next = 0;
      _end = album == null;
      _loading = false;
      _run++;
    });
    _more();
  }

  Future<void> _more() async {
    final album = _album;
    if (album == null || _loading || _end) return;
    _loading = true;
    final run = _run;
    final got = await album.getAssetListPaged(page: _next, size: _page);
    if (!mounted || run != _run) return;
    setState(() {
      _items.addAll(got);
      _next++;
      _end = got.length < _page;
      _loading = false;
    });
  }

  Future<void> _tap(AssetEntity e) async {
    if (_busy) return;
    if (_chosen.isEmpty) {
      _chosen.add(e);
      return _done();
    }
    _toggle(e);
  }

  void _toggle(AssetEntity e) {
    if (widget.max == 1) return;
    if (!_chosen.contains(e) && _chosen.length >= widget.max) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Ek dafa mein ${widget.max} tak', 'Up to ${widget.max} at a time'))));
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _chosen.contains(e) ? _chosen.remove(e) : _chosen.add(e));
  }

  Future<void> _done() async {
    setState(() => _busy = true);
    try {
      final out = <Picked>[];
      for (final e in _chosen) {
        out.add(await _read(e));
      }
      if (mounted) Navigator.of(context).pop(out);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _chosen.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Yeh file nahi khuli', 'Could not open this file'))));
    }
  }

  static Future<Picked> _read(AssetEntity e) async {
    final mime = e.mimeType ?? await e.mimeTypeAsync ?? mimeOfName(await e.titleAsync);
    if (e.type == AssetType.video) {
      final file = await e.file;
      return Picked(await file!.readAsBytes(), mime.startsWith('video/') ? mime : 'video/mp4',
          path: file.path, durationMs: e.videoDuration.inMilliseconds, thumb: await e.thumbnailDataWithSize(const ThumbnailSize(480, 480), quality: 70));
    }
    if (mime == 'image/gif') return Picked((await e.originBytes)!, mime);
    // A fresh JPEG: turned the right way up, a sensible size, readable
    // everywhere (HEIC is not), and without the place it was taken.
    final (w, h) = (e.orientatedWidth, e.orientatedHeight);
    final k = w == 0 || h == 0 ? 1.0 : min(1.0, 2560 / max(w, h));
    final jpeg = await e.thumbnailDataWithSize(w == 0 || h == 0 ? const ThumbnailSize(2048, 2048) : ThumbnailSize((w * k).round(), (h * k).round()), quality: 88);
    return Picked(jpeg!, 'image/jpeg');
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    final Widget body;
    if (access == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (!access.hasAccess) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.photo_library_outlined, size: 56, color: Theme.of(context).hintColor),
            const SizedBox(height: 16),
            Text(tr('Photos dikhane ke liye Naaksu ko ijazat chahiye', 'Naaksu needs permission to show your photos'), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: PhotoManager.openSetting, child: Text(tr('Settings kholein', 'Open settings'))),
          ]),
        ),
      );
    } else if (_items.isEmpty) {
      body = Center(child: _end ? Text(tr('Koi photo nahi mili', 'No photos found')) : const CircularProgressIndicator());
    } else {
      body = NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels > n.metrics.maxScrollExtent - 900) _more();
          return false;
        },
        child: GridView.builder(
          padding: const EdgeInsets.only(bottom: 90),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 130, mainAxisSpacing: 2, crossAxisSpacing: 2),
          itemCount: _items.length,
          itemBuilder: (_, i) => _cell(_items[i]),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: _albums.length < 2
            ? Text(tr('Gallery', 'Gallery'))
            : PopupMenuButton<AssetPathEntity>(
                onSelected: _show,
                itemBuilder: (_) => [for (final a in _albums) PopupMenuItem(value: a, child: Text(_name(a)))],
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text(_album == null ? '' : _name(_album!), overflow: TextOverflow.ellipsis)),
                  const Icon(Icons.arrow_drop_down_rounded),
                ]),
              ),
        actions: [
          if (access == PermissionState.limited)
            TextButton(
              onPressed: () async {
                await PhotoManager.presentLimited(type: _type);
                if (mounted) await _open();
              },
              child: Text(tr('Aur photos', 'More photos')),
            ),
        ],
      ),
      body: Stack(children: [
        body,
        if (_busy) const Positioned.fill(child: ColoredBox(color: Color(0x88000000), child: Center(child: CircularProgressIndicator(color: Colors.white)))),
      ]),
      floatingActionButton: _chosen.isEmpty || _busy
          ? null
          : FloatingActionButton.extended(onPressed: _done, icon: const Icon(Icons.check_rounded), label: Text('${tr('Aagey', 'Next')} (${_chosen.length})')),
    );
  }

  static String _name(AssetPathEntity a) => a.isAll ? tr('Haal ki', 'Recent') : a.name;

  Widget _cell(AssetEntity e) {
    final n = _chosen.indexOf(e);
    return GestureDetector(
      onTap: () => _tap(e),
      onLongPress: () => _toggle(e),
      child: Stack(fit: StackFit.expand, children: [
        AssetEntityImage(e, isOriginal: false, thumbnailSize: const ThumbnailSize.square(260), fit: BoxFit.cover, gaplessPlayback: true,
            errorBuilder: (_, _, _) => const ColoredBox(color: Brand.charcoal)),
        if (e.type == AssetType.video)
          Align(
            alignment: Alignment.bottomLeft,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
              decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xAA000000)])),
              child: Row(children: [
                const Icon(Icons.videocam_rounded, color: Colors.white, size: 15),
                const SizedBox(width: 4),
                Text(formatDuration(e.videoDuration), style: const TextStyle(color: Colors.white, fontSize: 12)),
              ]),
            ),
          ),
        if (n >= 0) ...[
          const ColoredBox(color: Color(0x66000000)),
          Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: CircleAvatar(radius: 12, backgroundColor: Brand.crimson, child: Text('${n + 1}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700))),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Naaksu's own camera: tap for a photo, hold (or the video mode) for a video,
/// flip, flash, and the gallery one tap away.
Future<List<Picked>> openCamera(BuildContext context, {bool video = false}) async =>
    await Navigator.of(context, rootNavigator: true)
        .push<List<Picked>>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => CameraPage(video: video))) ??
    const [];

class CameraPage extends StatefulWidget {
  final bool video;
  const CameraPage({super.key, this.video = false});

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> with WidgetsBindingObserver {
  static const _longest = Duration(minutes: 3);
  List<CameraDescription> _cams = [];
  int _cam = 0;
  CameraController? _c;
  String? _error;
  late bool _videoMode = widget.video;
  bool _flash = false, _busy = false, _opening = false;
  DateTime? _since; // recording since
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _c?.dispose();
    super.dispose();
  }

  // Another app may need the camera while this one is not on screen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _c != null) {
      final c = _c;
      _tick?.cancel();
      setState(() {
        _c = null;
        _since = null;
      });
      c?.dispose();
    } else if (state == AppLifecycleState.resumed && _c == null) {
      _start();
    }
  }

  Future<void> _start() async {
    if (_opening) return;
    _opening = true;
    try {
      if (_cams.isEmpty) _cams = await availableCameras();
      if (_cams.isEmpty) throw CameraException('none', 'no camera');
      final old = _c;
      if (old != null) {
        setState(() => _c = null);
        await old.dispose();
      }
      var c = CameraController(_cams[_cam], ResolutionPreset.high);
      try {
        await c.initialize();
      } on CameraException catch (e) {
        await c.dispose();
        if (!e.code.startsWith('Audio')) rethrow;
        c = CameraController(_cams[_cam], ResolutionPreset.high, enableAudio: false); // no microphone: silent videos
        await c.initialize();
      }
      if (!mounted) return await c.dispose();
      setState(() {
        _c = c;
        _error = null;
      });
      await c.setFlashMode(FlashMode.off).catchError((_) {});
      _flash = false;
    } on CameraException catch (e) {
      if (mounted) setState(() => _error = e.code.contains('Denied') ? tr('Camera ki ijazat nahi mili', 'No camera permission') : tr('Camera nahi khula', 'Could not open the camera'));
    } catch (_) {
      if (mounted) setState(() => _error = tr('Camera nahi khula', 'Could not open the camera'));
    } finally {
      _opening = false;
    }
  }

  Future<void> _flip() async {
    if (_cams.length < 2 || _since != null || _opening) return;
    final now = _cams[_cam].lensDirection;
    final other = _cams.indexWhere((c) => c.lensDirection != now);
    _cam = other < 0 ? (_cam + 1) % _cams.length : other;
    await _start();
  }

  Future<void> _toggleFlash() async {
    final c = _c;
    if (c == null) return;
    try {
      await c.setFlashMode(_flash ? FlashMode.off : (_videoMode ? FlashMode.torch : FlashMode.always));
      setState(() => _flash = !_flash);
    } catch (_) {} // this camera has no flash
  }

  Future<void> _photo() async {
    final c = _c;
    if (c == null || _busy) return;
    setState(() => _busy = true);
    try {
      final x = await c.takePicture();
      final got = Picked(await x.readAsBytes(), 'image/jpeg');
      if (mounted) Navigator.of(context).pop([got]);
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _record() async {
    final c = _c;
    if (c == null || _busy || _since != null) return;
    try {
      await c.startVideoRecording();
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _since = DateTime.now());
      _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (_since != null && DateTime.now().difference(_since!) >= _longest) _stop();
        if (mounted) setState(() {});
      });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Recording shuru nahi hui', 'Could not start recording'))));
    }
  }

  Future<void> _stop() async {
    final c = _c;
    if (c == null || _since == null || _busy) return;
    _tick?.cancel();
    setState(() {
      _busy = true;
      _since = null;
    });
    try {
      final x = await c.stopVideoRecording();
      final got = await _video(await x.readAsBytes(), 'video/mp4', kIsWeb ? null : x.path);
      if (mounted) Navigator.of(context).pop([got]);
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _gallery() async {
    final got = await pickMedia(context);
    if (got.isNotEmpty && mounted) Navigator.of(context).pop(got);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final rec = _since;
    Widget round(IconData icon, String tip, VoidCallback onTap) => IconButton(
          tooltip: tip,
          iconSize: 28,
          style: IconButton.styleFrom(backgroundColor: const Color(0x66000000), foregroundColor: Colors.white, minimumSize: const Size(52, 52)),
          icon: Icon(icon),
          onPressed: onTap,
        );
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(children: [
          Positioned.fill(
            child: Center(
              child: _error != null
                  ? Text(_error!, style: const TextStyle(color: Colors.white70))
                  : c == null
                      ? const CircularProgressIndicator(color: Colors.white)
                      : CameraPreview(c),
            ),
          ),
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              round(Icons.close_rounded, tr('Band karein', 'Close'), () => Navigator.of(context).maybePop()),
              if (rec != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(20)),
                  child: Text(formatDuration(DateTime.now().difference(rec)), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ),
              round(_flash ? Icons.flash_on_rounded : Icons.flash_off_rounded, tr('Flash', 'Flash'), _toggleFlash),
            ]),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 18,
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                rec != null ? const SizedBox(width: 52) : round(Icons.photo_library_rounded, tr('Gallery', 'Gallery'), _gallery),
                Semantics(
                  button: true,
                  label: _videoMode ? tr('Recording', 'Record') : tr('Photo lein', 'Take photo'),
                  child: GestureDetector(
                    onTap: () => rec != null ? _stop() : (_videoMode ? _record() : _photo()),
                    onLongPressStart: _videoMode ? null : (_) => _record(),
                    onLongPressEnd: _videoMode ? null : (_) => _stop(),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: rec != null ? 88 : 76,
                      height: rec != null ? 88 : 76,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)),
                      child: _busy
                          ? const CircularProgressIndicator(color: Colors.white)
                          : DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: rec != null || _videoMode ? Colors.red : Colors.white)),
                    ),
                  ),
                ),
                rec != null ? const SizedBox(width: 52) : round(Icons.cameraswitch_rounded, tr('Camera palatein', 'Flip camera'), _flip),
              ]),
              const SizedBox(height: 14),
              if (rec == null)
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (final (v, label) in [(true, 'Video'), (false, 'Photo')])
                    TextButton(
                      onPressed: () => setState(() => _videoMode = v),
                      child: Text(label, style: TextStyle(color: _videoMode == v ? Colors.white : Colors.white54, fontWeight: _videoMode == v ? FontWeight.w700 : FontWeight.w400)),
                    ),
                ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A last look before sending, with a caption for each. Null when cancelled;
/// otherwise what is left to send, with its caption, and whether it is to be
/// seen only once.
Future<({List<(Picked, String)> items, bool once})?> reviewMedia(BuildContext context, List<Picked> items) =>
    Navigator.of(context, rootNavigator: true)
        .push<({List<(Picked, String)> items, bool once})>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _ReviewPage(items: items)));

/// The "1" that makes a photo, video or voice note view-once.
class OnceButton extends StatelessWidget {
  final bool on;
  final Color color;
  final VoidCallback onTap;
  const OnceButton({super.key, required this.on, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tr('Ek baar dekhne wala', 'View once'),
        isSelected: on,
        onPressed: onTap,
        icon: Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: on ? Brand.mint : null, border: Border.all(color: on ? Brand.mint : color, width: 2)),
          child: Text('1', style: TextStyle(fontSize: 13, height: 1, fontWeight: FontWeight.w800, color: on ? Colors.white : color)),
        ),
      );
}

class _ReviewPage extends StatefulWidget {
  final List<Picked> items;
  const _ReviewPage({required this.items});

  @override
  State<_ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<_ReviewPage> {
  late final _items = [...widget.items];
  late final _captions = [for (final _ in widget.items) TextEditingController()];
  int _at = 0;
  bool _once = false;

  @override
  void dispose() {
    for (final c in _captions) {
      c.dispose();
    }
    super.dispose();
  }

  void _send() => Navigator.of(context).pop((items: [for (var i = 0; i < _items.length; i++) (_items[i], _captions[i].text.trim())], once: _once));

  void _remove() {
    if (_items.length == 1) return Navigator.of(context).pop();
    setState(() {
      _items.removeAt(_at);
      _captions.removeAt(_at).dispose();
      _at = min(_at, _items.length - 1);
    });
  }

  Widget _picture(Picked p, {required bool small}) {
    final bytes = p.video ? p.thumb : p.bytes;
    return Stack(fit: StackFit.expand, children: [
      if (bytes == null)
        const ColoredBox(color: Brand.charcoal)
      else
        Image.memory(bytes, fit: small ? BoxFit.cover : BoxFit.contain, cacheWidth: small ? 160 : null, gaplessPlayback: true),
      if (p.video)
        Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: small ? 22 : 64),
            if (!small && p.durationMs > 0) Text(formatDuration(Duration(milliseconds: p.durationMs)), style: const TextStyle(color: Colors.white)),
          ]),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          leading: IconButton(tooltip: tr('Rehne dein', 'Cancel'), icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
          actions: [IconButton(tooltip: tr('Hatayein', 'Remove'), icon: const Icon(Icons.delete_outline_rounded), onPressed: _remove)],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(children: [
                Expanded(child: Padding(padding: const EdgeInsets.all(8), child: _picture(_items[_at], small: false))),
                if (_items.length > 1)
                  SizedBox(
                    height: 64,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      itemCount: _items.length,
                      itemBuilder: (_, i) => GestureDetector(
                        onTap: () => setState(() => _at = i),
                        child: Container(
                          width: 56,
                          margin: const EdgeInsets.all(4),
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(8)),
                          foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: i == _at ? Brand.crimson : Colors.transparent, width: 2.5)),
                          child: _picture(_items[i], small: true),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        key: ObjectKey(_captions[_at]),
                        controller: _captions[_at],
                        minLines: 1,
                        maxLines: 4,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFF1F2229),
                          hintText: tr('Caption likhein (zaroori nahi)', 'Add a caption (optional)'),
                          hintStyle: const TextStyle(color: Colors.white54),
                        ),
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                    const SizedBox(width: 4),
                    OnceButton(
                      on: _once,
                      color: Colors.white,
                      onTap: () {
                        setState(() => _once = !_once);
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(SnackBar(
                              duration: const Duration(seconds: 2),
                              content: Text(_once
                                  ? tr('Sirf ek baar dekha ja sakega', 'Can be seen only once')
                                  : tr('Aam tareeqe se jayega', 'Sent the normal way'))));
                      },
                    ),
                    const SizedBox(width: 4),
                    FloatingActionButton(heroTag: null, tooltip: tr('Bhejein', 'Send'), onPressed: _send, child: const Icon(Icons.send_rounded)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}
