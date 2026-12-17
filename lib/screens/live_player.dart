import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../epg.dart';
import '../epg_names.dart';
import '../iptv_service.dart';
import '../main.dart';
import '../models.dart';
import '../parental.dart';
import '../storage.dart';
import '../util.dart';
import 'epg_grid.dart';
import 'pin_pad.dart';

final _digitKeys = <LogicalKeyboardKey, int>{
  LogicalKeyboardKey.digit0: 0,
  LogicalKeyboardKey.digit1: 1,
  LogicalKeyboardKey.digit2: 2,
  LogicalKeyboardKey.digit3: 3,
  LogicalKeyboardKey.digit4: 4,
  LogicalKeyboardKey.digit5: 5,
  LogicalKeyboardKey.digit6: 6,
  LogicalKeyboardKey.digit7: 7,
  LogicalKeyboardKey.digit8: 8,
  LogicalKeyboardKey.digit9: 9,
  LogicalKeyboardKey.numpad0: 0,
  LogicalKeyboardKey.numpad1: 1,
  LogicalKeyboardKey.numpad2: 2,
  LogicalKeyboardKey.numpad3: 3,
  LogicalKeyboardKey.numpad4: 4,
  LogicalKeyboardKey.numpad5: 5,
  LogicalKeyboardKey.numpad6: 6,
  LogicalKeyboardKey.numpad7: 7,
  LogicalKeyboardKey.numpad8: 8,
  LogicalKeyboardKey.numpad9: 9,
};

/// TV en vivo a pantalla completa, con el mismo manejo que la app de Roku:
///  - Arriba / Abajo: canal anterior / siguiente (y sale la mini guia)
///  - OK: muestra u oculta la mini guia (se cierra sola a los 5 s)
///  - Derecha: mini guia.   Izquierda o Info: guia completa (TiviMate)
///  - Atras: cierra la mini guia; otra vez, sale.
/// Extras estilo TiviMate: numeros para ir a un canal, 0 = canal anterior,
/// CH+/CH-, y en el celular gestos (tocar = mini guia, deslizar arriba/abajo
/// = cambiar de canal, deslizar a la derecha = guia, a la izquierda = mini guia).
class LivePlayerScreen extends StatefulWidget {
  final Library lib;
  final Profile profile;
  final EpgController epg;
  final List<Channel> list;
  final int index;
  final bool startGrid;
  const LivePlayerScreen({
    super.key,
    required this.lib,
    required this.profile,
    required this.epg,
    required this.list,
    required this.index,
    this.startGrid = false,
  });
  @override
  State<LivePlayerScreen> createState() => _LivePlayerScreenState();
}

class _LivePlayerScreenState extends State<LivePlayerScreen> {
  // reproduccion
  late List<Channel> _list;
  late int _i;
  VideoPlayerController? _c;
  int _token = 0;
  bool _loading = true;
  String? _err;
  bool _fill = false;
  String? _lastKey;

  // mini guia
  bool _mini = false;
  Timer? _miniTimer;
  String _digits = '';
  String? _digitOrigin;
  Timer? _digitTimer;

  // guia completa
  bool _grid = false;
  bool _enteredFull = false;
  bool _menu = false;
  int _mi = 0;
  bool _info = false;
  int _gi = 0;
  late DateTime _anchor;
  late DateTime _t0;
  String _cat = '__all';
  bool _favOnly = false;
  String _query = '';
  bool _onlyData = true;
  List<Channel> _gridList = [];
  final ScrollController _scroll = ScrollController();
  final ScrollController _menuScroll = ScrollController();
  double _rowH = 52;

