import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'cat_order.dart';
import 'models.dart';
import 'util.dart';

/// Muchos paneles IPTV bloquean clientes desconocidos: nos presentamos
/// como un reproductor conocido.
const kUserAgent = 'VLC/3.0.20 LibVLC/3.0.20';
const kHeaders = {'User-Agent': kUserAgent, 'Accept': '*/*'};

class IptvException implements Exception {
  final String message;
  IptvException(this.message);
  @override
  String toString() => message;
}

/// Usuario/contraseña incorrectos o cuenta vencida: no tiene sentido reintentar.
class AuthException extends IptvException {
  AuthException(super.message);
}

/// Deja solo esquema://host:puerto. Acepta "host:80", "http://host/c/",
/// "http://host/player_api.php", etc.
String normalizeServer(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return '';
  if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(s)) s = 'http://$s';
  final u = Uri.tryParse(s);
  if (u == null || u.host.isEmpty) return '';
  return '${u.scheme}://${u.host}${u.hasPort ? ':${u.port}' : ''}';
}

/// Si la URL M3U trae usuario y contraseña de Xtream, los extrae.
({String server, String user, String pass})? credsFromM3u(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null) return null;
  final user = u.queryParameters['username'];
  final pass = u.queryParameters['password'];
  if (user == null || pass == null || user.isEmpty || pass.isEmpty) return null;
  final server = normalizeServer(url);
  if (server.isEmpty) return null;
  return (server: server, user: user, pass: pass);
}

/// Arma el perfil a partir de lo que escribió el usuario. Si la URL M3U
/// trae usuario y contraseña de Xtream, entra como Xtream.
Profile buildProfile({
  required bool xtream,
  String name = '',
  String server = '',
  String user = '',
  String pass = '',
  String m3u = '',
}) {
  final n = name.trim().isEmpty ? 'Mi lista' : name.trim();
  if (xtream) {
    return Profile(
      name: n,
      mode: 'xtream',
      server: normalizeServer(server),
      user: user.trim(),
      pass: pass.trim(),
    );
  }
  final c = credsFromM3u(m3u);
  if (c != null) {
    return Profile(
        name: n, mode: 'xtream', server: c.server, user: c.user, pass: c.pass);
  }
  return Profile(name: n, mode: 'm3u', m3u: m3u.trim());
}

String friendlyError(Object e) {
  if (e is IptvException) return e.message;
  if (e is TimeoutException) {
    return 'El servidor tardó demasiado en responder. Revisa tu internet y vuelve a intentar.';
  }
  if (e is SocketException) {
    return 'No se pudo conectar con el servidor. Revisa la URL, el puerto y tu internet.';
  }
  if (e is http.ClientException) {
    return 'No se pudo conectar con el servidor. Revisa la URL, el puerto y tu internet.';
  }
  if (e is FormatException) {
    return 'El servidor respondió algo que no se entiende. Revisa la URL.';
  }
  return 'Error inesperado: $e';
}

Future<String> _get(Uri url, {int timeoutSec = 30, int retries = 1}) async {
  Object? last;
  for (var i = 0; i <= retries; i++) {
    try {
      final r = await http
          .get(url, headers: kHeaders)
          .timeout(Duration(seconds: timeoutSec));
      if (r.statusCode != 200) {
        throw IptvException('El servidor respondió con error ${r.statusCode}.');
      }
      return utf8.decode(r.bodyBytes, allowMalformed: true);
    } catch (e) {
      last = e;
    }
  }
  throw last!;
}

// ---------- Parsers (corren en otro hilo con compute) ----------

