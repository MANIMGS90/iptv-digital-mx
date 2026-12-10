import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml_events.dart';
import 'iptv_service.dart';
import 'models.dart';
import 'storage.dart';

/// Guia integrada de IPTV DIGITAL MX: siempre se suma (se puede apagar en
/// Configuracion) para llenar los canales que el servidor no trae.
const String kFixedEpgUrl =
    'https://raw.githubusercontent.com/MANIMGS90/jellyfimania-epg/main/guide_roku.xml';

// ---------- clave "suelta" de un nombre de canal ----------
const _stop = {
  'hd', 'fhd', 'sd', 'uhd', '4k', 'latino', 'latinoamerica', 'latam',
  'mexico', 'mx', 'usa', 'us', 'hevc', 'raw', 'canal', 'mex', 'arg', 'chi',
  'col', 'per', 'ch', 'dtv', 'dth', 'ott', 'op1', 'op2', 'op3', 'op4',
  '720p', '1080p', 'test', 'channel',
};

/// "CINE | A&E FHD" -> "ae", "E\$PN" -> "espn", "HBO F@M1LY" -> "hbofamily".
String epgKey(String s) {
  var t = s.toLowerCase();
  final bar = t.lastIndexOf('|');
  if (bar >= 0 && bar < t.length - 1) t = t.substring(bar + 1);
  t = t.replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ');
  const from = 'áéíóúüñ';
  const to = 'aeiouun';
  for (var i = 0; i < from.length; i++) {
    t = t.replaceAll(from[i], to[i]);
  }
  t = t.replaceAll(r'$', 's').replaceAll('@', 'a');
  t = t.replaceAllMapped(RegExp(r'(?<=[a-z])0(?=[a-z])'), (_) => 'o');
  t = t.replaceAllMapped(RegExp(r'(?<=[a-z])1(?=[a-z])'), (_) => 'i');
  t = t.replaceAllMapped(RegExp(r'(?<=[a-z])3(?=[a-z])'), (_) => 'e');
  t = t.replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
  final out = StringBuffer();
  for (final w in t.split(' ')) {
    if (w.isEmpty || _stop.contains(w)) continue;
    out.write(w);
  }
  final r = out.toString();
  return r.length < 2 ? '' : r;
}

// ---------- lectura de XMLTV (corre en otro hilo) ----------
class ParsedEpg {
  final Map<String, List<String>> names; // id -> nombres
  final Map<String, List<Programme>> progs; // id -> programas
  const ParsedEpg(this.names, this.progs);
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
  return ParsedEpg(names, progs);
}

// ---------- fuentes y controlador ----------
class EpgSource {
  final String label;
  final String url;
  String status = 'pendiente'; // pendiente | cargando | ok | error: ...
  Map<String, List<Programme>> progs = {};
  Map<String, String> keyToId = {};
  EpgSource(this.label, this.url);
  bool get ok => status == 'ok';
}

class EpgController extends ChangeNotifier {
  final List<EpgSource> sources = [];
  bool loading = false;
  int _gen = 0;
  bool _disposed = false;
  final Map<String, List<Programme>> _memo = {};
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

  int get loadedCount => sources.where((s) => s.status == 'ok' || s.status.startsWith('error')).length;

  /// Orden de prioridad: servidor, lista M3U, guia integrada (fija), URLs del usuario.
  Future<void> load(Profile p, Library lib) async {
    final gen = ++_gen;
    loading = true;
    sources.clear();
    _memo.clear();
    notifyListeners();

    final useProvider = await Store.getFlag('epg_provider', true);
    final extras = await Store.epgUrls();
    if (gen != _gen) return;

    final seen = <String>{};
    void add(String label, String url) {
      if (seen.add(url)) sources.add(EpgSource(label, url));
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
    for (final u in extras) {
      add('Externa', u);
    }
    notifyListeners();

    await Future.wait([for (final s in sources) _loadOne(s, gen)]);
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
      final k = <String, String>{};
      parsed.names.forEach((id, list) {
        final idKey = epgKey(id);
        if (idKey.isNotEmpty) k.putIfAbsent(idKey, () => id);
        for (final n in list) {
          final nk = epgKey(n);
          if (nk.isNotEmpty) k.putIfAbsent(nk, () => id);
        }
      });
      s.keyToId = k;
      s.status = s.progs.isEmpty ? 'error: la guía no trae programas' : 'ok';
    } catch (e) {
      s.status = 'error: ${friendlyError(e)}';
    }
    if (gen == _gen) {
      _memo.clear();
      notifyListeners();
    }
  }

  /// Programas del canal. El servidor es la fuente principal; si no trae
  /// programacion vigente (que no haya terminado) para ese canal, se rellena
  /// con la siguiente fuente: guia integrada y luego las URL externas.
  List<Programme> forChannel(Channel c) {
    final nowT = DateTime.now();
    if (nowT.difference(_memoStamp).inMinutes >= 10) {
      _memo.clear();
      _memoStamp = nowT;
    }
    final hit = _memo[c.key];
    if (hit != null) return hit;
    final now = nowT.toUtc();
    List<Programme> res = const [];
    List<Programme>? stale;
    final ck = epgKey(c.name);
    for (final s in sources) {
      if (!s.ok) continue;
      List<Programme>? l;
      if (c.epgId.isNotEmpty) l = s.progs[c.epgId.toLowerCase()];
      if (l == null && ck.isNotEmpty) {
        final id = s.keyToId[ck];
        if (id != null) l = s.progs[id];
      }
      if (l == null || l.isEmpty) continue;
      if (l.any((p) => p.stop.isAfter(now))) {
        res = l;
        stale = null;
        break;
      }
      stale ??= l;
    }
    if (res.isEmpty && stale != null) res = stale;
    _memo[c.key] = res;
    return res;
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
