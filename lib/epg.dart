import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml_events.dart';
import 'epg_names.dart';
import 'iptv_service.dart';
import 'logos.dart';
import 'models.dart';
import 'storage.dart';

/// Guia integrada de IPTV DIGITAL MX: siempre se suma (se puede apagar en
/// Configuracion) para llenar los canales que el servidor no trae.
const String kFixedEpgUrl =
    'https://raw.githubusercontent.com/MANIMGS90/jellyfimania-epg/main/guide_roku.xml';

/// Version "ahora" (proximas horas) de la misma guia: carga mucho mas rapido y
/// se usa solo mientras termina de bajar la guia completa.
const String kFastEpgUrl =
    'https://raw.githubusercontent.com/MANIMGS90/jellyfimania-epg/main/guide_roku_now.xml';

// ---------- lectura de XMLTV (corre en otro hilo) ----------
class ParsedEpg {
  final Map<String, List<Programme>> progs; // id -> programas
  final Map<String, List<String>> keyToIds; // clave suelta -> ids de la guia
  final Map<String, String> allLoose; // clave suelta -> primer id (busqueda aproximada)
  final Map<String, String> icons; // clave suelta -> logo del canal
  const ParsedEpg(this.progs, this.keyToIds, this.allLoose,
      [this.icons = const {}]);
}

DateTime? _xt(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?\s*([+-]\d{4})?')
      .firstMatch(s.trim());
  if (m == null) return null;
  var d = DateTime.utc(
    int.parse(m[1]!),
    int.parse(m[2]!),
    int.parse(m[3]!),
    int.parse(m[4]!),
    int.parse(m[5]!),
    m[6] == null ? 0 : int.parse(m[6]!),
  );
  final off = m[7];
  if (off != null) {
    final sign = off[0] == '-' ? -1 : 1;
    final h = int.parse(off.substring(1, 3));
    final mi = int.parse(off.substring(3, 5));
    d = d.subtract(Duration(minutes: sign * (h * 60 + mi)));
  }
  return d;
}

String? _attr(XmlStartElementEvent ev, String name) {
  for (final a in ev.attributes) {
    if (a.name == name) return a.value;
  }
  return null;
}