Library _buildXtream(Map<String, String> a) {
  final base = a['base']!;
  final u = Uri.encodeComponent(a['user']!);
  final p = Uri.encodeComponent(a['pass']!);
  final cats = <Cat>[];
  final cj = jsonDecode(a['cats']!);
  if (cj is List) {
    for (final c in cj) {
      if (c is Map) {
        cats.add(Cat('${c['category_id']}', '${c['category_name']}'.trim()));
      }
    }
  }
  final chs = <Channel>[];
  final sj = jsonDecode(a['streams']!);
  if (sj is List) {
    for (final s in sj) {
      if (s is! Map) continue;
      final id = '${s['stream_id']}';
      if (id == 'null' || id.isEmpty) continue;
      final icon = s['stream_icon'];
      chs.add(Channel(
        name: '${s['name']}'.trim(),
        logo: icon == null ? '' : '$icon',
        category: '${s['category_id']}',
        urls: ['$base/live/$u/$p/$id.m3u8', '$base/live/$u/$p/$id.ts'],
        epgId: _s(s['epg_channel_id'], ''),
        sid: id,
        chNum: int.tryParse(_s(s['num'], '')) ?? 0,
      ));
    }
  }
  return Library(cats, chs);
}

Library _parseM3u(String text) {
  final attr = RegExp(r'([\w-]+)="([^"]*)"');
  final chs = <Channel>[];
  final groups = <String>[];
  final seen = <String>{};
  String? name;
  String logo = '';
  String tvgId = '';
  int chno = 0;
  String group = 'Sin categoría';
  final epgUrls = <String>[];
  for (final raw in const LineSplitter().convert(text)) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTM3U')) {
      for (final m in attr.allMatches(line)) {
        final k = m.group(1)!.toLowerCase();
        if (k == 'url-tvg' || k == 'x-tvg-url') {
          for (final u in m.group(2)!.split(',')) {
            if (u.trim().startsWith('http')) epgUrls.add(u.trim());
          }
        }
      }
    } else if (line.startsWith('#EXTINF')) {
      logo = '';
      tvgId = '';
      chno = 0;
      group = 'Sin categoría';
      for (final m in attr.allMatches(line)) {
        final k = m.group(1)!.toLowerCase();
        if (k == 'tvg-id') tvgId = m.group(2)!;
        if (k == 'tvg-chno') chno = int.tryParse(m.group(2)!) ?? 0;
        if (k == 'tvg-logo') logo = m.group(2)!;
        if (k == 'group-title' && m.group(2)!.trim().isNotEmpty) {
          group = m.group(2)!.trim();
        }
      }
      final comma = line.lastIndexOf(',');
      name = comma >= 0 ? line.substring(comma + 1).trim() : 'Canal';
    } else if (!line.startsWith('#') && name != null) {
      chs.add(Channel(
          name: name, logo: logo, category: group, urls: [line], epgId: tvgId, chNum: chno));
      if (seen.add(group)) groups.add(group);
      name = null;
    }
  }
  return Library(groups.map((g) => Cat(g, g)).toList(), chs, epgUrls);
}

String _s(dynamic v, String d) {
  if (v == null) return d;
  final t = '$v';
  return (t.isEmpty || t == 'null') ? d : t;
}

/// "02:05:10" -> "2 h 05 min"; "00:22:04" -> "22 min"; otro texto se deja igual.
String _niceDur(String raw) {
  final m = RegExp(r'^(\d+):(\d{2}):(\d{2})$').firstMatch(raw.trim());
  if (m == null) return raw.trim();
  return _fmtMins(int.parse(m[1]!) * 3600 + int.parse(m[2]!) * 60 + int.parse(m[3]!));
}

String _fmtMins(int secs) {
  final h = secs ~/ 3600;
  final mi = (secs % 3600) ~/ 60;
  if (h > 0) return '$h h ${mi.toString().padLeft(2, '0')} min';
  return '${mi == 0 ? 1 : mi} min';
}

String _durOf(Map info) {
  var d = _niceDur(_s(info['duration'], ''));
  if (d.isEmpty) {
    final secs = int.tryParse(_s(info['duration_secs'], ''));
    if (secs != null && secs > 0) d = _fmtMins(secs);
  }
  return d;
}

