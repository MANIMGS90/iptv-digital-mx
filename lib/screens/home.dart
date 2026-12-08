import 'package:flutter/material.dart';
import '../iptv_service.dart';
import '../main.dart';
import '../models.dart';
import '../storage.dart';
import 'live_tab.dart';
import 'login.dart';
import 'player.dart';
import 'vod.dart';

class HomeScreen extends StatefulWidget {
  final Library lib;
  final Profile profile;
  const HomeScreen({super.key, required this.lib, required this.profile});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  final Set<int> _visited = {0};
  final _search = TextEditingController();
  String _q = '';

  // Peliculas y series solo existen en cuentas Xtream.
  bool get _hasVod => widget.profile.mode == 'xtream';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _go(int i) {
    setState(() {
      _tab = i;
      _visited.add(i);
      _search.clear();
      _q = '';
    });
  }

  Future<void> _logout() async {
    await Store.clearLast();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  void _openMovie(Item m) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PlayerScreen(
              channels: [
                Channel(name: m.name, logo: '', category: '', urls: [m.url])
              ],
              index: 0,
              vod: true,
            )));
  }

  void _openSeries(Item s) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => SeriesScreen(profile: widget.profile, show: s)));
  }

  @override
  Widget build(BuildContext context) {
    const hints = ['Buscar canal...', 'Buscar película...', 'Buscar serie...'];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: kBg,
        toolbarHeight: 64,
        title: Row(
          children: [
            Image.asset('assets/logo.png', height: 52, width: 52),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _search,
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  hintText: hints[_tab],
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Cambiar de lista',
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          LiveTab(lib: widget.lib, query: _q),
          _visited.contains(1)
              ? MediaTab(
                  key: const ValueKey('movies'),
                  loader: () => IptvService.loadMovies(widget.profile),
                  query: _q,
                  onOpen: _openMovie,
                )
              : const SizedBox.shrink(),
          _visited.contains(2)
              ? MediaTab(
                  key: const ValueKey('series'),
                  loader: () => IptvService.loadSeries(widget.profile),
                  query: _q,
                  onOpen: _openSeries,
                )
              : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: _hasVod
          ? NavigationBar(
              backgroundColor: kCard,
              indicatorColor: kPrimary,
              selectedIndex: _tab,
              onDestinationSelected: _go,
              destinations: const [
                NavigationDestination(icon: Icon(Icons.live_tv), label: 'En vivo'),
                NavigationDestination(icon: Icon(Icons.movie), label: 'Películas'),
                NavigationDestination(icon: Icon(Icons.video_library), label: 'Series'),
              ],
            )
          : null,
    );
  }
}
