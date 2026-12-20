import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart' show Player;
import 'package:media_kit_video/media_kit_video.dart'
    show Video, VideoController, NoVideoControls;
import 'package:wakelock_plus/wakelock_plus.dart';
import '../engine.dart';
import '../main.dart';
import '../models.dart';
import '../storage.dart';
import '../util.dart';

/// Reproductor de peliculas y series (motor mpv/FFmpeg: se oyen todos los
/// audios). Barra de progreso con tiempos, pausa, +/-10 s (izquierda/derecha
/// en el control), paso automatico al siguiente episodio y guardado de donde
/// se quedo el usuario.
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
  late final Player _p = createPlayer();
  late final VideoController _vc = VideoController(_p);
  int _token = 0;
  bool _loading = true;
  bool _overlay = true;
  bool _advanced = false;
  bool _started = false;
  String? _err;
  double? _drag;
  Timer? _hide;
  Timer? _saver;
  Duration? _resume;
  StreamSubscription<bool>? _doneSub;

  @override
  void initState() {
    super.initState();
    _i = widget.index;
    _resume = widget.startAt;
    if (widget.vod) {
      _saver = Timer.periodic(const Duration(seconds: 5), (_) => _saveProgress());
    }
    _doneSub = _p.stream.completed.listen((done) {
      if (done &&
          mounted &&
          widget.vod &&
          widget.channels.length > 1 &&
          !_advanced) {
        _advanced = true;
        _step(1);
      }
    });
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
    _doneSub?.cancel();
    _saveProgress();
    _p.dispose();
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    WakelockPlus.disable();
    super.dispose();
  }

  /// Guarda donde se quedo el usuario (solo peliculas y series).
  void _saveProgress() {
    if (!widget.vod || !_started) return;
    final dur = _p.state.duration;
    final pos = _p.state.position;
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
    _advanced = false;
    setState(() {
      _started = false;
      _loading = true;
      _err = null;
      _overlay = true;
    });
    final ch = widget.channels[_i];
    for (final url in ch.urls) {
      final ok = await openAndWait(_p, url, start: _resume);
      if (!mounted || token != _token) return;
      if (ok) {
        _resume = null;
        setState(() {
          _started = true;
          _loading = false;
        });
        _scheduleHide();
        return;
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
    final dur = _p.state.duration;
    var t = _p.state.position + Duration(seconds: sec);
    if (t < Duration.zero) t = Duration.zero;
    if (dur > Duration.zero && t > dur) t = dur;
    await _p.seek(t);
    if (mounted) _showOverlay();
  }

  void _togglePlay() {
    _p.playOrPause();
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

  Widget _bottomBar() {
    return Positioned(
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
            StreamBuilder<Duration>(
              stream: _p.stream.position,
              initialData: _p.state.position,
              builder: (_, sp) => StreamBuilder<Duration>(
                stream: _p.stream.duration,
                initialData: _p.state.duration,
                builder: (_, sd) {
                  final pos = sp.data ?? Duration.zero;
                  final dur = sd.data ?? Duration.zero;
                  final left = dur - pos;
                  final rest = left.isNegative ? Duration.zero : left;
                  final end = DateTime.now().add(rest).toUtc();
                  final v = dur.inMilliseconds <= 0
                      ? 0.0
                      : (pos.inMilliseconds / dur.inMilliseconds)
                          .clamp(0.0, 1.0)
                          .toDouble();
                  return Column(
                    children: [
                      Row(
                        children: [
                          Text('${fmtDur(pos)} / ${fmtDur(dur)}',
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w600)),
                          const Spacer(),
                          Text(
                              'Faltan ${fmtDur(rest)}  ·  Termina ${fmtClock(end)}',
                              style: const TextStyle(
                                  fontSize: 13, color: Colors.white70)),
                        ],
                      ),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6),
                          overlayShape: SliderComponentShape.noOverlay,
                        ),
                        child: Slider(
                          value: _drag ?? v,
                          activeColor: kAccent,
                          inactiveColor: Colors.white24,
                          onChanged: (x) => setState(() => _drag = x),
                          onChangeEnd: (x) {
                            _p.seek(Duration(
                                milliseconds:
                                    (x * dur.inMilliseconds).round()));
                            setState(() => _drag = null);
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  iconSize: 36,
                  icon: const Icon(Icons.replay_10),
                  onPressed: () => _seek(-10),
                ),
                StreamBuilder<bool>(
                  stream: _p.stream.playing,
                  initialData: _p.state.playing,
                  builder: (_, s) => IconButton(
                    iconSize: 52,
                    icon: Icon(s.data == true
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final ch = widget.channels[_i];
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
              Video(
                controller: _vc,
                controls: NoVideoControls,
                fill: Colors.black,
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
              if (_overlay && widget.vod && _started) _bottomBar(),
            ],
          ),
        ),
      ),
    );
  }
}