/// Lee la vigencia de user_info (exp_date en segundos; vacio, 0 o una fecha
/// lejana = sin vencimiento).
AccountInfo _parseAccount(Map ui) {
  DateTime? expires;
  final n = int.tryParse(_s(ui['exp_date'], ''));
  if (n != null && n > 0 && n < 4102444800) {
    expires = DateTime.fromMillisecondsSinceEpoch(n * 1000);
  }
  final st = _s(ui['status'], '').toLowerCase();
  return AccountInfo(
    status: st == 'null' ? '' : st,
    expires: expires,
    maxConn: _s(ui['max_connections'], ''),
    activeConn: _s(ui['active_cons'], ''),
    trial: _s(ui['is_trial'], '0') == '1',
  );
}

String _b64(dynamic v) {
  final t = _s(v, '');
  if (t.isEmpty) return '';
  try {
    return utf8.decode(base64.decode(t), allowMalformed: true);
  } catch (_) {
    return t;
  }
}

List<Cat> _cats(String body) {
  final out = <Cat>[];
  final j = jsonDecode(body);
  if (j is List) {
    for (final c in j) {
      if (c is Map) {
        out.add(Cat('${c['category_id']}', '${c['category_name']}'.trim()));
      }
    }
  }
  return out;
}

Section _buildMovies(Map<String, String> a) {
  final base = a['base']!;
  final u = Uri.encodeComponent(a['user']!);
  final p = Uri.encodeComponent(a['pass']!);
  final items = <Item>[];
  final j = jsonDecode(a['items']!);
  if (j is List) {
    for (final m in j) {
      if (m is! Map) continue;
      final id = _s(m['stream_id'], '');
      if (id.isEmpty) continue;
      final ext = _s(m['container_extension'], 'mp4');
      items.add(Item(
        id: id,
        name: '${m['name']}'.trim(),
        logo: _s(m['stream_icon'], ''),
        category: '${m['category_id']}',
        rating: _s(m['rating'], ''),
        url: '$base/movie/$u/$p/$id.$ext',
      ));
    }
  }
  return Section(_cats(a['cats']!), items);
}

Section _buildSeries(Map<String, String> a) {
  final items = <Item>[];
  final j = jsonDecode(a['items']!);
  if (j is List) {
    for (final m in j) {
      if (m is! Map) continue;
      final id = _s(m['series_id'], '');
      if (id.isEmpty) continue;
      items.add(Item(
        id: id,
        name: '${m['name']}'.trim(),
        logo: _s(m['cover'], ''),
        category: '${m['category_id']}',
        plot: _s(m['plot'], ''),
        rating: _s(m['rating'], ''),
      ));
    }
  }
  return Section(_cats(a['cats']!), items);
}

List<Episode> _buildEpisodes(Map<String, String> a) {
  final base = a['base']!;
  final u = Uri.encodeComponent(a['user']!);
  final p = Uri.encodeComponent(a['pass']!);
  final out = <Episode>[];
  final j = jsonDecode(a['body']!);
  if (j is Map) {
    final eps = j['episodes'];
    final groups = <MapEntry<String, dynamic>>[];
    if (eps is Map) {
      for (final e in eps.entries) {
        groups.add(MapEntry('${e.key}', e.value));
      }
    } else if (eps is List) {
      for (var i = 0; i < eps.length; i++) {
        groups.add(MapEntry('${i + 1}', eps[i]));
      }
    }
    for (final g in groups) {
      final list = g.value;
      if (list is! List) continue;
      for (final e in list) {
        if (e is! Map) continue;
        final id = _s(e['id'], '');
        if (id.isEmpty) continue;
        final season = int.tryParse(_s(e['season'], g.key)) ?? 1;
        final ep = int.tryParse(_s(e['episode_num'], '0')) ?? 0;
        final ext = _s(e['container_extension'], 'mp4');
        final info = e['info'];
        final plot = info is Map ? _s(info['plot'], '') : '';
        final dur = info is Map ? _durOf(info) : '';
        out.add(Episode(
          season: season,
          number: ep,
          title: _s(e['title'], 'Episodio $ep'),
          plot: plot,
          url: '$base/series/$u/$p/$id.$ext',
          duration: dur,
        ));
      }
    }
  }
  out.sort((x, y) {
    final c = x.season.compareTo(y.season);
    return c != 0 ? c : x.number.compareTo(y.number);
  });
  return out;
}

