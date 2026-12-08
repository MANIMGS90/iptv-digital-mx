import 'package:flutter/material.dart';
import '../iptv_service.dart';
import '../main.dart';
import '../models.dart';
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

/// Detalle de una serie: temporadas y episodios.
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _f = IptvService.loadEpisodes(widget.profile, widget.show.id);
  }

  void _play(List<Episode> all, Episode e) {
    final playlist = [
      for (final x in all)
        Channel(
          name: 'T${x.season} E${x.number} · ${x.title}',
          logo: '',
          category: '',
          urls: [x.url],
        ),
    ];
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PlayerScreen(
            channels: playlist, index: all.indexOf(e), vod: true)));
  }

  @override
  Widget build(BuildContext context) {
    final show = widget.show;
    return Scaffold(
      appBar: AppBar(backgroundColor: kBg, title: Text(show.name)),
      body: FutureBuilder<List<Episode>>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: kAccent));
          }
          if (snap.hasError) {
            return Center(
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
            );
          }
          final eps = snap.data!;
          if (eps.isEmpty) {
            return const Center(
                child: Text('Esta serie no tiene episodios disponibles.',
                    style: TextStyle(color: Colors.white54)));
          }
          final seasons = eps.map((e) => e.season).toSet().toList()..sort();
          final cur = _season ?? seasons.first;
          final list = eps.where((e) => e.season == cur).toList();
          return Column(
            children: [
              if (show.plot.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(show.plot,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70)),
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
                      title: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis),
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
