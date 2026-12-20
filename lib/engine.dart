import 'dart:async';
import 'package:media_kit/media_kit.dart' show Player, Media;
import 'iptv_service.dart' show kUserAgent;

/// Motor de video basado en mpv + FFmpeg (el mismo tipo que usan VLC y los
/// reproductores IPTV): decodifica por software los audios que el reproductor
/// normal de Android no trae (AC3, E-AC3/Dolby Digital+, DTS, MP2, AAC-LATM...),
/// que son la causa de los canales que se ven pero no se escuchan.
Player createPlayer() {
  final p = Player();
  _tune(p);
  return p;
}

Future<void> _tune(Player p) async {
  Future<void> set(String k, String v) async {
    try {
      await (p.platform as dynamic).setProperty(k, v);
    } catch (_) {}
  }

  await set('user-agent', kUserAgent); // los paneles IPTV piden un reproductor conocido
  await set('audio-channels', 'stereo'); // audio 5.1 -> estereo: siempre se oye
  await set('audio-normalize-downmix', 'yes'); // sin bajar el volumen al mezclar
  await set('network-timeout', '15');
  await set('tls-verify', 'no'); // servidores https con certificado raro
  await set('cache', 'yes');
}

/// Abre [url] y espera a que REALMENTE empiece (la posicion avanza). Devuelve
/// false si hay error o pasa el tiempo, para probar con la siguiente URL.
Future<bool> openAndWait(
  Player p,
  String url, {
  Duration? start,
  Duration timeout = const Duration(seconds: 25),
}) async {
  final done = Completer<bool>();
  final subs = <StreamSubscription<dynamic>>[
    p.stream.error.listen((_) {
      if (!done.isCompleted) done.complete(false);
    }),
    p.stream.position.listen((pos) {
      if (pos > Duration.zero && !done.isCompleted) done.complete(true);
    }),
  ];
  try {
    await p.open(Media(url, start: start), play: true);
    return await done.future.timeout(timeout, onTimeout: () => false);
  } catch (_) {
    return false;
  } finally {
    for (final s in subs) {
      await s.cancel();
    }
  }
}
