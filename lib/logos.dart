import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'cat_order.dart';
import 'epg_names.dart';
import 'iptv_service.dart';
import 'models.dart';
import 'parental.dart';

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
  final Map<String, String> _short = {}; // por nombre sin palabras de relleno
  bool _loading = false;
  final Set<String> _loopCats = {}; // categorias 24/7
  Map<String, String> _covers = {}; // portadas de series y peliculas
  String _coversOf = '';

  void load(Profile p, Library lib) {
    final channels = lib.channels;
    _loopCats
      ..clear()
      ..addAll([
        for (final cat in lib.categories)
          if (categoryRank(cat.name) == 70) cat.id
      ]);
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
    _loadCovers(p, channels);
  }

  bool _isLoop(Channel c) =>
      !isAdultName(c.name) &&
      (_loopCats.contains(c.category) ||
          RegExp(r'24 ?/ ?7').hasMatch(c.name));

  /// Los 24/7 repiten una serie o saga: se usa su portada del mismo servidor.
  Future<void> _loadCovers(Profile p, List<Channel> channels) async {
    if (p.mode != 'xtream' || _coversOf == p.id) return;
    _coversOf = p.id;
    _covers = {};
    final wanted = {
      for (final c in channels)
        if (_isLoop(c)) _coverKey(c.name)
    }..removeWhere((k) => k.length < 3);
    if (wanted.isEmpty) return;
    final file =
        File('${Directory.systemTemp.path}/portadas_${p.id.hashCode}.json');
    try {
      if (await file.exists() &&
          DateTime.now().difference(await file.lastModified()).inDays < 7) {
        _covers = Map<String, String>.from(
            jsonDecode(await file.readAsString()) as Map);
        notifyListeners();
        return;
      }
      // que primero cargue lo importante (canales y guia)
      await Future.delayed(const Duration(seconds: 8));
      final found = <String, String>{};
      var ok = false;
      for (final loader in [IptvService.loadSeries, IptvService.loadMovies]) {
        try {
          final sec = await loader(p);
          ok = true;
          final adult = {
            for (final cat in sec.categories)
              if (isAdultName(cat.name)) cat.id
          };
          final titles = <String, String>{};
          for (final it in sec.items) {
            if (it.logo.isEmpty ||
                adult.contains(it.category) ||
                isAdultName(it.name)) continue;
            titles.putIfAbsent(_coverKey(it.name), () => it.logo);
          }
          for (final k in wanted) {
            if (found.containsKey(k)) continue;
            var url = titles[k];
            // sagas: "harry potter" -> "harry potter y la piedra filosofal"
            if (url == null && k.length >= 5) {
              for (final e in titles.entries) {
                if (e.key.startsWith('$k ')) {
                  url = e.value;
                  break;
                }
              }
            }
            if (url != null) found[k] = url;
          }
        } catch (_) {
          // la cuenta no trae series o peliculas
        }
      }
      if (!ok) return;
      _covers = found;
      notifyListeners();
      await file.writeAsString(jsonEncode(found));
    } catch (_) {
      // sin portadas: quedan las iniciales
    }
  }

  static String _coverKey(String name) {
    final t = name
        .split('|')
        .last
        .replaceAll(RegExp(r'24 ?/ ?7'), ' ')
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ')
        .replaceFirst(RegExp(r'^\s*[A-Z]{2,3}\s*[-:]\s+'), '');
    final words = searchNorm(t)
        .split(' ')
        .where((w) =>
            w.isNotEmpty &&
            !_noise.contains(w) &&
            !const {'series', 'serie', 'peliculas', 'pelicula', 'saga', 'sub', 'castellano'}
                .contains(w) &&
            !RegExp(r'^(19|20)\d\d$').hasMatch(w))
        .toList();
    if (words.length > 1 &&
        const {'los', 'las', 'el', 'la', 'the'}.contains(words.first)) {
      words.removeAt(0);
    }
    return words.join(' ');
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
          final s = _shortKey('$n');
          if (s.length >= 3) _short.putIfAbsent(s, () => 'assets/logos/${e['f']}');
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
    final cover = _isLoop(c) ? _covers[_coverKey(c.name)] : null;
    if (cover != null) out.add(cover);
    final keys = epgChannelKeys(c.name);
    for (final map in [_inApp, _same, _guide, _online]) {
      for (final k in keys) {
        final u = map[k];
        if (u == null) continue;
        if (!out.contains(u)) out.add(u);
        break;
      }
    }
    // ultimo intento: sin "canal", "tv", "latino", calidad, etc.
    final s = _short[_shortKey(c.name)];
    if (s != null && !out.contains(s)) out.add(s);
    return out;
  }

  static const _noise = {
    'hd', 'fhd', 'sd', 'uhd', '4k', 'hevc', 'h265', 'raw', '60fps', 'fps',
    'tv', 'canal', 'channel', 'latino', 'latinoamerica', 'latin', 'america',
    'latam', 'mexico', 'mx', 'premium', 'vip',
  };

  static String _shortKey(String name) => searchNorm(name.split('|').last)
      .split(' ')
      .where((w) => w.isNotEmpty && !_noise.contains(w))
      .join();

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
    final words = searchNorm(
            channel.name.split('|').last.replaceAll(RegExp(r'24 ?/ ?7'), ' '))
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
