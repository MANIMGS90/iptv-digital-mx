import 'package:flutter/material.dart';
import '../epg.dart';
import '../main.dart';
import '../models.dart';
import '../storage.dart';
import 'live_player.dart';
import 'player.dart';
import 'sections.dart';
import 'settings.dart';

/// Pantalla de inicio (al estilo del Home de la app de Roku): logo grande
/// y mosaicos para entrar a TV en vivo, Peliculas, Series, Guia y Configuracion.
class HomeScreen extends StatefulWidget {
  final Library lib;
  final Profile profile;
  const HomeScreen({super.key, required this.lib, required this.profile});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _TileData {
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  const _TileData(this.icon, this.title, this.sub, this.onTap);
}

class _HomeScreenState extends State<HomeScreen> {
  final EpgController _epg = EpgController();
  List<Map<String, dynamic>> _recent = [];

  bool get _hasVod => widget.profile.mode == 'xtream';

  @override
  void initState() {
    super.initState();
    _epg.load(widget.profile, widget.lib);
    _loadRecent();
  }

  @override
  void dispose() {
    _epg.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final r = await Store.recentProgress();
    if (mounted) setState(() => _recent = r);
  }

  Future<void> _go(Widget w) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    _loadRecent();
  }

  /// Abre la guia completa (con el ultimo canal visto en la mini pantalla).
  Future<void> _openGuide() async {
    final last = await Store.lastChannel();
    var idx = widget.lib.channels.indexWhere((c) => c.key == last);
    if (idx < 0) idx = 0;
    if (!mounted) return;
    await _go(LivePlayerScreen(
      lib: widget.lib,
      profile: widget.profile,
      epg: _epg,
      list: widget.lib.channels,
      index: idx,
      startGrid: true,
    ));
  }

  Future<void> _resume(Map<String, dynamic> r) {
    final ch = Channel(
      name: '${r['name']}',
      logo: '${r['logo']}',
      category: '',
      urls: ['${r['key']}'],
      meta: {
        'kind': '${r['kind']}',
        'showId': '${r['showId']}',
        'show': '${r['show']}',
      },
    );
    return _go(PlayerScreen(
      channels: [ch],
      index: 0,
      vod: true,
      startAt: Duration(milliseconds: (r['pos'] as num).toInt()),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final wide = size.width >= 720;
    final tiles = <_TileData>[
      _TileData(Icons.live_tv, 'TV en vivo',
          '${widget.lib.channels.length} canales',
          () => _go(LiveScreen(lib: widget.lib, profile: widget.profile, epg: _epg))),
      if (_hasVod)
        _TileData(Icons.movie, 'Películas', 'Catálogo VOD',
            () => _go(MoviesScreen(profile: widget.profile))),
      if (_hasVod)
        _TileData(Icons.video_library, 'Series', 'Temporadas completas',
            () => _go(SeriesListScreen(profile: widget.profile))),
      _TileData(Icons.calendar_month, 'Guía de TV', 'Programación',
          _openGuide),
      _TileData(Icons.settings, 'Configuración', 'Listas y guía',
          () => _go(SettingsScreen(profile: widget.profile, lib: widget.lib, epg: _epg))),
    ];

    Widget tileRow;
    if (wide) {
      tileRow = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(
          children: [
            for (var i = 0; i < tiles.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: SizedBox(
                    height: 150,
                    child: _Tile(tiles[i], autofocus: i == 0),
                  ),
                ),
              ),
          ],
        ),
      );
    } else {
      final w = size.width;
      final half = (w - 32 - 12) / 2;
      tileRow = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var i = 0; i < tiles.length; i++)
              SizedBox(
                width: (i == tiles.length - 1 && tiles.length.isOdd)
                    ? w - 32
                    : half,
                height: 116,
                child: _Tile(tiles[i], autofocus: i == 0),
              ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: wide ? kPurpleBg : kBg,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                Image.asset('assets/home_hero.png',
                    height: size.height * 0.5, fit: BoxFit.contain)
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 12, 0, 16),
                  child: Image.asset('assets/logo.png',
                      height: (size.width * 0.72).clamp(200.0, 320.0)),
                ),
              tileRow,
              if (_recent.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 24, 20, 8),
                  child: Text('CONTINUAR VIENDO',
                      style: TextStyle(
                          color: kAccent,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.4,
                          fontSize: 12)),
                ),
                SizedBox(
                  height: 214,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    itemCount: _recent.length,
                    itemBuilder: (_, i) => _ContinueCard(
                        rec: _recent[i], onTap: () => _resume(_recent[i])),
                  ),
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatefulWidget {
  final _TileData data;
  final bool autofocus;
  const _Tile(this.data, {this.autofocus = false});
  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    return InkWell(
      autofocus: widget.autofocus,
      onTap: d.onTap,
      onFocusChange: (v) => setState(() => _focused = v),
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: kViolet,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: _focused ? Colors.white : Colors.transparent, width: 3),
          boxShadow: _focused
              ? const [BoxShadow(color: Colors.white54, blurRadius: 18)]
              : const [],
        ),
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(d.icon, size: 38, color: Colors.white),
            const SizedBox(height: 8),
            Text(d.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text(d.sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFFE6D9FF), fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  final Map<String, dynamic> rec;
  final VoidCallback onTap;
  const _ContinueCard({required this.rec, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pos = (rec['pos'] as num).toDouble();
    final dur = (rec['dur'] as num).toDouble();
    final prog = dur <= 0 ? 0.0 : (pos / dur).clamp(0.0, 1.0).toDouble();
    final logo = '${rec['logo']}';
    const fallback = ColoredBox(
      color: kCard,
      child: Center(child: Icon(Icons.movie, color: Colors.white38)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: InkWell(
        onTap: onTap,
        focusColor: kAccent.withOpacity(0.35),
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 112,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 152,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      logo.isEmpty
                          ? fallback
                          : Image.network(logo,
                              fit: BoxFit.cover,
                              cacheWidth: 300,
                              errorBuilder: (_, __, ___) => fallback),
                      const Center(
                          child: Icon(Icons.play_circle_fill,
                              color: Colors.white70, size: 36)),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: prog,
                          minHeight: 4,
                          color: kAccent,
                          backgroundColor: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text('${rec['name']}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
