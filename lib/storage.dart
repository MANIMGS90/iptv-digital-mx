import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';

class Store {
  // ---- datos separados por perfil ----
  // Favoritos, "continuar viendo", ultimo canal y preferencias de la guia se
  // guardan por perfil (servidor + usuario): dos cuentas, aunque sean del mismo
  // servidor, NO comparten nada.
  static String _ns = '';

  static String _nsOf(Profile p) =>
      md5.convert(utf8.encode(p.id)).toString().substring(0, 12);

  /// Se llama al entrar con un perfil (antes de abrir el Home).
  static void setActive(Profile p) => _ns = _nsOf(p);

  /// Nombre de llave propio del perfil activo.
  static String pk(String base) => _ns.isEmpty ? base : '$base@$_ns';

  static Future<List<Profile>> profiles() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString('profiles');
    if (raw == null) return [];
    try {
      final l = jsonDecode(raw) as List;
      return l
          .map((e) => Profile.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveProfile(Profile p) async {
    final sp = await SharedPreferences.getInstance();
    final list = await profiles();
    list.removeWhere((e) => e.id == p.id);
    list.insert(0, p);
    await sp.setString('profiles', jsonEncode(list.map((e) => e.toJson()).toList()));
    await sp.setString('last', p.id);
  }

  static Future<void> deleteProfile(Profile p) async {
    final sp = await SharedPreferences.getInstance();
    final list = await profiles();
    list.removeWhere((e) => e.id == p.id);
    await sp.setString('profiles', jsonEncode(list.map((e) => e.toJson()).toList()));
    if (sp.getString('last') == p.id) await sp.remove('last');
    // al borrar el perfil se borran tambien sus datos propios
    final ns = _nsOf(p);
    for (final b in [
      'favs',
      'progress',
      'lastChannel',
      'guide_cat',
      'guide_fav',
      'guide_only'
    ]) {
      await sp.remove('$b@$ns');
    }
  }

  static Future<Profile?> lastProfile() async {
    final sp = await SharedPreferences.getInstance();
    final last = sp.getString('last');
    if (last == null) return null;
    for (final p in await profiles()) {
      if (p.id == last) return p;
    }
    return null;
  }

  static Future<void> clearLast() async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove('last');
  }

  static Future<Set<String>> favorites() async {
    final sp = await SharedPreferences.getInstance();
    return (sp.getStringList(pk('favs')) ?? <String>[]).toSet();
  }

  static Future<void> saveFavorites(Set<String> f) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setStringList(pk('favs'), f.toList());
  }

  // ---------- Continuar viendo ----------
  static Future<Map<String, dynamic>> _progressMap() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(pk('progress'));
    if (raw == null) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveProgress(String key, Map<String, dynamic> rec) async {
    final sp = await SharedPreferences.getInstance();
    final m = await _progressMap();
    m[key] = rec;
    if (m.length > 100) {
      final keys = m.keys.toList()
        ..sort((a, b) => ((m[a]['t'] ?? 0) as num).compareTo((m[b]['t'] ?? 0) as num));
      for (final k in keys.take(m.length - 100)) {
        m.remove(k);
      }
    }
    await sp.setString(pk('progress'), jsonEncode(m));
  }

  static Future<void> clearProgress(String key) async {
    final sp = await SharedPreferences.getInstance();
    final m = await _progressMap();
    if (m.remove(key) != null) {
      await sp.setString(pk('progress'), jsonEncode(m));
    }
  }

  static Future<Map<String, dynamic>?> progress(String key) async {
    final m = await _progressMap();
    final r = m[key];
    return r is Map ? Map<String, dynamic>.from(r) : null;
  }

  static Future<List<Map<String, dynamic>>> recentProgress({int limit = 12}) async {
    final m = await _progressMap();
    final list = <Map<String, dynamic>>[];
    for (final v in m.values) {
      if (v is Map) list.add(Map<String, dynamic>.from(v));
    }
    list.sort((a, b) => ((b['t'] ?? 0) as num).compareTo((a['t'] ?? 0) as num));
    return list.take(limit).toList();
  }

  static Future<Map<String, dynamic>?> lastForShow(String showId) async {
    for (final r in await recentProgress(limit: 100)) {
      if ('${r['showId']}' == showId) return r;
    }
    return null;
  }

  static Future<String?> lastChannel() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getString(pk('lastChannel'));
  }

  static Future<void> setLastChannel(String key) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(pk('lastChannel'), key);
  }

  // ---------- Guia de programacion ----------
  static Future<List<String>> epgUrls() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getStringList('epgUrls') ?? <String>[];
  }

  static Future<void> saveEpgUrls(List<String> l) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setStringList('epgUrls', l);
  }

  static Future<String?> getStr(String k) async {
    final sp = await SharedPreferences.getInstance();
    return sp.getString(k);
  }

  static Future<void> setStr(String k, String v) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(k, v);
  }

  static Future<bool> getFlag(String k, bool def) async {
    final sp = await SharedPreferences.getInstance();
    return sp.getBool(k) ?? def;
  }

  static Future<void> setFlag(String k, bool v) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(k, v);
  }
}
