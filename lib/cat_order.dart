import 'epg_names.dart';
import 'models.dart';
import 'parental.dart';

/// Orden de las categorias de TV en vivo (como en el Roku):
///  1 Mexico, 2 Cine, 3 Infantil, 4 Musica, 5 Cultura, 6 Deportes y eventos,
///  7 todo lo 24/7, 8 las demas (incluye radio), 9 Adultos (al final).
/// Dentro de cada grupo se respeta el orden del proveedor.
final _rx247 = RegExp(r'\b24 ?x? ?7\b');
final _rxMx = RegExp(r'mexi|televisa|azteca|multimedios|\b(mx|mex)\b');
final _rxKids =
    RegExp(r'infantil|infant|\bkids|\bninos|cartoon|dibujos|\bjunior|disney|\bnick');
final _rxMusic = RegExp(r'music|\bmtv\b|karaoke|concierto');
final _rxSport = RegExp(r'deporte|sport|futbol|football|soccer|\bliga\b|\bligue\b|'
    r'league|\bcopa\b|libertadores|serie a\b|formula|\bf1\b|\bmotor|dazn|espn|tudn|'
    r'evento|\bevent|\bppv\b|\b(nba|nfl|mlb|nhl|mls|ncaa\w?|wnba|ufc|wwe|lmp)\b|'
    r'lucha|boxeo|boxing|fight|golf|tenis|tennis|beisbol|baseball|hipica|\brfef\b');
final _rxCulture = RegExp(
    r'cultura|documental|documentar|history|historia|discovery|nat ?geo|ciencia|science');
final _rxCine = RegExp(r'\bcine|premium|pelicula|movie|\bhbo\b|estreno');

/// Posicion de una categoria segun su nombre (menor = va primero).
int categoryRank(String name) {
  final t = searchNorm(name); // sin acentos, emojis ni letras "disfrazadas"
  if (isAdultName(name) || isAdultName(t)) return 90;
  if (_rx247.hasMatch(t)) return 70;
  if (t == 'mexico') return 10; // la categoria "MEXICO" va hasta arriba
  if (_rxMx.hasMatch(t)) return 11;
  if (_rxKids.hasMatch(t)) return 30;
  if (_rxMusic.hasMatch(t)) return 40;
  if (_rxSport.hasMatch(t)) return 60;
  if (_rxCulture.hasMatch(t)) return 50;
  if (t.contains('cine premium')) return 20;
  if (_rxCine.hasMatch(t)) return 21;
  return 80; // las demas
}

/// Reordena categorias y canales para que la guia, el menu y el cambio de
/// canal con arriba/abajo sigan el mismo orden.
Library arrangeLibrary(Library lib) {
  final rank = {for (final c in lib.categories) c.id: categoryRank(c.name)};
  final order = List<int>.generate(lib.categories.length, (i) => i)
    ..sort((a, b) {
      final r = rank[lib.categories[a].id]!
          .compareTo(rank[lib.categories[b].id]!);
      return r != 0 ? r : a.compareTo(b);
    });
  final cats = [for (final i in order) lib.categories[i]];

  final groups = <String, List<Channel>>{for (final c in cats) c.id: []};
  final loose = <Channel>[]; // canales sin categoria conocida
  for (final ch in lib.channels) {
    (groups[ch.category] ?? loose).add(ch);
  }
  // los sueltos van con "las demas": antes de adultos
  final channels = <Channel>[
    for (final c in cats)
      if (rank[c.id]! < 90) ...groups[c.id]!,
    ...loose,
    for (final c in cats)
      if (rank[c.id]! >= 90) ...groups[c.id]!,
  ];
  return Library(cats, channels, lib.epgUrls, lib.account);
}