ParsedEpg parseXmltv(Map<String, dynamic> a) {
  var bytes = a['bytes'] as Uint8List;
  if (bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
    bytes = Uint8List.fromList(GZipCodec().decode(bytes));
  }
  final text = utf8.decode(bytes, allowMalformed: true);
  final from =
      DateTime.fromMillisecondsSinceEpoch(a['from'] as int, isUtc: true);
  final to = DateTime.fromMillisecondsSinceEpoch(a['to'] as int, isUtc: true);

  final names = <String, List<String>>{};
  final progs = <String, List<Programme>>{};
  String? chId;
  final chIcon = <String, String>{};
  String? progCh;
  DateTime? pStart;
  DateTime? pStop;
  var title = '';
  var desc = '';
  String? cur;
  final buf = StringBuffer();

  for (final ev in parseEvents(text)) {
    if (ev is XmlStartElementEvent) {
      final n = ev.name;
      if (n == 'channel') {
        chId = _attr(ev, 'id')?.toLowerCase();
        if (chId != null) names.putIfAbsent(chId, () => []);
      } else if (n == 'icon' && chId != null && progCh == null) {
        final src = _attr(ev, 'src');
        if (src != null && src.startsWith('http')) chIcon[chId] = src;
      } else if (n == 'display-name' && chId != null) {
        cur = 'dn';
        buf.clear();
      } else if (n == 'programme') {
        progCh = _attr(ev, 'channel')?.toLowerCase();
        pStart = _xt(_attr(ev, 'start'));
        pStop = _xt(_attr(ev, 'stop'));
        title = '';
        desc = '';
      } else if (n == 'title' && progCh != null) {
        cur = 'title';
        buf.clear();
      } else if (n == 'desc' && progCh != null) {
        cur = 'desc';
        buf.clear();
      }
    } else if (ev is XmlTextEvent) {
      if (cur != null) buf.write(ev.value);
    } else if (ev is XmlCDATAEvent) {
      if (cur != null) buf.write(ev.value);
    } else if (ev is XmlEndElementEvent) {
      final n = ev.name;
      if (n == 'display-name' && cur == 'dn' && chId != null) {
        final t = buf.toString().trim();
        if (t.isNotEmpty) names[chId]!.add(t);
        cur = null;
      } else if (n == 'title' && cur == 'title') {
        title = buf.toString().trim();
        cur = null;
      } else if (n == 'desc' && cur == 'desc') {
        desc = buf.toString().trim();
        if (desc.length > 280) desc = desc.substring(0, 280);
        cur = null;
      } else if (n == 'channel') {
        chId = null;
      } else if (n == 'programme') {
        if (progCh != null &&
            pStart != null &&
            pStop != null &&
            pStop.isAfter(from) &&
            pStart.isBefore(to) &&
            title.isNotEmpty) {
          progs.putIfAbsent(progCh, () => []).add(
              Programme(start: pStart, stop: pStop, title: title, desc: desc));
        }
        progCh = null;
      }
    }
  }
  for (final l in progs.values) {
    l.sort((x, y) => x.start.compareTo(y.start));
  }
  // Indice por nombre (completo y cada pedazo), igual que la app de Roku.
  // Solo canales que traen programacion: se arma aqui, en el otro hilo.
  final keyToIds = <String, List<String>>{};
  final allLoose = <String, String>{};
  names.forEach((id, list) {
    if (!progs.containsKey(id)) return;
    final seen = <String>{};
    for (final nm in list) {
      for (final k in epgChannelKeys(nm)) {
        if (!seen.add(k)) continue;
        keyToIds.putIfAbsent(k, () => []).add(id);
        allLoose.putIfAbsent(k, () => id);
      }
    }
  });
  final icons = <String, String>{};
  chIcon.forEach((id, src) {
    for (final nm in names[id] ?? const <String>[]) {
      final k = epgLooseKey(nm);
      if (k.isNotEmpty) icons.putIfAbsent(k, () => src);
    }
  });
  return ParsedEpg(progs, keyToIds, allLoose, icons);
}

// ---------- fuentes y controlador ----------
class EpgSource {
  final String label;
  final String url;
  final bool temp; // fuente rapida: se deja de usar cuando baja la guia completa
  String status = 'pendiente'; // pendiente | cargando | ok | error: ...
  Map<String, List<Programme>> progs = {};
  Map<String, List<String>> keyToIds = {};
  Map<String, String> allLoose = {};
  Map<String, List<String>>? _buckets;
  final Map<String, String?> _fuzzyMemo = {};
  EpgSource(this.label, this.url, {this.temp = false});
  bool get ok => status == 'ok';
  bool get done => status == 'ok' || status.startsWith('error');

  /// Canal de la guia mas parecido (nombres abreviados o con letras cambiadas).
  String? fuzzyId(String fk) {
    if (fk.length < 2) return null;
    if (_fuzzyMemo.containsKey(fk)) return _fuzzyMemo[fk];
    String? hit;
    final al = epgFuzzyAlias(fk);
    if (al.isNotEmpty && allLoose.containsKey(al)) hit = al;
    if (hit == null && fk.length >= 4) {
      _buckets ??= _makeBuckets();
      var best = 9999;
      final maxLen = (fk.length * 10) ~/ 6;
      for (var lb = fk.length; lb <= maxLen; lb++) {
        final lst = _buckets!['${fk[0]}|$lb'];
        if (lst == null) continue;
        for (final ek in lst) {
          final sc = epgFuzzyScore(fk, ek);
          if (sc >= 0 && sc < best) {
            best = sc;
            hit = ek;
          }
        }
      }
    }
    final id = hit == null ? null : allLoose[hit];
    _fuzzyMemo[fk] = id;
    return id;
  }

  Map<String, List<String>> _makeBuckets() {
    final b = <String, List<String>>{};
    for (final k in allLoose.keys) {
      if (k.length >= 4) b.putIfAbsent('${k[0]}|${k.length}', () => []).add(k);
    }
    return b;
  }
}

