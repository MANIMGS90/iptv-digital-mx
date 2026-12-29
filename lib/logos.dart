import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'epg_names.dart';
import 'models.dart';

/// Rellena los logos que el servidor no trae. Orden:
///  1) el del servidor, luego el que viene dentro del APK, 2) el de otro canal con el mismo nombre (HD/FHD/SD),
///  3) el de la guia EPG, 4) el original de la base publica iptv-org,
///  5) las iniciales del canal.
class LogoService extends ChangeNotifier {
  LogoService._();
  static final i = LogoService._();

  final Map<String, String> _same = {};
  final Map<String, String> _guide = {};
  Map<String, String> _online = {};
  final Map<String, String> _inApp = {}; // logos que vienen dentro del APK
  bool _loading = false;

  void load(List<Channel> channels) {
    _same.clear();
    for (final c in channels) {
      if (c.logo.isEmpty) continue;
      // solo el nombre completo, para no prestar logos equivocados
      final k = epgLooseKey(c.name);
      if (k.isNotEmpty) _same.putIfAbsent(k, () => c.logo);
    }
    notifyListeners();
    _loadInApp();
    _loadOnline();
  }

  Future<void> _loadInApp() async {
    if (_inApp.isNotEmpty) return;
    try {
      final list = jsonDecode(
          await rootBundle.loadString('assets/logos/index.json')) as List;
      for (final e in list) {
        for (final n in e['n'] as List) {
          final k = epgLooseKey('$n');
          if (k.length >= 2) _inApp.putIfAbsent(k, () => 'assets/logos/${e['f']}');
        }
      }
      notifyListeners();
    } catch (_) {
      // APK sin logos incluidos: se buscan por internet
    }
  }

  void addGuide(Map<String, String> icons) {
    if (icons.isEmpty) return;
    icons.forEach((k, v) => _guide.putIfAbsent(k, () => v));
    notifyListeners();
  }

  /// Direcciones posibles para el logo de un canal, de la mejor a la ultima.
  List<String> candidates(Channel c) {
    final out = <String>[if (c.logo.isNotEmpty) c.logo];
    final keys = epgChannelKeys(c.name);
    for (final map in [_inApp, _same, _guide, _online]) {
      for (final k in keys) {
        final u = map[k];
        if (u == null) continue;
        if (!out.contains(u)) out.add(u);
        break;
      }
    }
    return out;
  }

  // La base se baja una vez y se guarda una semana en el cache de la app.
  Future<void> _loadOnline() async {
    if (_loading || _online.isNotEmpty) return;
    _loading = true;
    final file = File('${Directory.systemTemp.path}/logos_v1.json');
    try {
      if (await file.exists()) {
        _online = Map<String, String>.from(
            jsonDecode(await file.readAsString()) as Map);
        notifyListeners();
        final age = DateTime.now().difference(await file.lastModified());
        if (age.inDays < 7) return;
      }
      const base = 'https://iptv-org.github.io/api';
      final r = await Future.wait([
        http.get(Uri.parse('$base/channels.json')),
        http.get(Uri.parse('$base/logos.json')),
      ]).timeout(const Duration(seconds: 120));
      if (r.any((x) => x.statusCode != 200)) return;
      final map = await compute(_buildIndex, [r[0].bodyBytes, r[1].bodyBytes]);
      if (map.isEmpty) return;
      _online = map;
      notifyListeners();
      await file.writeAsString(jsonEncode(map));
    } catch (_) {
      // sin internet o base caida: se quedan las otras opciones
    } finally {
      _loading = false;
    }
  }
}

/// Primero Mexico, luego USA y despues paises de habla hispana.
const _countries = [
  'MX', 'US', 'ES', 'AR', 'CO', 'CL', 'PE', 'VE', 'EC', 'DO', 'PR', 'GT',
  'CR', 'PA', 'UY', 'BO', 'PY', 'HN', 'SV', 'NI', 'CU', 'CA', 'UK',
];

Map<String, String> _buildIndex(List<Uint8List> data) {
  List<dynamic> read(Uint8List b) => jsonDecode(utf8.decode(b)) as List;

  final logos = <String, String>{}; // id de canal -> logo
  final score = <String, int>{};
  for (final l in read(data[1])) {
    final id = l['channel'], url = l['url'];
    if (id is! String || url is! String) continue;
    // Flutter no dibuja SVG
    if ('${l['format']}'.toUpperCase() == 'SVG' ||
        url.toLowerCase().contains('.svg')) continue;
    final s = (l['in_use'] == true ? 2 : 0) + (l['feed'] == null ? 1 : 0);
    if (s > (score[id] ?? -1)) {
      score[id] = s;
      logos[id] = url;
    }
  }

  final channels = <MapEntry<int, dynamic>>[];
  for (final c in read(data[0])) {
    final p = _countries.indexOf('${c['country']}');
    if (p >= 0 && logos.containsKey(c['id'])) channels.add(MapEntry(p, c));
  }
  channels.sort((a, b) => a.key.compareTo(b.key));

  final out = <String, String>{};
  for (final e in channels) {
    final c = e.value;
    for (final n in [c['name'], ...?(c['alt_names'] as List?)]) {
      final k = epgLooseKey('$n');
      if (k.length >= 2) out.putIfAbsent(k, () => logos[c['id']]!);
    }
  }
  return out;
}

/// Logo de un canal: prueba cada direccion y, si ninguna sirve, pone iniciales.
class ChannelLogo extends StatelessWidget {
  final Channel channel;
  final double size;
  const ChannelLogo(this.channel, {super.key, required this.size});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: AnimatedBuilder(
          animation: LogoService.i,
          builder: (_, __) => _try(LogoService.i.candidates(channel), 0),
        ),
      );

  Widget _try(List<String> urls, int n) {
    if (n >= urls.length) return _initials();
    Widget fail(BuildContext _, Object __, StackTrace? ___) => _try(urls, n + 1);
    // fondo gris para que se vean tanto los logos negros como los blancos
    Widget frame(BuildContext _, Widget child, int? f, bool sync) => f == null && !sync
        ? const SizedBox.expand()
        : Container(
            width: size,
            height: size,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: const Color(0xFF8E92A4),
              borderRadius: BorderRadius.circular(6),
            ),
            child: child,
          );
    if (urls[n].startsWith('assets/')) {
      return Image.asset(urls[n],
          key: ValueKey(urls[n]),
          fit: BoxFit.contain,
          frameBuilder: frame,
          errorBuilder: fail);
    }
    return Image.network(
      urls[n],
      key: ValueKey(urls[n]),
      fit: BoxFit.contain,
      cacheWidth: 160,
      frameBuilder: frame,
      errorBuilder: fail,
    );
  }

  Widget _initials() {
    // sin el prefijo de pais ("MX || ") ni la calidad
    final words = searchNorm(channel.name.split('|').last)
        .split(' ')
        .where((w) => w.isNotEmpty && !const ['hd', 'fhd', 'sd', 'uhd', '4k'].contains(w))
        .toList();
    if (words.isEmpty) return const Icon(Icons.tv, color: Colors.white38);
    final text = words.length == 1
        ? words.first.substring(0, words.first.length < 3 ? words.first.length : 3)
        : words.take(3).map((w) => w[0]).join();
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF2A2350),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text.toUpperCase(),
          maxLines: 1,
          style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.3,
              fontWeight: FontWeight.bold)),
    );
  }
}
