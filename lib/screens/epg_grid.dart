import 'package:flutter/material.dart';
import '../logos.dart';
import '../main.dart';
import '../models.dart';
import '../util.dart';

/// Hora local (UTC) redondeada hacia abajo a la media hora.
DateTime floor30(DateTime utc) {
  final l = utc.toLocal();
  return DateTime(l.year, l.month, l.day, l.hour, l.minute < 30 ? 0 : 30)
      .toUtc();
}

/// Guia tipo TiviMate: linea de tiempo continua, canales a la izquierda,
/// cada programa con ancho proporcional a su duracion y linea roja "ahora".
/// Todo el estado (foco, hora de inicio) vive en el padre; aqui solo se dibuja.
class EpgGridPanel extends StatelessWidget {
  final List<Channel> channels;
  final List<Programme> Function(Channel) progsOf;
  final int focusIndex;
  final DateTime t0; // inicio de la ventana visible (UTC)
  final ScrollController scroll;
  final double rowH;
  final double channelW;
  final double spanMin; // minutos visibles
  final Set<String> favs;
  final String playingKey;
  final void Function(int index) onTapChannel;
  final void Function(int index) onTapProgram;
  final void Function(double minutes) onShift;
  final VoidCallback onDragEnd;
  final int Function(Channel) numOf;
  final String Function(Channel)? catOf; // si se pasa, muestra la categoria bajo el nombre

  const EpgGridPanel({
    super.key,
    required this.channels,
    required this.progsOf,
    required this.focusIndex,
    required this.t0,
    required this.scroll,
    required this.rowH,
    required this.channelW,
    required this.spanMin,
    required this.favs,
    required this.playingKey,
    required this.onTapChannel,
    required this.onTapProgram,
    required this.onShift,
    required this.onDragEnd,
    required this.numOf,
    this.catOf,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, cons) {
      final progW = cons.maxWidth - channelW;
      final ppm = progW / spanMin; // pixeles por minuto
      final t1 = t0.add(Duration(minutes: spanMin.round()));
      final now = DateTime.now().toUtc();
      final nowX = now.difference(t0).inSeconds / 60.0 * ppm;

      // marcas cada 30 min
      final ticks = <Widget>[];
      final l0 = t0.toLocal();
      var tick = DateTime(l0.year, l0.month, l0.day, l0.hour, l0.minute)
          .add(Duration(minutes: (30 - l0.minute % 30) % 30));
      while (tick.toUtc().isBefore(t1)) {
        final x = tick.toUtc().difference(t0).inSeconds / 60.0 * ppm;
        ticks.add(Positioned(
          left: x + 4,
          top: 0,
          bottom: 0,
          child: Center(
            child: Text(fmtClock(tick.toUtc()),
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ),
        ));
        ticks.add(Positioned(
          left: x,
          top: 6,
          bottom: 6,
          child: Container(width: 1, color: Colors.white12),
        ));
        tick = tick.add(const Duration(minutes: 30));
      }

      return Column(
        children: [
          SizedBox(
            height: 28,
            child: Row(
              children: [
                SizedBox(
                  width: channelW,
                  child: Center(
                    child: Text('Hoy ${fmtClock(now)}',
                        style: const TextStyle(
                            color: kAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 13)),
                  ),
                ),
                Expanded(child: ClipRect(child: Stack(children: ticks))),
              ],
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragUpdate: (d) => onShift(-d.delta.dx / ppm),
              onHorizontalDragEnd: (_) => onDragEnd(),
              onHorizontalDragCancel: onDragEnd,
              child: Stack(
                children: [
                  ListView.builder(
                    controller: scroll,
                    itemExtent: rowH,
                    itemCount: channels.length,
                    itemBuilder: (_, i) =>
                        _row(context, i, ppm, progW, t1, now),
                  ),
                  if (nowX >= 0 && nowX <= progW)
                    Positioned(
                      left: channelW + nowX,
                      top: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        child: Container(width: 2, color: Colors.redAccent),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _row(BuildContext ctx, int i, double ppm, double progW, DateTime t1,
      DateTime now) {
    final c = channels[i];
    final focused = i == focusIndex;
    final playing = c.key == playingKey;
    final progs = progsOf(c);

    final blocks = <Widget>[];
    for (final p in progs) {
      if (!p.stop.isAfter(t0) || !p.start.isBefore(t1)) continue;
      final s = p.start.isBefore(t0) ? t0 : p.start;
      final e = p.stop.isAfter(t1) ? t1 : p.stop;
      final left = s.difference(t0).inSeconds / 60.0 * ppm;
      final w = e.difference(s).inSeconds / 60.0 * ppm - 2;
      if (w < 3) continue;
      final airing = !p.start.isAfter(now) && p.stop.isAfter(now);
      blocks.add(Positioned(
        left: left,
        top: 2,
        bottom: 2,
        width: w,
        child: InkWell(
          onTap: () => onTapProgram(i),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: airing
                  ? kViolet.withOpacity(0.6)
                  : const Color(0xFF1B1B3A),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                  color: focused ? kAccent.withOpacity(0.7) : Colors.white10),
            ),
            child: w < 56
                ? const SizedBox.shrink()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(p.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600)),
                      if (w > 110)
                        Text('${fmtClock(p.start)} - ${fmtClock(p.stop)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 10, color: Colors.white60)),
                    ],
                  ),
          ),
        ),
      ));
    }
    if (blocks.isEmpty) {
      blocks.add(Positioned.fill(
        child: InkWell(
          onTap: () => onTapProgram(i),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: const Color(0xFF14142B),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                  color: focused ? kAccent.withOpacity(0.7) : Colors.white10),
            ),
            child: const Text('Sin información de guía',
                style: TextStyle(color: Colors.white38, fontSize: 12)),
          ),
        ),
      ));
    }

    final chn = numOf(c);
    return Container(
      color: focused ? const Color(0x2200E5FF) : Colors.transparent,
      child: Row(
        children: [
          InkWell(
            onTap: () => onTapChannel(i),
            child: Container(
              width: channelW,
              height: rowH,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                      color: focused
                          ? kAccent
                          : (playing ? kViolet : Colors.transparent),
                      width: 3),
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 30,
                    child: Text('$chn',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12)),
                  ),
                  ChannelLogo(c, size: 34),
                  const SizedBox(width: 6),
                  Expanded(
                    child: catOf == null
                        ? Text(c.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: focused
                                    ? FontWeight.bold
                                    : FontWeight.normal))
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: focused
                                          ? FontWeight.bold
                                          : FontWeight.normal)),
                              Text(catOf!(c),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 10, color: kAccent)),
                            ],
                          ),
                  ),
                  if (favs.contains(c.key))
                    const Icon(Icons.star, color: Colors.amber, size: 14),
                ],
              ),
            ),
          ),
          Expanded(
            child: ClipRect(child: Stack(children: blocks)),
          ),
        ],
      ),
    );
  }
}
