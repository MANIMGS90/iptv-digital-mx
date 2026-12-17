class Channel {
  final String name;
  final String logo;
  final String category;
  final List<String> urls;
  final String epgId; // tvg-id / epg_channel_id
  final String sid; // stream_id de Xtream (para la guia corta)
  final int chNum; // numero de canal del proveedor (0 = sin numero)
  final Map<String, String> meta; // kind, show, showId (peliculas/series)
  const Channel({
    required this.name,
    required this.logo,
    required this.category,
    required this.urls,
    this.epgId = '',
    this.sid = '',
    this.chNum = 0,
    this.meta = const {},
  });
  String get key => urls.first;
}

class Cat {
  final String id;
  final String name;
  const Cat(this.id, this.name);
}

class Library {
  final List<Cat> categories;
  final List<Channel> channels;
  final List<String> epgUrls; // url-tvg del encabezado de una lista M3U
  final AccountInfo? account; // vigencia y estado (solo cuentas Xtream)
  const Library(this.categories, this.channels,
      [this.epgUrls = const [], this.account]);
}

/// Estado y vigencia de la cuenta, tal como los informa el servidor.
class AccountInfo {
  final String status; // active, expired, banned, disabled...
  final DateTime? expires; // null = sin vencimiento
  final String maxConn;
  final String activeConn;
  final bool trial;
  const AccountInfo({
    this.status = '',
    this.expires,
    this.maxConn = '',
    this.activeConn = '',
    this.trial = false,
  });

  bool get expired =>
      status == 'expired' ||
      (expires != null && expires!.isBefore(DateTime.now()));
}

class Profile {
  final String name;
  final String mode; // 'xtream' o 'm3u'
  final String server;
  final String user;
  final String pass;
  final String m3u;
  const Profile({
    required this.name,
    required this.mode,
    this.server = '',
    this.user = '',
    this.pass = '',
    this.m3u = '',
  });

  String get id => '$mode|$server|$user|$m3u';

  Map<String, dynamic> toJson() => {
        'name': name,
        'mode': mode,
        'server': server,
        'user': user,
        'pass': pass,
        'm3u': m3u,
      };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        name: '${j['name'] ?? ''}',
        mode: '${j['mode'] ?? 'xtream'}',
        server: '${j['server'] ?? ''}',
        user: '${j['user'] ?? ''}',
        pass: '${j['pass'] ?? ''}',
        m3u: '${j['m3u'] ?? ''}',
      );
}

/// Pelicula o serie (segun la seccion). En peliculas [url] ya es reproducible;
/// en series [id] sirve para pedir los episodios.
class Item {
  final String id;
  final String name;
  final String logo;
  final String category;
  final String plot;
  final String rating;
  final String url;
  const Item({
    required this.id,
    required this.name,
    required this.logo,
    required this.category,
    this.plot = '',
    this.rating = '',
    this.url = '',
  });
}

class Section {
  final List<Cat> categories;
  final List<Item> items;
  const Section(this.categories, this.items);
}

class Episode {
  final int season;
  final int number;
  final String title;
  final String plot;
  final String url;
  final String duration; // ej. "22 min" (si el servidor la trae)
  const Episode({
    required this.season,
    required this.number,
    required this.title,
    required this.plot,
    required this.url,
    this.duration = '',
  });
}

/// Un programa de la guia (horas en UTC).
class Programme {
  final DateTime start;
  final DateTime stop;
  final String title;
  final String desc;
  const Programme({
    required this.start,
    required this.stop,
    required this.title,
    this.desc = '',
  });
}
