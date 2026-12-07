import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';

class Store {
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
    return (sp.getStringList('favs') ?? <String>[]).toSet();
  }

  static Future<void> saveFavorites(Set<String> f) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setStringList('favs', f.toList());
  }
}
