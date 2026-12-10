import 'package:flutter/material.dart';
import '../epg.dart';
import '../iptv_service.dart';
import '../main.dart';
import '../models.dart';
import 'live_tab.dart';
import 'vod.dart';

/// Pantalla con buscador arriba y un contenido que depende del texto.
class SearchScaffold extends StatefulWidget {
  final String hint;
  final Widget Function(BuildContext context, String query) body;
  const SearchScaffold({super.key, required this.hint, required this.body});
  @override
  State<SearchScaffold> createState() => _SearchScaffoldState();
}

class _SearchScaffoldState extends State<SearchScaffold> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: kBg,
        toolbarHeight: 64,
        title: TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: const Icon(Icons.search),
            isDense: true,
          ),
        ),
      ),
      body: widget.body(context, _q),
    );
  }
}

class LiveScreen extends StatelessWidget {
  final Library lib;
  final Profile profile;
  final EpgController epg;
  const LiveScreen(
      {super.key, required this.lib, required this.profile, required this.epg});
  @override
  Widget build(BuildContext context) => SearchScaffold(
        hint: 'Buscar canal...',
        body: (ctx, q) =>
            LiveTab(lib: lib, query: q, epg: epg, profile: profile),
      );
}

class MoviesScreen extends StatelessWidget {
  final Profile profile;
  const MoviesScreen({super.key, required this.profile});
  @override
  Widget build(BuildContext context) => SearchScaffold(
        hint: 'Buscar película...',
        body: (ctx, q) => MediaTab(
          loader: () => IptvService.loadMovies(profile),
          query: q,
          onOpen: (it) => Navigator.of(ctx).push(MaterialPageRoute(
              builder: (_) => MovieDetailScreen(profile: profile, item: it))),
        ),
      );
}

class SeriesListScreen extends StatelessWidget {
  final Profile profile;
  const SeriesListScreen({super.key, required this.profile});
  @override
  Widget build(BuildContext context) => SearchScaffold(
        hint: 'Buscar serie...',
        body: (ctx, q) => MediaTab(
          loader: () => IptvService.loadSeries(profile),
          query: q,
          onOpen: (it) => Navigator.of(ctx).push(MaterialPageRoute(
              builder: (_) => SeriesScreen(profile: profile, show: it))),
        ),
      );
}