// ---------- API pública ----------

class IptvService {

  static Uri _api(Profile p, String action, [Map<String, String>? extra]) {
    final base = normalizeServer(p.server);
    return Uri.parse('$base/player_api.php').replace(queryParameters: {
      'username': p.user,
      'password': p.pass,
      'action': action,
      ...?extra,
    });
  }

  static Map<String, String> _creds(Profile p) => {
        'base': normalizeServer(p.server),
        'user': p.user,
        'pass': p.pass,
      };

  static Future<Section> loadMovies(Profile p) async {
    final r = await Future.wait([
      _get(_api(p, 'get_vod_categories'), timeoutSec: 60),
      _get(_api(p, 'get_vod_streams'), timeoutSec: 180),
    ]);
    final sec = await compute(_buildMovies, {..._creds(p), 'cats': r[0], 'items': r[1]});
    if (sec.items.isEmpty) {
      throw IptvException('Esta cuenta no trae películas.');
    }
    return sec;
  }

  static Future<Section> loadSeries(Profile p) async {
    final r = await Future.wait([
      _get(_api(p, 'get_series_categories'), timeoutSec: 60),
      _get(_api(p, 'get_series'), timeoutSec: 180),
    ]);
    final sec = await compute(_buildSeries, {..._creds(p), 'cats': r[0], 'items': r[1]});
    if (sec.items.isEmpty) {
      throw IptvException('Esta cuenta no trae series.');
    }
    return sec;
  }

  /// Sinopsis, director, genero, etc. de una pelicula (get_vod_info).
  static Future<Map<String, String>> loadMovieInfo(Profile p, String id) async {
    final body = await _get(_api(p, 'get_vod_info', {'vod_id': id}),
        timeoutSec: 30, retries: 0);
    final j = jsonDecode(body);
    final Map info = (j is Map && j['info'] is Map) ? j['info'] as Map : {};
    String g(List<String> keys) {
      for (final k in keys) {
        final v = _s(info[k], '');
        if (v.isNotEmpty) return v;
      }
      return '';
    }

    return {
      'plot': g(['plot', 'description']),
      'director': g(['director']),
      'date': g(['releasedate', 'release_date', 'releaseDate']),
      'genre': g(['genre']),
      'duration': _durOf(info),
      'rating': g(['rating', 'rating_5based']),
      'cast': g(['cast', 'actors']),
      'image': g(['movie_image', 'cover_big']),
    };
  }

  /// Guia corta del servidor para UN canal (get_short_epg).
  static Future<List<Programme>> shortEpg(Profile p, String sid) async {
    final body = await _get(
        _api(p, 'get_short_epg', {'stream_id': sid, 'limit': '12'}),
        timeoutSec: 20,
        retries: 0);
    final j = jsonDecode(body);
    final out = <Programme>[];
    if (j is Map && j['epg_listings'] is List) {
      for (final e in j['epg_listings']) {
        if (e is! Map) continue;
        final st = int.tryParse(_s(e['start_timestamp'], ''));
        final en = int.tryParse(_s(e['stop_timestamp'], ''));
        if (st == null || en == null) continue;
        out.add(Programme(
          start: DateTime.fromMillisecondsSinceEpoch(st * 1000, isUtc: true),
          stop: DateTime.fromMillisecondsSinceEpoch(en * 1000, isUtc: true),
          title: _b64(e['title']),
          desc: _b64(e['description']),
        ));
      }
    }
    return out;
  }

  /// Solo las categorias (sin bajar el catalogo): para elegir cuales bloquear.
  static Future<List<Cat>> loadVodCategories(Profile p) async =>
      _cats(await _get(_api(p, 'get_vod_categories'), timeoutSec: 40, retries: 0));

