import 'package:flutter/material.dart';
import '../epg.dart';
import '../main.dart';
import '../models.dart';
import '../parental.dart';
import '../storage.dart';
import '../util.dart';
import 'live_player.dart';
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
  String _lastName = '';
  late final Map<String, String> _catName = {
    for (final c in widget.lib.categories) c.id: c.name
  };

  bool _locked(Channel c) =>
      Parental.i.isLocked('live', c.category, _catName[c.category] ?? '');

  bool get _hasVod => widget.profile.mode == 'xtream';

  @override
  void initState() {
    super.initState();
    _epg.load(widget.profile, widget.lib);
    _loadLastName();
    _maybeAutoOpen();
  }

  @override
  void dispose() {
    _epg.dispose();
    super.dispose();
  }

  Future<void> _go(Widget w) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
  }

  /// Posicion del ultimo canal visto (por id estable; si no, por URL). -1 si no hay.
  Future<int> _lastIndex() async {
    final last = await Store.lastChannel();
    if (last == null) return -1;
    final i = widget.lib.channels
        .indexWhere((c) => stableId(c) == last || c.key == last);
    // un canal de una categoria bloqueada nunca se reanuda solo
    if (i >= 0 && _locked(widget.lib.channels[i])) return -1;
    return i;
  }

  Future<void> _loadLastName() async {
    final i = await _lastIndex();
    if (!mounted) return;
    setState(() => _lastName = i < 0 ? '' : widget.lib.channels[i].name);
  }

  /// TV en vivo: como en el Roku, abre DIRECTO en pantalla completa con el
  /// ultimo canal visto (o el primero). No hay lista de canales: se cambia de
  /// canal con arriba/abajo y se explora desde la guia completa.
  Future<void> _openLive({bool startGrid = false}) async {
    var idx = await _lastIndex();
    if (idx < 0) idx = widget.lib.channels.indexWhere((c) => !_locked(c));
    if (idx < 0) idx = 0;
    if (!mounted || widget.lib.channels.isEmpty) return;
    await _go(LivePlayerScreen(
      lib: widget.lib,
      profile: widget.profile,
      epg: _epg,
      list: widget.lib.channels,
      index: idx,
      startGrid: startGrid,
    ));
    _loadLastName();
  }

  /// Al abrir la app reanuda el ultimo canal en pantalla completa
  /// (se puede apagar en Configuracion).
  Future<void> _maybeAutoOpen() async {
    final on = await Store.getFlag('auto_resume', false);
    if (!on) return;
    final idx = await _lastIndex();
    if (idx < 0 || !mounted) return;
    await _openLive();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final wide = size.width >= 720;
    final tiles = <_TileData>[
      _TileData(
          Icons.live_tv,
          'TV en vivo',
          _lastName.isEmpty
              ? '${widget.lib.channels.length} canales'
              : 'Último: $_lastName',
          _openLive),
      if (_hasVod)
        _TileData(Icons.movie, 'Películas', 'Catálogo VOD',
            () => _go(MoviesScreen(profile: widget.profile))),
      if (_hasVod)
        _TileData(Icons.video_library, 'Series', 'Temporadas completas',
            () => _go(SeriesListScreen(profile: widget.profile))),
      _TileData(Icons.calendar_month, 'Guía de TV', 'Programación',
          () => _openLive(startGrid: true)),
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
                  child: Center(
                    child: Image.asset('assets/logo.png',
                        width: (size.width * 0.72).clamp(200.0, 320.0),
                        height: (size.width * 0.72).clamp(200.0, 320.0),
                        fit: BoxFit.contain),
                  ),
                ),
              tileRow,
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