  // datos
  Set<String> _favs = {};
  Map<String, String> _catName = {};
  final Map<String, List<Programme>> _short = {};
  final Set<String> _shortTried = {};
  Timer? _shortTimer;
  Timer? _clock;
  Timer? _watchdog;
  Timer? _gridIdle;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _catName = {for (final c in widget.lib.categories) c.id: c.name};
    final initial = widget.list[widget.index.clamp(0, widget.list.length - 1)];
    _list = widget.list.where((c) => !_locked(c)).toList();
    if (_list.isEmpty) _list = List.of(widget.list);
    final at0 = _list.indexWhere((c) => c.key == initial.key);
    _i = at0 < 0 ? 0 : at0;
    _grid = widget.startGrid;
    _anchor = floor30(DateTime.now().toUtc());
    _t0 = _anchor;
    SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    widget.epg.addListener(_onEpg);
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {}); // reloj siempre visible
    });
    _watchdog = Timer.periodic(const Duration(seconds: 5), (_) => _onWatchdog());
    Store.favorites().then((f) {
      if (!mounted) return;
      setState(() => _favs = f);
      if (_grid) _applyFilter();
    });
    _loadGuidePrefs();
    if (_grid) _applyFilter();
    _resetGridIdle();
    _open();
    if (!_grid) _showMini();
  }

  @override
  void dispose() {
    _token++;
    widget.epg.removeListener(_onEpg);
    _miniTimer?.cancel();
    _digitTimer?.cancel();
    _shortTimer?.cancel();
    _clock?.cancel();
    _watchdog?.cancel();
    _gridIdle?.cancel();
    _scroll.dispose();
    _menuScroll.dispose();
    _c?.dispose();
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    WakelockPlus.disable();
    super.dispose();
  }

  /// La guia recuerda la categoria, favoritos y "solo con guia" (como Roku).
  Future<void> _loadGuidePrefs() async {
    final cat = await Store.getStr(Store.pk('guide_cat'));
    final fav = await Store.getFlag(Store.pk('guide_fav'), false);
    final only = await Store.getFlag(Store.pk('guide_only'), true);
    if (!mounted) return;
    setState(() {
      _cat = (cat != null && !Parental.i.isLocked('live', cat, _catName[cat] ?? ''))
          ? cat
          : '__all';
      _favOnly = fav;
      _onlyData = only;
    });
    if (_grid) {
      _syncGroupToPlaying();
      _applyFilter(focusKey: _list[_i].key);
    }
  }

  void _saveGuidePrefs() {
    Store.setStr(Store.pk('guide_cat'), _cat);
    Store.setFlag(Store.pk('guide_fav'), _favOnly);
    Store.setFlag(Store.pk('guide_only'), _onlyData);
  }

  void _onEpg() {
    if (!mounted) return;
    if (_grid) _applyFilter();
    setState(() {});
  }

  // ---------------- vigilante: reconecta solo si el canal se congela ----------------
  // Igual que el Roku (onLiveWatchdog), en 3 capas:
  //  1) imagen congelada: la posicion no avanza ~20 s seguidos (y no esta cargando)
  //  2) ~90 s sin lograr reproducir ni mostrar error
  //  3) reconexion de seguridad cada ~30 min, aunque todo parezca normal
  Duration? _lastPos;
  int _stuckTicks = 0;
  int _safetyTicks = 0;
  int _hardTicks = 0;
  int _errTicks = 0;

  void _resetWatchdog() {
    _lastPos = null;
    _stuckTicks = 0;
    _safetyTicks = 0;
    _hardTicks = 0;
    _errTicks = 0;
  }

  void _onWatchdog() {
    if (!mounted || _list.isEmpty) return;
    final c = _c;
    // error visible: reintenta solo a los ~30 s
    if (_err != null) {
      if (++_errTicks >= 6) {
        _errTicks = 0;
        _open();
      }
      return;
    }
    _errTicks = 0;
    if (c == null || !c.value.isInitialized) {
      // cargando demasiado tiempo (capa 2)
      if (++_safetyTicks >= 18) {
        _safetyTicks = 0;
        _open();
      }
      return;
    }
    _safetyTicks = 0;
    final v = c.value;
    final pos = v.position;
    if (v.isPlaying && !v.isBuffering && _lastPos != null && pos == _lastPos) {
      if (++_stuckTicks >= 4) {
        _stuckTicks = 0;
        _open(); // capa 1: reconectar
        return;
      }
    } else {
      _stuckTicks = 0;
    }
    _lastPos = pos;
    if (++_hardTicks >= 360) {
      _hardTicks = 0;
      _open(); // capa 3: ~30 min
    }
  }

  // ---------------- reproduccion ----------------
  Future<void> _open() async {
    final token = ++_token;
    final old = _c;
    setState(() {
      _c = null;
      _loading = true;
      _err = null;
    });
    await WidgetsBinding.instance.endOfFrame;
    await old?.dispose();
    final ch = _list[_i];
    Store.setLastChannel(stableId(ch));
    _resetWatchdog();
    _ensureShort(ch);
    for (final url in ch.urls) {
      final c = VideoPlayerController.networkUrl(Uri.parse(url),
          httpHeaders: kHeaders);
      try {
        await c.initialize().timeout(const Duration(seconds: 30));
        if (!mounted || token != _token) {
          await c.dispose();
          return;
        }
        c.addListener(() {
          if (mounted && token == _token && c.value.hasError && _err == null) {
            setState(() => _err = 'Se cortó la señal de este canal.');
          }
        });
        await c.play();
        setState(() {
          _c = c;
          _loading = false;
        });
        return;
      } catch (_) {
        await c.dispose();
        if (!mounted || token != _token) return;
      }
    }
    if (mounted && token == _token) {
      setState(() {
        _loading = false;
        _err = 'No se pudo reproducir este canal.';
      });
    }
  }

  void _step(int d) {
    final n = _list.length;
    if (n < 2) return;
    _lastKey = _list[_i].key;
    _i = (_i + d + n) % n;
    _open();
    _showMini();
  }

  void _recall() {
    final k = _lastKey;
    if (k == null) return;
    final idx = _list.indexWhere((c) => c.key == k);
    if (idx < 0 || idx == _i) return;
    _lastKey = _list[_i].key;
    _i = idx;
    _open();
    _showMini();
  }

  // ---------------- control parental ----------------
  bool _locked(Channel c) =>
      Parental.i.isLocked('live', c.category, _catName[c.category] ?? '');

  Iterable<Channel> _visible() => widget.lib.channels.where((c) => !_locked(c));

  /// Pide el PIN (la guia no se cierra sola mientras esta abierto).
  Future<bool> _askPin(String title) async {
    _dialogOpen = true;
    final r = await pinPad(context, title, validator: Parental.i.verify);
    _dialogOpen = false;
    _resetGridIdle();
    return r != null;
  }

  // ---------------- guia corta del servidor ----------------
  List<Programme> _progs(Channel c) {
    final l = widget.epg.forChannel(c);
    if (l.isNotEmpty) return l;
    return _short[c.sid] ?? const [];
  }

  Programme? _nowIn(List<Programme> l) {
    final now = DateTime.now().toUtc();
    for (final p in l) {
      if (!p.start.isAfter(now) && p.stop.isAfter(now)) return p;
    }
    return null;
  }

  void _ensureShort(Channel c) {
    if (widget.profile.mode != 'xtream' || c.sid.isEmpty) return;
    if (widget.epg.forChannel(c).isNotEmpty) return;
    if (!_shortTried.add(c.sid)) return;
    IptvService.shortEpg(widget.profile, c.sid).then((l) {
      if (!mounted || l.isEmpty) return;
      setState(() => _short[c.sid] = l);
    }).catchError((_) {});
  }

  void _scheduleShort(Channel c) {
    _shortTimer?.cancel();
    _shortTimer = Timer(const Duration(milliseconds: 450), () => _ensureShort(c));
  }

  // ---------------- mini guia ----------------
  void _showMini() {
    if (!mounted) return;
    setState(() => _mini = true);
    _miniTimer?.cancel();
    _miniTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _mini = false);
    });
  }

  void _toggleMini() {
    if (_mini) {
      _miniTimer?.cancel();
      setState(() => _mini = false);
    } else {
      _showMini();
    }
  }

  Future<void> _toggleFav(Channel c) async {
    setState(() {
      if (!_favs.add(c.key)) _favs.remove(c.key);
    });
    await Store.saveFavorites(_favs);
  }

  // Numero de canal: el del proveedor o, si no trae, su posicion en la lista completa.
  Map<String, int>? _gIdx;
  int _numOf(Channel c) {
    if (c.chNum > 0) return c.chNum;
    _gIdx ??= {
      for (var i = 0; i < widget.lib.channels.length; i++)
        widget.lib.channels[i].key: i + 1
    };
    return _gIdx![c.key] ?? 0;
  }

  List<String>? _numStrs;
  bool _canExtend(String digits) {
    _numStrs ??= [for (final c in widget.lib.channels) '${_numOf(c)}'];
    for (final t in _numStrs!) {
      if (t.length > digits.length && t.startsWith(digits)) return true;
    }
    return false;
  }

  /// Digitos libres (1, 2, 3, 4 o mas). Cambia directo cuando ningun otro
  /// canal puede continuar ese numero; si no, espera 1.2 s o se confirma con OK.
  void _onDigit(int d) {
    if (_digits.isEmpty && d == 0) {
      _recall();
      return;
    }
    if (_digits.isEmpty) _digitOrigin = _list[_i].key;
    setState(() => _digits += '$d');
    _digitTimer?.cancel();
    if (_digits.length >= 6 || !_canExtend(_digits)) {
      _commitNow();
      return;
    }
    _digitTimer = Timer(const Duration(milliseconds: 1200), _commitNow);
  }

  void _commitNow() {
    _digitTimer?.cancel();
    final n = int.tryParse(_digits);
    setState(() => _digits = '');
    if (n == null || n <= 0) return;
    _tuneNumber(n);
  }

  Future<void> _tuneNumber(int n) async {
    final origin = _digitOrigin ?? _list[_i].key;
    var idx = _list.indexWhere((c) => _numOf(c) == n);
    if (idx < 0) {
      final g = widget.lib.channels.indexWhere((c) => _numOf(c) == n);
      if (g >= 0) {
        final target = widget.lib.channels[g];
        if (_locked(target)) {
          final ok = await _askPin('Canal bloqueado');
          if (!ok || !mounted) return;
          Parental.i.unlockSession('live:${target.category}');
        }
        _list = _visible().toList();
        idx = _list.indexWhere((c) => c.key == target.key);
      }
    }
    if (idx < 0 || idx == _i) return;
    _lastKey = origin;
    _i = idx;
    _open();
    _showMini();
  }

  // ---------------- guia completa ----------------
  final Map<String, String> _normCache = {};
  final Map<String, String> _looseCache = {};
  String _nameNorm(Channel c) =>
      _normCache.putIfAbsent(c.key, () => searchNorm(c.name));
  String _nameLoose(Channel c) =>
      _looseCache.putIfAbsent(c.key, () => epgLooseKey(c.name));

  void _applyFilter({String? focusKey}) {
    final prev = _gi;
    final cur = focusKey ??
        ((_gridList.isNotEmpty && _gi < _gridList.length)
            ? _gridList[_gi].key
            : _list[_i].key);
    // BUSQUEDA GLOBAL (como filtro): con texto escrito se recorren TODOS los
    // canales, sin importar la categoria ni "solo con guia". No distingue
    // mayusculas, acentos ni signos, y si no hay resultados tolera letras mal
    // escritas.
    final qRaw = _query.trim();
    if (qRaw.isNotEmpty) {
      final qs = ChannelSearch(qRaw);
      final vis = _visible().toList();
      var found =
          vis.where((c) => qs.matches(_nameNorm(c), _nameLoose(c))).toList();
      if (found.isEmpty) {
        found = vis.where((c) => qs.fuzzy(_nameNorm(c))).toList();
      }
      final ranked = [
        for (var i = 0; i < found.length; i++)
          (qs.rank(_nameNorm(found[i])), i, found[i])
      ];
      ranked.sort((a, b) {
        final c = a.$1.compareTo(b.$1);
        return c != 0 ? c : a.$2.compareTo(b.$2);
      });
      _gridList = [for (final r in ranked) r.$3];
      var at = focusKey == null
          ? 0
          : _gridList.indexWhere((c) => c.key == focusKey);
      if (at < 0) at = 0;
      _gi = at;
      _scrollToFocus();
      return;
    }
    Iterable<Channel> base = _visible();
    if (_favOnly) {
      base = base.where((c) => _favs.contains(c.key));
    } else if (_cat != '__all') {
      base = base.where((c) => c.category == _cat);
    }
    final all = base.toList();
    var out = all;
    if (_onlyData) {
      final withData =
          all.where((c) => c.key == cur || _progs(c).isNotEmpty).toList();
      if (withData.isNotEmpty) out = withData;
    }
    var idx = out.indexWhere((c) => c.key == cur);
    if (idx < 0) idx = out.isEmpty ? 0 : prev.clamp(0, out.length - 1).toInt();
    _gridList = out;
    _gi = idx;
    _scrollToFocus();
  }

  /// Cierre automatico por inactividad, igual que el Roku: a los 8 s sin tocar
  /// nada la guia se cierra y el video vuelve a pantalla completa (sin cambiar
  /// de canal). Cada tecla o toque reinicia la cuenta.
  void _resetGridIdle() {
    _gridIdle?.cancel();
    if (!_grid || _dialogOpen) return;
    _gridIdle = Timer(Duration(seconds: _info ? 25 : 8), () {
      if (!mounted || !_grid || _dialogOpen) return;
      _fullscreenFromGrid();
    });
  }

  void _openGrid() {
    _miniTimer?.cancel();
    _syncGroupToPlaying();
    setState(() {
      _mini = false;
      _grid = true;
      _menu = false;
      _info = false;
      _anchor = floor30(DateTime.now().toUtc());
      _t0 = _anchor;
    });
    _applyFilter(focusKey: _list[_i].key);
    _resetGridIdle();
  }

  void _closeGrid() {
    _gridIdle?.cancel();
    setState(() {
      _grid = false;
      _menu = false;
      _info = false;
    });
    _showMini();
  }

  void _scrollToFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final vp = _scroll.position.viewportDimension;
      final target = (_gi * _rowH - (vp - _rowH) / 2)
          .clamp(0.0, _scroll.position.maxScrollExtent)
          .toDouble();
      _scroll.animateTo(target,
          duration: const Duration(milliseconds: 110), curve: Curves.easeOut);
    });
  }

  void _moveRow(int d) {
    if (_gridList.isEmpty) return;
    final n = _gridList.length;
    setState(() => _gi = (_gi + d + n) % n); // rueda infinita
    _scrollToFocus();
    _scheduleShort(_gridList[_gi]);
  }

  double _overDrag = 0;

  void _dragShift(double minutes) {
    if (minutes < 0 && !_t0.isAfter(_anchor)) {
      _overDrag += -minutes;
      if (_overDrag > 18 && !_menu) {
        _overDrag = 0;
        _openMenu();
      }
      return;
    }
    _shiftTime(minutes);
  }

  void _shiftTime(double minutes) {
    var t = _t0.add(Duration(seconds: (minutes * 60).round()));
    if (t.isBefore(_anchor)) t = _anchor;
    final max = _anchor.add(const Duration(hours: 12));
    if (t.isAfter(max)) t = max;
    if (t != _t0) setState(() => _t0 = t);
  }

  /// OK en la guia: sintoniza el canal con foco, sin importar la hora vista.
  /// Elegir un canal en la guia. Si venia de una BUSQUEDA, se sintoniza toda
  /// la categoria de ese canal (lista de zapping y guia quedan en esa categoria,
  /// con ese canal enfocado). Sin busqueda, se conserva el grupo activo
  /// (Todos, Favoritos o la categoria) completo, con todos sus canales.
  void _tuneFromGrid([int? index]) {
    if (_gridList.isEmpty) return;
    _gridIdle?.cancel();
    final idx = (index ?? _gi).clamp(0, _gridList.length - 1).toInt();
    final ch = _gridList[idx];
    final prevKey = _list[_i].key;

    if (_query.trim().isNotEmpty) {
      _query = '';
      _favOnly = false;
      _cat = ch.category;
      _saveGuidePrefs();
    }
    Iterable<Channel> base = _visible();
    if (_favOnly) {
      base = base.where((c) => _favs.contains(c.key));
    } else if (_cat != '__all') {
      base = base.where((c) => c.category == _cat);
    }
    final full = base.toList();
    var at = full.indexWhere((c) => c.key == ch.key);
    if (at < 0) {
      full.insert(0, ch);
      at = 0;
    }
    _lastKey = prevKey;
    _list = full;
    _i = at;
    _enteredFull = true;
    setState(() {
      _grid = false;
      _menu = false;
      _info = false;
    });
    _applyFilter(focusKey: ch.key); // la guia queda lista en esa categoria y canal
    if (ch.key != prevKey) _open();
    _showMini();
  }

  /// Al abrir la guia, categoria/favoritos/busqueda deben cuadrar con el canal
  /// que se esta viendo; si no, pasa a la categoria de ese canal.
  void _syncGroupToPlaying() {
    final ch = _list[_i];
    _query = '';
    if (_cat != '__all' &&
        Parental.i.isLocked('live', _cat, _catName[_cat] ?? '')) {
      _cat = '__all';
    }
    final inGroup = _favOnly
        ? _favs.contains(ch.key)
        : (_cat == '__all' || ch.category == _cat);
    if (!inGroup) {
      _favOnly = false;
      _cat = ch.category;
      _saveGuidePrefs();
    }
  }

  int _activeMenuIndex() {
    if (_favOnly) return 2;
    if (_cat == '__all') return 3;
    final i = widget.lib.categories.indexWhere((c) => c.id == _cat);
    return i < 0 ? 3 : 4 + i;
  }

  void _openMenu() {
    setState(() {
      _menu = true;
      _mi = _activeMenuIndex();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_menuScroll.hasClients) return;
      final vp = _menuScroll.position.viewportDimension;
      final t = (_mi * 46.0 - (vp - 46) / 2)
          .clamp(0.0, _menuScroll.position.maxScrollExtent)
          .toDouble();
      _menuScroll.jumpTo(t);
    });
  }

  /// Buscar un canal por nombre dentro de la guia (como el buscador del Roku).
  Future<void> _askSearch() async {
    final c = TextEditingController(text: _query);
    _dialogOpen = true;
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buscar canal'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Nombre del canal'),
          onChanged: (v) {
            setState(() => _query = v);
            _applyFilter();
          },
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: const Text('Borrar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('Buscar')),
        ],
      ),
    );
    _dialogOpen = false;
    _resetGridIdle();
    if (r == null || !mounted) return;
    setState(() {
      _query = r;
      _menu = false;
    });
    _applyFilter();
  }

  List<(String, VoidCallback)> _menuItems() => [
        (
          'Solo con guía: ${_onlyData ? "sí" : "no"}',
          () {
            setState(() => _onlyData = !_onlyData);
            _saveGuidePrefs();
            _applyFilter();
          }
        ),
        (
          _query.isEmpty ? 'Buscar canal...' : 'Buscar: $_query',
          _askSearch
        ),
        (
          '${_favOnly ? "✓ " : ""}★ Favoritos',
          () {
            setState(() {
              _favOnly = true;
              _cat = '__all';
              _menu = false;
            });
            _saveGuidePrefs();
            _applyFilter();
          }
        ),
        (
          '${(!_favOnly && _cat == "__all") ? "✓ " : ""}Todos los canales',
          () {
            setState(() {
              _favOnly = false;
              _cat = '__all';
              _menu = false;
            });
            _saveGuidePrefs();
            _applyFilter();
          }
        ),
        for (final c in widget.lib.categories)
          (
            '${Parental.i.isLocked("live", c.id, c.name) ? "🔒 " : ""}${(!_favOnly && _cat == c.id) ? "✓ " : ""}${c.name}',
            () async {
              if (Parental.i.isLocked('live', c.id, c.name)) {
                final ok = await _askPin('Categoría bloqueada');
                if (!ok || !mounted) return;
                Parental.i.unlockSession('live:${c.id}');
              }
              setState(() {
                _favOnly = false;
                _cat = c.id;
                _menu = false;
              });
              _saveGuidePrefs();
              _applyFilter();
            }
          ),
      ];

  void _moveMenu(int d) {
    final n = _menuItems().length;
    setState(() => _mi = (_mi + d + n) % n);
    if (_menuScroll.hasClients) {
      final vp = _menuScroll.position.viewportDimension;
      final target = (_mi * 46.0 - (vp - 46) / 2)
          .clamp(0.0, _menuScroll.position.maxScrollExtent)
          .toDouble();
      _menuScroll.animateTo(target,
          duration: const Duration(milliseconds: 100), curve: Curves.easeOut);
    }
  }

  // ---------------- teclas ----------------
  void _onBack() {
    if (_grid) {
      if (_menu) {
        setState(() => _menu = false);
      } else if (_info) {
        setState(() => _info = false);
      } else if (widget.startGrid && !_enteredFull) {
        Navigator.of(context).pop();
      } else {
        _closeGrid();
      }
      return;
    }
    if (_mini) {
      _miniTimer?.cancel();
      setState(() => _mini = false);
      return;
    }
    Navigator.of(context).pop();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final down = e is KeyDownEvent;
    if (_grid) return _gridKey(k, down);
    return _playKey(k, down);
  }

  KeyEventResult _playKey(LogicalKeyboardKey k, bool down) {
    final digit = _digitKeys[k];
    if (digit != null) {
      if (down) _onDigit(digit);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      _step(-1); // como Roku: arriba = canal anterior
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown) {
      _step(1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.channelUp ||
        k == LogicalKeyboardKey.pageUp ||
        k == LogicalKeyboardKey.mediaTrackNext) {
      _step(1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.channelDown ||
        k == LogicalKeyboardKey.pageDown ||
        k == LogicalKeyboardKey.mediaTrackPrevious) {
      _step(-1);
      return KeyEventResult.handled;
    }
    if (!down) return KeyEventResult.handled;
    if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter) {
      if (_digits.isNotEmpty) {
        _commitNow();
        return KeyEventResult.handled;
      }
      _toggleMini();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      _showMini();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.info) {
      _openGrid();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaPlayPause) {
      final c = _c;
      if (c != null) c.value.isPlaying ? c.pause() : c.play();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _gridKey(LogicalKeyboardKey k, bool down) {
    _resetGridIdle();
    if (_menu) {
      if (k == LogicalKeyboardKey.arrowUp) {
        _moveMenu(-1);
      } else if (k == LogicalKeyboardKey.arrowDown) {
        _moveMenu(1);
      } else if (down && k == LogicalKeyboardKey.arrowRight) {
        setState(() => _menu = false);
      } else if (down &&
          (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter)) {
        _menuItems()[_mi].$2();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      _moveRow(-1);
    } else if (k == LogicalKeyboardKey.arrowDown) {
      _moveRow(1);
    } else if (k == LogicalKeyboardKey.channelUp ||
        k == LogicalKeyboardKey.pageUp) {
      _moveRow(-5);
    } else if (k == LogicalKeyboardKey.channelDown ||
        k == LogicalKeyboardKey.pageDown) {
      _moveRow(5);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      // atrasa la hora; en "ahora", una izquierda mas abre el menu
      if (_t0.isAfter(_anchor)) {
        _shiftTime(-30);
      } else if (down) {
        _openMenu();
      }
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _shiftTime(30);
    } else if (down &&
        (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter)) {
      _tuneFromGrid();
    } else if (down && k == LogicalKeyboardKey.info) {
      setState(() => _info = !_info);
      _resetGridIdle();
    }
    return KeyEventResult.handled;
  }

  // ---------------- pantalla ----------------
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final tv = size.height >= 500;
    _rowH = tv ? 60 : 50;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          autofocus: true,
          onKeyEvent: _onKey,
          child: _grid
              ? Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (_) => _resetGridIdle(),
                  onPointerMove: (_) => _resetGridIdle(),
                  child: _gridLayout(size, tv),
                )
              : _playerLayout(),
        ),
      ),
    );
  }

  Widget _video({required bool contain}) {
    final c = _c;
    if (c == null || !c.value.isInitialized) return const SizedBox.shrink();
    final v = c.value;
    final w = v.size.width == 0 ? 16.0 : v.size.width;
    final h = v.size.height == 0 ? 9.0 : v.size.height;
    return SizedBox.expand(
      child: FittedBox(
        fit: (contain && !_fill) ? BoxFit.contain : BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(width: w, height: h, child: VideoPlayer(c)),
      ),
    );
  }

  Widget _playerLayout() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleMini,
      onVerticalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -250) _step(1); // deslizar arriba = siguiente
        if (v > 250) _step(-1); // deslizar abajo = anterior
      },
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v > 250) _openGrid(); // derecha = guia completa (la mini guia sale al tocar)
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          _video(contain: true),
          Positioned(
            top: 10,
            right: 16,
            child: Text(fmtClock(DateTime.now().toUtc()),
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                    shadows: [Shadow(blurRadius: 6, color: Colors.black)])),
          ),
          if (_loading)
            const Center(child: CircularProgressIndicator(color: kAccent)),
          if (_err != null)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_err!,
                      style: const TextStyle(color: Colors.white, fontSize: 18)),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _open, child: const Text('Reintentar')),
                ],
              ),
            ),
          if (_digits.isNotEmpty)
            Positioned(
              top: 44,
              right: 36,
              child: Text(_digits,
                  style: const TextStyle(
                      fontSize: 56,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      shadows: [Shadow(blurRadius: 8, color: Colors.black)])),
            ),
          if (_mini) _miniGuide(),
        ],
      ),
    );
  }

  Widget _logo(String url, double s) {
    return SizedBox(
      width: s,
      height: s,
      child: url.isEmpty
          ? const Icon(Icons.tv, color: Colors.white38)
          : Image.network(url,
              fit: BoxFit.contain,
              cacheWidth: 160,
              errorBuilder: (_, __, ___) =>
                  const Icon(Icons.tv, color: Colors.white38)),
    );
  }

  Widget _miniGuide() {
    final ch = _list[_i];
    final progs = _progs(ch);
    final now = _nowIn(progs);
    final nowT = DateTime.now().toUtc();
    final upcoming = progs.where((p) => p.start.isAfter(nowT)).take(2).toList();
    double pct = 0;
    if (now != null) {
      final total = now.stop.difference(now.start).inSeconds;
      if (total > 0) {
        pct = (nowT.difference(now.start).inSeconds / total)
            .clamp(0.0, 1.0)
            .toDouble();
      }
    }
    final n = _numOf(ch);
    final fav = _favs.contains(ch.key);
    return Positioned(
      left: 12,
      right: 12,
      bottom: 10,
      child: GestureDetector(
        onTap: () {},
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xEA0E0A26),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kViolet.withOpacity(0.8)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _logo(ch.logo, 58),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('CH $n / ${widget.lib.channels.length}  ·  ${_catName[ch.category] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: kAccent, fontSize: 12)),
                    Text(ch.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    if (now == null)
                      const Text('Sin información de guía para este canal',
                          style: TextStyle(color: Colors.white54, fontSize: 13))
                    else ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(now.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w600)),
                          ),
                          Text(
                              '  ${fmtClock(now.start)} - ${fmtClock(now.stop)}',
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(children: [
                        Expanded(
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 4,
                            color: kAccent,
                            backgroundColor: Colors.white12,
                          ),
                        ),
                        Text('  ${(pct * 100).round()}%',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 11)),
                      ]),
                      if (now.desc.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(now.desc,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white60, fontSize: 12)),
                        ),
                    ],
                    for (var j = 0; j < upcoming.length; j++)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                            '${j == 0 ? "Sigue" : "Después"} ${fmtClock(upcoming[j].start)} · ${upcoming[j].title}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 12)),
                      ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Guía completa',
                    icon: const Icon(Icons.calendar_view_week),
                    onPressed: _openGrid,
                  ),
                  IconButton(
                    tooltip: 'Favorito',
                    icon: Icon(fav ? Icons.star : Icons.star_border,
                        color: fav ? Colors.amber : null),
                    onPressed: () => _toggleFav(ch),
                  ),
                  IconButton(
                    tooltip: 'Ajustar pantalla',
                    icon: Icon(_fill ? Icons.fit_screen : Icons.aspect_ratio),
                    onPressed: () {
                      setState(() => _fill = !_fill);
                      _showMini();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- guia completa: mini video + info + grid ----------
  Widget _gridLayout(Size size, bool tv) {
    final baseTop = (size.height * 0.40).clamp(120.0, 260.0).toDouble();
    final compact = baseTop < 170;
    final topH = (compact && _info)
        ? (size.height * 0.55).clamp(baseTop, 280.0).toDouble()
        : baseTop;
    final channelW = tv ? 250.0 : 150.0;
    final span = tv ? 180.0 : 120.0;
    return Column(
      children: [
        SizedBox(
          height: topH,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: _fullscreenFromGrid,
                child: Container(
                  width: baseTop * 16 / 9,
                  height: baseTop,
                  color: Colors.black,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _video(contain: true),
                      if (_loading)
                        const Center(
                            child: CircularProgressIndicator(color: kAccent)),
                      if (_err != null)
                        Center(
                            child: Text(_err!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 12))),
                      Positioned(
                        left: 6,
                        bottom: 4,
                        right: 6,
                        child: Text(_list[_i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white,
                                shadows: [
                                  Shadow(blurRadius: 4, color: Colors.black)
                                ])),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SizedBox(height: topH, child: _infoPanel(compact)),
              ),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              _gridList.isEmpty
                  ? Center(
                      child: Text(
                          _query.trim().isEmpty
                              ? 'No hay canales en esta vista.'
                              : 'Sin resultados para "${_query.trim()}"',
                          style: const TextStyle(color: Colors.white54)))
                  : EpgGridPanel(
                      channels: _gridList,
                      progsOf: _progs,
                      focusIndex: _gi,
                      t0: _t0,
                      scroll: _scroll,
                      rowH: _rowH,
                      channelW: channelW,
                      spanMin: span,
                      favs: _favs,
                      playingKey: _list[_i].key,
                      onTapChannel: (i) => _tuneFromGrid(i),
                      onTapProgram: (i) {
                        setState(() {
                          _gi = i;
                          _info = true;
                        });
                        _resetGridIdle();
                        _scheduleShort(_gridList[i]);
                      },
                      onShift: _dragShift,
                      onDragEnd: () => _overDrag = 0,
                      numOf: _numOf,
                      catOf: _query.trim().isEmpty
                          ? null
                          : (c) => _catName[c.category] ?? '',
                    ),
              if (_menu)
                Positioned(
                  left: 240,
                  top: 0,
                  right: 0,
                  bottom: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _menu = false),
                  ),
                ),
              if (_menu)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 240,
                  child: _menuPanel(),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _infoPanel(bool compact) {
    if (_gridList.isEmpty) return const SizedBox.shrink();
    final ch = _gridList[_gi.clamp(0, _gridList.length - 1)];
    final progs = _progs(ch);
    final now = _nowIn(progs);
    final nowT = DateTime.now().toUtc();
    final next = progs.where((p) => p.start.isAfter(nowT)).take(1).toList();
    double pct = 0;
    if (now != null) {
      final total = now.stop.difference(now.start).inSeconds;
      if (total > 0) {
        pct = (nowT.difference(now.start).inSeconds / total)
            .clamp(0.0, 1.0)
            .toDouble();
      }
    }
    final n = _numOf(ch);
    final catText = _catName[ch.category] ?? '';
    return Container(
      color: kPurpleBg,
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
          : const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CH $n  ·  ${ch.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          if (now == null)
            Text(
                catText.isEmpty
                    ? 'Sin información de guía'
                    : 'Sin información de guía  ·  $catText',
                style: const TextStyle(color: Colors.white54))
          else ...[
            Text(now.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: kAccent, fontSize: 15)),
            Text(
                '${fmtClock(now.start)} - ${fmtClock(now.stop)}${catText.isEmpty ? "" : "  ·  $catText"}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(height: 4),
            LinearProgressIndicator(
                value: pct,
                minHeight: 4,
                color: kAccent,
                backgroundColor: Colors.white12),
            const SizedBox(height: 4),
            Expanded(
              child: SingleChildScrollView(
                child: Text(
                  now.desc.isEmpty ? 'Sin descripción.' : now.desc,
                  maxLines: _info ? 14 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ),
          ],
          if (now == null) const Spacer(),
          if (next.isNotEmpty && !compact)
            Text('Sigue ${fmtClock(next.first.start)} · ${next.first.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
          Row(
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: kViolet,
                    visualDensity: VisualDensity.compact),
                onPressed: _tuneFromGrid,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: const Text('Ver canal'),
              ),
              const SizedBox(width: 8),
              TextButton(
                style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8)),
                onPressed: () =>
                    _menu ? setState(() => _menu = false) : _openMenu(),
                child: const Text('Menú'),
              ),
              TextButton(
                style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8)),
                onPressed: () => _widgetClose(),
                child: const Text('Cerrar'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Cierra la guia y deja el canal que ya se esta viendo en pantalla completa.
  void _fullscreenFromGrid() {
    _gridIdle?.cancel();
    _enteredFull = true;
    setState(() {
      _grid = false;
      _menu = false;
      _info = false;
    });
    _showMini();
  }

  void _widgetClose() {
    if (widget.startGrid && !_enteredFull) {
      Navigator.of(context).pop();
    } else {
      _closeGrid();
    }
  }

  Widget _menuPanel() {
    final items = _menuItems();
    return Container(
      color: const Color(0xF20E0A26),
      child: ListView.builder(
        controller: _menuScroll,
        itemExtent: 46,
        itemCount: items.length,
        itemBuilder: (_, i) {
          final sel = i == _mi;
          return InkWell(
            onTap: () {
              setState(() => _mi = i);
              items[i].$2();
            },
            child: Container(
              color: sel ? kViolet : Colors.transparent,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(items[i].$1,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontWeight: sel ? FontWeight.bold : FontWeight.normal)),
            ),
          );
        },
      ),
    );
  }
}
