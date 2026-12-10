import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../iptv_service.dart';
import '../main.dart';
import '../models.dart';
import '../storage.dart';

/// Reproductor. En vivo: arriba/abajo cambian de canal. En peliculas y
/// series ([vod] = true): barra de progreso, pausa, adelantar/retroceder 10 s
/// (izquierda/derecha en el control) y paso automatico al siguiente episodio.
class PlayerScreen extends StatefulWidget {
  final List<Channel> channels;
  final int index;
  final bool vod;
  final Duration? startAt; // reanudar el primer contenido desde aqui
  const PlayerScreen({
    super.key,
    required this.channels,
    required this.index,
    this.vod = false,
    this.startAt,
  });
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late int _i;
  VideoPlayerController? _c;
  int _token = 0;
  bool _loading = true;
  bool _overlay = true;
  bool _advanced = false;
  String? _err;
  Timer? _hide;
  Timer? _saver;
  Duration? _resume;

  @override
  void initState() {
    super.initState();
    _i = widget.index;
    _resume = widget.startAt;
    if (widget.vod) {
      _saver = Timer.periodic(const Duration(seconds: 5), (_) => _saveProgress());
    }
    SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    _open();
  }

  @override
  void dispose() {
    _token++;
    _hide?.cancel();
    _saver?.cancel();
    _saveProgress();
    _c?.dispose();
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    WakelockPlus.disable();
    super.dispose();
  }

  /// Guarda donde se quedo el usuario (solo peliculas y series).
  void _saveProgress() {
    final c = _c;
    if (!widget.vod || c == null || !c.value.isInitialized) return;
    final dur = c.value.duration;
    final pos = c.value.position;
    if (dur.inSeconds < 60) return;
    final ch = widget.channels[_i];
    if (pos.inMilliseconds >= dur.inMilliseconds * 0.95) {
      Store.clearProgress(ch.key);
    } else if (pos.inSeconds >= 20) {
      Store.saveProgress(ch.key, {
        'key': ch.key,
        'name': ch.name,
        'logo': ch.logo,
        'kind': ch.meta['kind'] ?? 'movie',
        'showId': ch.meta['showId'] ?? '',
        'show': ch.meta['show'] ?? '',
        'pos': pos.inMilliseconds,
        'dur': dur.inMilliseconds,
        't': DateTime.now().millisecondsSinceEpoch,
      });
    }
  }

  Future<void> _open() async {
    final token = ++_token;
    final old = _c;
    _advanced = false;
    setState(() {
      _c = null;
      _loading = true;
      _err = null;
      _overlay = true;
    });
    await WidgetsBinding.instance.endOfFrame;
    await old?.dispose();
    final ch = widget.channels[_i];
    for (final url in ch.urls) {
      final c = VideoPlayerController.networkUrl(Uri.parse(url),
          httpHeaders: kHeaders);
      try {
        await c.initialize().timeout(const Duration(seconds: 30));
        if (!mounted || token != _token) {
          await c.dispose();
          return;
        }
        if (_resume != null) {
          await c.seekTo(_resume!);
          _resume = null;
        }
        c.addListener(() {
          if (!mounted || token != _token) return;
          if (c.value.hasError && _err == null) {
            setState(() => _err = 'Se cortó la señal de este contenido.');
          }
          if (widget.vod &&
              widget.channels.length > 1 &&
              !_advanced &&
              c.value.isCompleted) {
            _advanced = true;
            _step(1);
          }
        });
        await c.play();
        setState(() {
          _c = c;
          _loading = false;
        });
        _scheduleHide();
        return;
      } catch (_) {
        await c.dispose();
        if (!mounted || token != _token) return;
      }
    }
    if (mounted && token == _token) {
      setState(() {
        _loading = false;
        _err = 'No se pudo reproducir este contenido.';
      });
    }
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted && _err == null) setState(() => _overlay = false);
    });
  }

  void _showOverlay() {
    setState(() => _overlay = true);
    _scheduleHide();
  }

  void _toggleOverlay() {
    if (_overlay) {
      setState(() => _overlay = false);
    } else {
      _showOverlay();
    }
  }

  void _step(int d) {
    final n = widget.channels.length;
    if (n < 2) return;
    _saveProgress();
    _i = (_i + d + n) % n;
    _open();
  }

  Future<void> _seek(int sec) async {
    final c = _c;
    if (c == null) return;
    final pos = await c.position ?? Duration.zero;
    final dur = c.value.duration;
    var t = pos + Duration(seconds: sec);
    if (t < Duration.zero) t = Duration.zero;
    if (t > dur) t = dur;
    await c.seekTo(t);
    if (mounted) _showOverlay();
  }

  void _togglePlay() {
    final c = _c;
    if (c == null) return;
    if (c.value.isPlaying) {
      c.pause();
    } else {
      c.play();
    }
    _showOverlay();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.channelUp) {
      _step(1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown ||
        k == LogicalKeyboardKey.channelDown) {
      _step(-1);
      return KeyEventResult.handled;
    }
    if (widget.vod && k == LogicalKeyboardKey.arrowLeft) {
      _seek(-10);
      return KeyEventResult.handled;
    }
    if (widget.vod && k == LogicalKeyboardKey.arrowRight) {
      _seek(10);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter) {
      if (widget.vod) {
        _togglePlay();
      } else {
        _toggleOverlay();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final ch = widget.channels[_i];
    final c = _c;
    final multi = widget.channels.length > 1;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleOverlay,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (c != null && c.value.isInitialized)
                Center(
                  child: AspectRatio(
                    aspectRatio:
                        c.value.aspectRatio == 0 ? 16 / 9 : c.value.aspectRatio,
                    child: VideoPlayer(c),
                  ),
                ),
              if (_loading)
                const Center(child: CircularProgressIndicator(color: kAccent)),
              if (_err != null)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_err!,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 18)),
                      const SizedBox(height: 12),
                      FilledButton(
                          onPressed: _open, child: const Text('Reintentar')),
                    ],
                  ),
                ),
              if (_overlay)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black87, Colors.transparent],
                      ),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        Expanded(
                          child: Text(ch.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.bold)),
                        ),
                        if (multi) ...[
                          IconButton(
                            icon: const Icon(Icons.skip_previous),
                            onPressed: () => _step(-1),
                          ),
                          IconButton(
                            icon: const Icon(Icons.skip_next),
                            onPressed: () => _step(1),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (_overlay && widget.vod && c != null && c.value.isInitialized)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Colors.black87, Colors.transparent],
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        VideoProgressIndicator(
                          c,
                          allowScrubbing: true,
                          colors: const VideoProgressColors(
                              playedColor: kAccent,
                              bufferedColor: Colors.white24),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              iconSize: 36,
                              icon: const Icon(Icons.replay_10),
                              onPressed: () => _seek(-10),
                            ),
                            ValueListenableBuilder<VideoPlayerValue>(
                              valueListenable: c,
                              builder: (_, v, __) => IconButton(
                                iconSize: 52,
                                icon: Icon(v.isPlaying
                                    ? Icons.pause_circle
                                    : Icons.play_circle),
                                onPressed: _togglePlay,
                              ),
                            ),
                            IconButton(
                              iconSize: 36,
                              icon: const Icon(Icons.forward_10),
                              onPressed: () => _seek(10),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
