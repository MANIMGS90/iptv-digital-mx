import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../iptv_service.dart';
import '../models.dart';

class PlayerScreen extends StatefulWidget {
  final List<Channel> channels;
  final int index;
  const PlayerScreen({super.key, required this.channels, required this.index});
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late int _i;
  VideoPlayerController? _c;
  int _token = 0;
  bool _loading = true;
  bool _overlay = true;
  String? _err;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _i = widget.index;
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
    _c?.dispose();
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _open() async {
    final token = ++_token;
    final old = _c;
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
        await c.initialize().timeout(const Duration(seconds: 25));
        if (!mounted || token != _token) {
          await c.dispose();
          return;
        }
        c.addListener(() {
          if (mounted && token == _token && c.value.hasError && _err == null) {
            setState(() => _err = 'Se cortó la señal de este canal.');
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
        _err = 'No se pudo reproducir este canal.';
      });
    }
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted && _err == null) setState(() => _overlay = false);
    });
  }

  void _toggleOverlay() {
    setState(() => _overlay = !_overlay);
    if (_overlay) _scheduleHide();
  }

  void _step(int d) {
    final n = widget.channels.length;
    if (n < 2) return;
    _i = (_i + d + n) % n;
    _open();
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
    if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter) {
      _toggleOverlay();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final ch = widget.channels[_i];
    final c = _c;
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
                const Center(
                    child: CircularProgressIndicator(color: Color(0xFF00E5FF))),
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
                        IconButton(
                          icon: const Icon(Icons.skip_previous),
                          onPressed: () => _step(-1),
                        ),
                        IconButton(
                          icon: const Icon(Icons.skip_next),
                          onPressed: () => _step(1),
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