  static Future<List<Cat>> loadSeriesCategories(Profile p) async => _cats(
      await _get(_api(p, 'get_series_categories'), timeoutSec: 40, retries: 0));

  static Future<List<Episode>> loadEpisodes(Profile p, String seriesId) async {
    final body =
        await _get(_api(p, 'get_series_info', {'series_id': seriesId}), timeoutSec: 60);
    return compute(_buildEpisodes, {..._creds(p), 'body': body});
  }
  static Future<Library> connect(Profile p) async {
    final lib = p.mode == 'm3u'
        ? await _loadM3u(p.m3u.trim())
        : await _connectXtream(p);
    return arrangeLibrary(lib);
  }

  static Future<Library> _loadM3u(String url) async {
    if (url.isEmpty || Uri.tryParse(url)?.hasScheme != true) {
      throw IptvException('La URL de la lista no es válida.');
    }
    final text = await _get(Uri.parse(url), timeoutSec: 90);
    if (!text.contains('#EXTINF')) {
      throw IptvException('La URL respondió, pero no parece una lista M3U.');
    }
    final lib = await compute(_parseM3u, text);
    if (lib.channels.isEmpty) throw IptvException('La lista no trae canales.');
    return lib;
  }

  static Future<Library> _connectXtream(Profile p) async {
    final base = normalizeServer(p.server);
    if (base.isEmpty) throw IptvException('La URL del servidor no es válida.');
    if (p.user.isEmpty || p.pass.isEmpty) {
      throw IptvException('Escribe el usuario y la contraseña.');
    }
    Uri api([String? action]) => Uri.parse('$base/player_api.php').replace(
          queryParameters: {
            'username': p.user,
            'password': p.pass,
            if (action != null) 'action': action,
          },
        );
    try {
      final body = await _get(api());
      final j = jsonDecode(body);
      if (j is! Map || j['user_info'] is! Map) {
        throw IptvException(
            'El servidor respondió, pero no con datos de Xtream Codes.');
      }
      final ui = j['user_info'] as Map;
      final acc = _parseAccount(ui);
      final status = acc.status;
      // Cuenta vencida: no se entra. Al abrir la app se cierra la sesion y se
      // vuelve a la pantalla de inicio para entrar con otra cuenta.
      if (acc.expired) {
        throw AuthException(acc.expires == null
            ? 'Tu cuenta está vencida. Entra con otra cuenta.'
            : 'Tu cuenta venció el ${fmtDate(acc.expires!)}. Entra con otra cuenta.');
      }
      if ('${ui['auth']}' != '1') {
        throw AuthException(status == 'banned' || status == 'disabled'
            ? 'La cuenta está desactivada o suspendida. Entra con otra cuenta.'
            : 'Usuario o contraseña incorrectos.');
      }
      if (status.isNotEmpty && status != 'active' && status != 'null') {
        throw AuthException('La cuenta no está activa (estado: $status).');
      }
      final r = await Future.wait([
        _get(api('get_live_categories'), timeoutSec: 60),
        _get(api('get_live_streams'), timeoutSec: 120),
      ]);
      final lib = await compute(_buildXtream, {
        'base': base,
        'user': p.user,
        'pass': p.pass,
        'cats': r[0],
        'streams': r[1],
      });
      if (lib.channels.isEmpty) throw IptvException('La cuenta no trae canales.');
      return Library(lib.categories, lib.channels, lib.epgUrls, acc);
    } on AuthException {
      rethrow;
    } catch (e) {
      // Algunos paneles bloquean player_api.php pero sí entregan la lista
      // M3U: probamos esa vía antes de rendirnos.
      try {
        final m3u = Uri.parse('$base/get.php').replace(queryParameters: {
          'username': p.user,
          'password': p.pass,
          'type': 'm3u_plus',
        });
        return await _loadM3u(m3u.toString());
      } catch (_) {
        throw IptvException(friendlyError(e));
      }
    }
  }
}
