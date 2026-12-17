import 'models.dart';

/// Id estable de un canal para recordar el ultimo visto (como en el Roku:
/// el id de Xtream no cambia aunque cambie la extension .ts/.m3u8 de la URL).
String stableId(Channel c) => c.sid.isNotEmpty ? 'sid:${c.sid}' : c.key;

/// dd/MM/aaaa HH:mm (hora local)
String fmtDate(DateTime d) {
  final l = d.toLocal();
  return '${_two(l.day)}/${_two(l.month)}/${l.year} ${_two(l.hour)}:${_two(l.minute)}';
}

String _two(int n) => n.toString().padLeft(2, '0');

String fmtDur(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  return h > 0 ? '$h:${_two(m)}:${_two(s)}' : '${_two(m)}:${_two(s)}';
}

/// Hora local HH:mm de una fecha en UTC.
String fmtClock(DateTime t) {
  final l = t.toLocal();
  return '${_two(l.hour)}:${_two(l.minute)}';
}
