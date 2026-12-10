import 'package:flutter/material.dart';
import '../iptv_service.dart';
import '../main.dart';
import '../models.dart';
import '../storage.dart';
import '../util.dart';
import 'player.dart';

/// Cuadricula de posters con categorias. Sirve para Peliculas y Series.
/// Carga los datos hasta que se abre la pestaña por primera vez.
class MediaTab extends StatefulWidget {
  final Future<Section> Function() loader;
  final String query;
  final void Function(Item item) onOpen;
  const MediaTab({
    super.key,
    required this.loader,
    required this.query,
    required this.onOpen,
  });
  @override
  State<MediaTab> createState() => _MediaTabState();
}

class _MediaTabState extends State<MediaTab> {
  static const _all = '__all';
  late Future<Section> _f;
  String _cat = _all;

  @override
  void initState() {
    super.initState();
    _f = widget.loader();
  }

  void _retry() => setState(() {
        _f = widget.loader();
      });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Section>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: kAccent),
                SizedBox(height: 12),
                Text('Cargando catálogo... puede tardar un momento.',
                    style: TextStyle(color: Colors.white54)),
              ],
            ),
          );
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(friendlyError(snap.error!),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _retry, child: const Text('Reintentar')),
                ],
              ),
            ),
          );
        }
        final sec = snap.data!;
        Iterable<Item> l = sec.items;
        if (_cat != _all) l = l.where((i) => i.category == _cat);
        final q = widget.query.trim().toLowerCase();
        if (q.isNotEmpty) l = l.where((i) => i.name.toLowerCase().contains(q));
        final shown = l.toList();

        return Column(
          children: [
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('Todas (${sec.items.length})'),
                      selected: _cat == _all,
                      selectedColor: kPrimary,
                      onSelected: (_) => setState(() => _cat = _all),
                    ),
                  ),
                  for (final c in sec.categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c.name),
                        selected: _cat == c.id,
                        selectedColor: kPrimary,
                        onSelected: (_) => setState(() => _cat = c.id),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const Center(
                      child: Text('No hay resultados.',
                          style: TextStyle(color: Colors.white54)))
                  : GridView.builder(
                      padding: const EdgeInsets.all(10),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 130,
                        childAspectRatio: 0.56,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                      ),
                      itemCount: shown.length,
                      itemBuilder: (_, i) {
                        final it = shown[i];
                        const fallback = ColoredBox(
                          color: kCard,
                          child: Center(
                              child: Icon(Icons.movie, color: Colors.white38)),
                        );
                        return InkWell(
                          onTap: () => widget.onOpen(it),
                          focusColor: kAccent.withOpacity(0.35),
                          borderRadius: BorderRadius.circular(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: it.logo.isEmpty
                                      ? fallback
                                      : Image.network(it.logo,
                                          fit: BoxFit.cover,
                                          cacheWidth: 300,
                                          errorBuilder: (_, __, ___) => fallback),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(it.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

Widget _poster(String url, double w, double h) {
  const fallback = ColoredBox(
    color: kCard,
    child: Center(child: Icon(Icons.movie, color: Colors.white38, size: 36)),
  );
  return ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(
      width: w,
      height: h,
      child: url.isEmpty
          ? fallback
          : Image.network(url,
              fit: BoxFit.cover,
              cacheWidth: 400,
              errorBuilder: (_, __, ___) => fallback),
    ),
  );
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow(this.label, this.value);
  @override
  Widget build(BuildContext context) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(color: Colors.white70, fontSize: 14),
          children: [
            TextSpan(
                text: '$label: ',
                style: const TextStyle(
                    color: kAccent, fontWeight: FontWeight.bold)),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }
}

/// Detalle de una pelicula: caratula, sinopsis, Reproducir / Continuar.
class MovieDetailScreen extends StatefulWidget {
  final Profile profile;
  final Item item;
  const MovieDetailScreen({super.key, required this.profile, required this.item});
  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  Map<String, String> _info = {};
  bool _loadingInfo = true;
  Map<String, dynamic>? _prog;

  @override
  void initState() {
    super.initState();
    _loadInfo();
    _loadProg();
  }

  Future<void> _loadInfo() async {
    try {
      final m = await IptvService.loadMovieInfo(widget.profile, widget.item.id);
      if (mounted) setState(() => _info = m);
    } catch (_) {}
    if (mounted) setState(() => _loadingInfo = false);
  }

  Future<void> _loadProg() async {
    final p = await Store.progress(widget.item.url);
    if (mounted) setState(() => _prog = p);
  }

  Future<void> _play({bool fromStart = false}) async {
    Duration? start;
    if (!fromStart && _prog != null) {
      start = Duration(milliseconds: (_prog!['pos'] as num).toInt());
    }
    final ch = Channel(
      name: widget.item.name,
      logo: widget.item.logo,
      category: '',
      urls: [widget.item.url],
      meta: const {'kind': 'movie'},
    );
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            PlayerScreen(channels: [ch], index: 0, vod: true, startAt: start)));
    _loadProg();
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    final img = it.logo.isNotEmpty ? it.logo : (_info['image'] ?? '');
    final rating = (_info['rating'] ?? '').isNotEmpty ? _info['rating']! : it.rating;
    final plot = (_info['plot'] ?? '');
    final resume = _prog != null
        ? Duration(milliseconds: (_prog!['pos'] as num).toInt())
        : null;
    return Scaffold(
      appBar: AppBar(backgroundColor: kBg, title: Text(it.name, maxLines: 1)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _poster(img, 130, 195),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(it.name,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    _InfoRow('Calificación', rating),
                    _InfoRow('Género', _info['genre'] ?? ''),
                    _InfoRow('Duración', _info['duration'] ?? ''),
                    _InfoRow('Estreno', _info['date'] ?? ''),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (resume != null) ...[
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                autofocus: true,
                onPressed: () => _play(),
                icon: const Icon(Icons.play_arrow),
                label: Text('Continuar desde ${fmtDur(resume)}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
                style: FilledButton.styleFrom(backgroundColor: kViolet),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                onPressed: () => _play(fromStart: true),
                icon: const Icon(Icons.replay),
                label: const Text('Ver desde el inicio'),
              ),
            ),
          ] else
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                autofocus: true,
                onPressed: () => _play(),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Reproducir',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                style: FilledButton.styleFrom(backgroundColor: kViolet),
              ),
            ),
          const SizedBox(height: 18),
          const Text('Sinopsis',
              style: TextStyle(
                  color: kAccent, fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 6),
          Text(
            plot.isNotEmpty
                ? plot
                : (_loadingInfo
                    ? 'Cargando información...'
                    : 'Sin sinopsis disponible.'),
            style: const TextStyle(color: Colors.white70, height: 1.35),
          ),
          const SizedBox(height: 14),
          _InfoRow('Director', _info['director'] ?? ''),
          _InfoRow('Reparto', _info['cast'] ?? ''),
        ],
      ),
    );
  }
}

