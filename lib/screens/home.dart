import 'package:flutter/material.dart';
import '../main.dart';
import '../models.dart';
import '../storage.dart';
import 'login.dart';
import 'player.dart';

class HomeScreen extends StatefulWidget {
  final Library lib;
  final Profile profile;
  const HomeScreen({super.key, required this.lib, required this.profile});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _all = '__all';
  static const _fav = '__fav';
  String _cat = _all;
  String _q = '';
  Set<String> _favs = {};

  @override
  void initState() {
    super.initState();
    Store.favorites().then((f) {
      if (mounted) setState(() => _favs = f);
    });
  }

  List<Channel> get _list {
    Iterable<Channel> l = widget.lib.channels;
    if (_cat == _fav) {
      l = l.where((c) => _favs.contains(c.key));
    } else if (_cat != _all) {
      l = l.where((c) => c.category == _cat);
    }
    if (_q.trim().isNotEmpty) {
      final q = _q.trim().toLowerCase();
      l = l.where((c) => c.name.toLowerCase().contains(q));
    }
    return l.toList();
  }

  Future<void> _toggleFav(Channel c) async {
    setState(() {
      if (!_favs.add(c.key)) _favs.remove(c.key);
    });
    await Store.saveFavorites(_favs);
  }

  void _play(List<Channel> list, int i) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PlayerScreen(channels: list, index: i)));
  }

  Future<void> _logout() async {
    await Store.clearLast();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  List<(String, String)> get _cats => [
        (_all, 'Todos (${widget.lib.channels.length})'),
        (_fav, '★ Favoritos'),
        for (final c in widget.lib.categories) (c.id, c.name),
      ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 720;
    final list = _list;

    final channels = list.isEmpty
        ? const Center(
            child: Text('No hay canales aquí.',
                style: TextStyle(color: Colors.white54)))
        : ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) {
              final c = list[i];
              final fav = _favs.contains(c.key);
              return ListTile(
                leading: SizedBox(
                  width: 52,
                  height: 52,
                  child: c.logo.isEmpty
                      ? const Icon(Icons.tv, color: Colors.white38)
                      : Image.network(c.logo,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.tv, color: Colors.white38)),
                ),
                title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  icon: Icon(fav ? Icons.star : Icons.star_border,
                      color: fav ? Colors.amber : Colors.white38),
                  onPressed: () => _toggleFav(c),
                ),
                onTap: () => _play(list, i),
              );
            },
          );

    final cats = _cats;
    final catsWidget = wide
        ? Container(
            width: 260,
            color: kCard,
            child: ListView(
              children: [
                for (final c in cats)
                  ListTile(
                    dense: true,
                    selected: _cat == c.$1,
                    selectedColor: kAccent,
                    selectedTileColor: kPrimary.withOpacity(0.18),
                    title: Text(c.$2, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => setState(() => _cat = c.$1),
                  ),
              ],
            ),
          )
        : SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              children: [
                for (final c in cats)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c.$2),
                      selected: _cat == c.$1,
                      selectedColor: kPrimary,
                      onSelected: (_) => setState(() => _cat = c.$1),
                    ),
                  ),
              ],
            ),
          );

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
                onChanged: (v) => setState(() => _q = v),
                decoration: const InputDecoration(
                  hintText: 'Buscar canal...',
                  prefixIcon: Icon(Icons.search),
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
      body: wide
          ? Row(children: [catsWidget, Expanded(child: channels)])
          : Column(children: [catsWidget, Expanded(child: channels)]),
    );
  }
}