class EpgController extends ChangeNotifier {
  final List<EpgSource> sources = [];
  bool loading = false;
  bool providerOn = true; // interruptor "usar la guia del servidor"
  int _gen = 0;
  bool _disposed = false;
  bool _fuzzy = false; // busqueda aproximada lista (se activa al terminar de cargar)
  final Map<String, List<Programme>> _memo = {};
  final Map<String, List<String>> _chKeys = {};
  DateTime _memoStamp = DateTime.now();

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  int get loadedCount =>
      sources.where((s) => !s.temp && s.done).length;
  int get totalCount => sources.where((s) => !s.temp).length;

  /// Orden de prioridad: servidor, lista M3U, guia integrada (fija) y su version
  /// rapida, URLs del usuario. Todas se bajan a la vez.
  Future<void> load(Profile p, Library lib) async {
    final gen = ++_gen;
    loading = true;
    _fuzzy = false;
    sources.clear();
    _memo.clear();
    _chKeys.clear();
    notifyListeners();

    final useProvider = await Store.getFlag('epg_provider', true);
    providerOn = useProvider;
    final extras = await Store.epgUrls();
    if (gen != _gen) return;

    final seen = <String>{};
    void add(String label, String url, {bool temp = false}) {
      if (seen.add(url)) sources.add(EpgSource(label, url, temp: temp));
    }

    if (useProvider) {
      if (p.mode == 'xtream') {
        final base = normalizeServer(p.server);
        add(
            'Servidor',
            '$base/xmltv.php?username=${Uri.encodeQueryComponent(p.user)}'
                '&password=${Uri.encodeQueryComponent(p.pass)}');
      }
      for (final u in lib.epgUrls) {
        add('Lista M3U', u);
      }
    }
    // La guia integrada es FIJA: siempre se carga (despues del servidor) para
    // llenar los canales que el servidor no trae. No se puede apagar ni borrar.
    add('IPTV DIGITAL MX', kFixedEpgUrl);
    add('IPTV DIGITAL MX (rápida)', kFastEpgUrl, temp: true);
    for (final u in extras) {
      add('Externa', u);
    }
    notifyListeners();

    await Future.wait([for (final s in sources) _loadOne(s, gen)]);
    if (gen != _gen) return;
    await _prepare(lib.channels, gen);
    if (gen == _gen) {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _loadOne(EpgSource s, int gen) async {
    s.status = 'cargando';
    try {
      final r = await http
          .get(Uri.parse(s.url), headers: kHeaders)
          .timeout(const Duration(seconds: 150));
      if (r.statusCode != 200) {
        throw IptvException('El servidor respondió con error ${r.statusCode}.');
      }
      final now = DateTime.now().toUtc();
      final parsed = await compute(parseXmltv, {
        'bytes': r.bodyBytes,
        'from': now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
        'to': now.add(const Duration(hours: 14)).millisecondsSinceEpoch,
      });
      if (gen != _gen) return;
      s.progs = parsed.progs;
      s.keyToIds = parsed.keyToIds;
      s.allLoose = parsed.allLoose;
      LogoService.i.addGuide(parsed.icons);
      s.status = s.progs.isEmpty ? 'error: la guía no trae programas' : 'ok';
    } catch (e) {
      s.status = 'error: ${friendlyError(e)}';
    }
    if (gen == _gen) {
      _memo.clear();
      notifyListeners();
    }
  }

  /// Cuando termina la descarga: enlaza TODOS los canales (nombre exacto y luego
  /// aproximado) por tandas, para no trabar la pantalla.
  Future<void> _prepare(List<Channel> channels, int gen) async {
    _fuzzy = true;
    _memo.clear();
    final sw = Stopwatch()..start();
    for (var i = 0; i < channels.length; i++) {
      if (gen != _gen) return;
      forChannel(channels[i]);
      if (i % 100 == 99) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        if (sw.elapsed.inSeconds > 45) break; // limite como en el Roku
      }
    }
    if (gen == _gen) notifyListeners();
  }

  bool get _mainFixedDone {
    for (final s in sources) {
      if (!s.temp && s.url == kFixedEpgUrl) return s.done;
    }
    return true;
  }

  List<String> _keysOf(Channel c) =>
      _chKeys.putIfAbsent(c.key, () => epgChannelKeys(c.name));

  // Algunos servidores mandan un solo "programa" larguisimo (ej. BITME
  // 01:00-07:00: "Programacion continua, sin horario fijo"). No es programacion
  // real: se trata como si el servidor no trajera guia de ese canal para que
  // la guia integrada (o la siguiente fuente) lo llene con programas de verdad.
  static final _fillerRx = RegExp(
      r'programaci[oó]n continua|sin horario|contenido continuo|24\s*horas|24\s*/\s*7',
      caseSensitive: false);

  static bool _isFiller(Programme p) =>
      p.stop.difference(p.start).inMinutes >= 300 || _fillerRx.hasMatch(p.desc);

  /// Hay programacion REAL vigente o futura (ignora los programas "relleno").
  bool _current(List<Programme> l, DateTime now) =>
      l.any((p) => p.stop.isAfter(now) && !_isFiller(p));

  /// Programas del canal. El servidor es la fuente principal; si no trae
  /// programacion vigente para ese canal, se rellena con la siguiente fuente:
  /// guia integrada y luego las URL externas. Se busca por tvg-id, por nombre
  /// (completo y por pedazos) y, al final, por nombre aproximado.
  List<Programme> forChannel(Channel c) {
    final nowT = DateTime.now();
    if (nowT.difference(_memoStamp).inMinutes >= 10) {
      _memo.clear();
      _memoStamp = nowT;
    }
    final hit = _memo[c.key];
    if (hit != null) return hit;
    final now = nowT.toUtc();
    final skipTemp = _mainFixedDone;
    final active = [
      for (final s in sources)
        if (s.ok && !(s.temp && skipTemp)) s
    ];
    final keys = _keysOf(c);
    List<Programme>? stale;
    List<Programme> res = const [];
    var found = false;

    // 1) id del canal y nombre exacto, fuente por fuente
    for (final s in active) {
      final l = _exact(s, c, keys, now);
      if (l == null) continue;
      if (_current(l, now)) {
        res = l;
        found = true;
        break;
      }
      stale ??= l;
    }
    // 2) nombre aproximado (abreviado o con letras cambiadas)
    if (!found && _fuzzy) {
      for (final s in active) {
        List<Programme>? l;
        for (final k in keys) {
          final id = s.fuzzyId(k);
          if (id == null) continue;
          final pl = s.progs[id];
          if (pl != null && pl.isNotEmpty) {
            l = pl;
            break;
          }
        }
        if (l == null) continue;
        if (_current(l, now)) {
          res = l;
          found = true;
          break;
        }
        stale ??= l;
      }
    }
    if (!found && stale != null) res = stale;
    _memo[c.key] = res;
    return res;
  }

  List<Programme>? _exact(
      EpgSource s, Channel c, List<String> keys, DateTime now) {
    if (c.epgId.isNotEmpty) {
      final l = s.progs[c.epgId.toLowerCase()];
      if (l != null && l.isNotEmpty) return l;
    }
    for (final k in keys) {
      final ids = s.keyToIds[k];
      if (ids == null) continue;
      // varios ids con el mismo nombre (ej. A&E de varios paises): el primero
      // con programacion vigente
      List<Programme>? best;
      for (final id in ids) {
        final l = s.progs[id];
        if (l == null || l.isEmpty) continue;
        if (_current(l, now)) return l;
        best ??= l;
      }
      if (best != null) return best;
    }
    return null;
  }

  Programme? nowOf(Channel c) {
    final now = DateTime.now().toUtc();
    for (final p in forChannel(c)) {
      if (!p.start.isAfter(now) && p.stop.isAfter(now)) return p;
    }
    return null;
  }

  Programme? nextOf(Channel c) {
    final now = DateTime.now().toUtc();
    for (final p in forChannel(c)) {
      if (p.start.isAfter(now)) return p;
    }
    return null;
  }
}