/// Detalle de una serie: caratula, sinopsis, temporadas y episodios.
class SeriesScreen extends StatefulWidget {
  final Profile profile;
  final Item show;
  const SeriesScreen({super.key, required this.profile, required this.show});
  @override
  State<SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<SeriesScreen> {
  late Future<List<Episode>> _f;
  int? _season;
  Map<String, dynamic>? _last;

  @override
  void initState() {
    super.initState();
    _load();
    _loadLast();
  }

  void _load() {
    _f = IptvService.loadEpisodes(widget.profile, widget.show.id);
  }

  Future<void> _loadLast() async {
    final r = await Store.lastForShow(widget.show.id);
    if (mounted) setState(() => _last = r);
  }

  Future<void> _play(List<Episode> all, Episode e, {Duration? startAt}) async {
    final playlist = [
      for (final x in all)
        Channel(
          name: 'T${x.season} E${x.number} · ${x.title}',
          logo: widget.show.logo,
          category: '',
          urls: [x.url],
          meta: {
            'kind': 'episode',
            'showId': widget.show.id,
            'show': widget.show.name,
          },
        ),
    ];
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PlayerScreen(
            channels: playlist,
            index: all.indexOf(e),
            vod: true,
            startAt: startAt)));
    _loadLast();
  }

  @override
  Widget build(BuildContext context) {
    final show = widget.show;
    return Scaffold(
      appBar: AppBar(backgroundColor: kBg, title: Text(show.name, maxLines: 1)),
      body: FutureBuilder<List<Episode>>(
        future: _f,
        builder: (context, snap) {
          final header = Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _poster(show.logo, 110, 165),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(show.name,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      _InfoRow('Calificación', show.rating),
                      Text(
                        show.plot.isEmpty ? 'Sin sinopsis disponible.' : show.plot,
                        maxLines: 7,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white70, height: 1.3, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
          if (snap.connectionState != ConnectionState.done) {
            return Column(children: [
              header,
              const Expanded(
                  child: Center(child: CircularProgressIndicator(color: kAccent))),
            ]);
          }
          if (snap.hasError) {
            return Column(children: [
              header,
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(friendlyError(snap.error!),
                          style: const TextStyle(color: Colors.white70)),
                      const SizedBox(height: 12),
                      FilledButton(
                          onPressed: () => setState(_load),
                          child: const Text('Reintentar')),
                    ],
                  ),
                ),
              ),
            ]);
          }
          final eps = snap.data!;
          if (eps.isEmpty) {
            return Column(children: [
              header,
              const Expanded(
                child: Center(
                    child: Text('Esta serie no tiene episodios disponibles.',
                        style: TextStyle(color: Colors.white54))),
              ),
            ]);
          }
          final seasons = eps.map((e) => e.season).toSet().toList()..sort();
          final cur = _season ?? seasons.first;
          final list = eps.where((e) => e.season == cur).toList();

          // ultimo episodio visto de esta serie
          Episode? resumeEp;
          Duration? resumeAt;
          if (_last != null) {
            for (final e in eps) {
              if (e.url == '${_last!['key']}') {
                resumeEp = e;
                resumeAt = Duration(milliseconds: (_last!['pos'] as num).toInt());
              }
            }
          }
          return Column(
            children: [
              header,
              if (resumeEp != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      autofocus: true,
                      onPressed: () =>
                          _play(eps, resumeEp!, startAt: resumeAt),
                      icon: const Icon(Icons.play_arrow),
                      label: Text(
                          'Continuar T${resumeEp.season} E${resumeEp.number} · ${fmtDur(resumeAt!)}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      style: FilledButton.styleFrom(backgroundColor: kViolet),
                    ),
                  ),
                ),
              SizedBox(
                height: 56,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(8),
                  children: [
                    for (final s in seasons)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text('Temporada $s'),
                          selected: cur == s,
                          selectedColor: kPrimary,
                          onSelected: (_) => setState(() => _season = s),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final e = list[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: kPrimary,
                        child: Text('${e.number}'),
                      ),
                      title: Text(e.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: e.plot.isEmpty
                          ? null
                          : Text(e.plot,
                              maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.play_arrow),
                      onTap: () => _play(eps, e),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
