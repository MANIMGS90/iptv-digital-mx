import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _adultRx = RegExp(
    r'\b(adult(?!\s*swim)\w*|xxx|porn\w*|erotic\w*|erotico\w*|sexo|sexy|hentai|playboy|penthouse|hustler|brazzers|dorcel|nsfw|redlight)\b|\+\s?18|18\s?\+');

/// ¿El nombre de una categoria es para adultos? (ADULTOS, XXX, +18, 18+, PORN...)
bool isAdultName(String name) {
  var t = name.toLowerCase();
  const from = 'áéíóúü';
  const to = 'aeiouu';
  for (var i = 0; i < from.length; i++) {
    t = t.replaceAll(from[i], to[i]);
  }
  return _adultRx.hasMatch(t);
}

/// Control parental: PIN de 4 numeros, categorias bloqueadas y bloqueo
/// automatico de categorias para adultos. Una categoria desbloqueada con el
/// PIN queda abierta solo mientras la app esta abierta.
class Parental extends ChangeNotifier {
  Parental._();
  static final Parental i = Parental._();

  String? _hash;
  String? _salt;
  Set<String> blocked = {}; // 'live:12', 'vod:5', 'series:7'
  bool autoAdult = true;
  final Set<String> _unlocked = {};

  bool get hasPin => _hash != null;

  Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    _hash = sp.getString('par_hash');
    _salt = sp.getString('par_salt');
    blocked = (sp.getStringList('par_blocked') ?? <String>[]).toSet();
    autoAdult = sp.getBool('par_adult') ?? true;
    if (_hash == null || _salt == null) {
      _hash = null;
      _salt = null;
    }
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    if (_hash == null) {
      await sp.remove('par_hash');
      await sp.remove('par_salt');
      await sp.remove('par_blocked');
      await sp.remove('par_adult');
    } else {
      await sp.setString('par_hash', _hash!);
      await sp.setString('par_salt', _salt!);
      await sp.setStringList('par_blocked', blocked.toList());
      await sp.setBool('par_adult', autoAdult);
    }
  }

  String _h(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  bool verify(String pin) => _hash != null && _h(pin, _salt!) == _hash;

  Future<void> setPin(String pin) async {
    final r = Random.secure();
    _salt = List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join();
    _hash = _h(pin, _salt!);
    await _save();
    notifyListeners();
  }

  /// Quita el PIN y TODO el bloqueo: la app queda como al inicio.
  Future<void> clearAll() async {
    _hash = null;
    _salt = null;
    blocked = {};
    autoAdult = true;
    _unlocked.clear();
    await _save();
    notifyListeners();
  }

  Future<void> setAutoAdult(bool v) async {
    autoAdult = v;
    await _save();
    notifyListeners();
  }

  Future<void> setBlocked(String key, bool on) async {
    if (on) {
      blocked.add(key);
    } else {
      blocked.remove(key);
    }
    await _save();
    notifyListeners();
  }

  void unlockSession(String key) {
    _unlocked.add(key);
    notifyListeners();
  }

  void relockAll() {
    _unlocked.clear();
    notifyListeners();
  }

  /// kind: 'live', 'vod' o 'series'.
  bool isLocked(String kind, String catId, String catName) {
    if (_hash == null) return false;
    final key = '$kind:$catId';
    if (_unlocked.contains(key)) return false;
    return blocked.contains(key) || (autoAdult && isAdultName(catName));
  }
}
