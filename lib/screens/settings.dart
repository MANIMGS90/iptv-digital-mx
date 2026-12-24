import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../epg.dart';
import '../main.dart';
import '../models.dart';
import '../util.dart';
import '../storage.dart';
import '../parental.dart';
import 'login.dart';
import 'parental_screen.dart';
import 'pin_pad.dart';

class SettingsScreen extends StatefulWidget {
  final Profile profile;
  final Library lib;
  final EpgController epg;
  const SettingsScreen(
      {super.key, required this.profile, required this.lib, required this.epg});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _prov = true;
  List<String> _urls = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await Store.getFlag('epg_provider', true);
    final u = await Store.epgUrls();
    if (mounted) {
      setState(() {
        _prov = p;
        _urls = List<String>.from(u);
      });
    }
  }

  void _reload() => widget.epg.load(widget.profile, widget.lib);

  Future<void> _addUrl() async {
    final c = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Agregar URL de guía'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            hintText: 'https://sitio.com/guia.xml',
            suffixIcon: IconButton(
              icon: const Icon(Icons.content_paste),
              tooltip: 'Pegar',
              onPressed: () async {
                final d = await Clipboard.getData('text/plain');
                if (d?.text != null) c.text = d!.text!.trim();
              },
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('Guardar')),
        ],
      ),
    );
    if (url == null || url.isEmpty || !mounted) return;
    if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(url)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('La URL debe empezar con http:// o https://')));
      return;
    }
    if (_urls.contains(url) || url == kFixedEpgUrl) return;
    setState(() => _urls.add(url));
    await Store.saveEpgUrls(_urls);
    _reload();
  }

  Future<void> _removeUrl(String u) async {
    setState(() => _urls.remove(u));
    await Store.saveEpgUrls(_urls);
    _reload();
  }

  Future<void> _openParental() async {
    if (Parental.i.hasPin) {
      final pin = await pinPad(context, 'Escribe tu PIN',
          validator: Parental.i.verify);
      if (pin == null || !mounted) return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ParentalScreen(profile: widget.profile, lib: widget.lib)));
    if (mounted) setState(() {});
  }

  /// Vigencia y estado de la cuenta activa (la informa el servidor).
  List<Widget> _accountTiles() {
    final a = widget.lib.account;
    if (a == null) {
      return const [
        ListTile(
          leading: Icon(Icons.event_busy),
          title: Text('Vencimiento'),
          subtitle: Text('Esta lista no informa su vencimiento'),
        ),
      ];
    }
    String venc;
    var color = Colors.white70;
    if (a.expires == null) {
      venc = 'Sin vencimiento';
    } else {
      final left = a.expires!.difference(DateTime.now());
      final when = fmtDate(a.expires!);
      if (left.isNegative) {
        venc = '$when · VENCIDA';
        color = Colors.redAccent;
      } else if (left.inDays >= 1) {
        venc = '$when · faltan ${left.inDays} días';
        if (left.inDays <= 7) color = Colors.orangeAccent;
      } else {
        venc = '$when · faltan ${left.inHours} horas';
        color = Colors.orangeAccent;
      }
    }
    final estado = a.expired
        ? 'Vencida'
        : (a.status.isEmpty || a.status == 'active')
            ? 'Activa'
            : a.status;
    return [
      ListTile(
        leading: Icon(Icons.event_available, color: color),
        title: const Text('Vencimiento'),
        subtitle: Text(venc, style: TextStyle(color: color)),
      ),
      ListTile(
        leading: const Icon(Icons.verified_user_outlined),
        title: const Text('Estado de la cuenta'),
        subtitle: Text(a.trial ? '$estado · cuenta de prueba' : estado),
      ),
      if (a.maxConn.isNotEmpty)
        ListTile(
          leading: const Icon(Icons.devices),
          title: const Text('Conexiones'),
          subtitle: Text(a.activeConn.isEmpty
              ? 'Máximo ${a.maxConn} a la vez'
              : '${a.activeConn} en uso de ${a.maxConn}'),
        ),
    ];
  }

  Future<void> _logout() async {
    await Store.clearLast();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()), (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: kBg, title: const Text('Configuración')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text('Lista activa'),
            subtitle: Text(widget.profile.name),
          ),
          ..._accountTiles(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Cambiar de lista / cerrar sesión'),
            onTap: _logout,
          ),
          ListTile(
            leading: const Icon(Icons.shield_outlined),
            title: const Text('Control parental'),
            subtitle: Text(Parental.i.hasPin
                ? 'PIN activo: categorías y adultos protegidos'
                : 'PIN para bloquear categorías y adultos'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openParental,
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text('GUÍA DE PROGRAMACIÓN',
                style: TextStyle(
                    color: kAccent,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                    fontSize: 12)),
          ),
          SwitchListTile(
            title: const Text('Usar la guía del servidor'),
            subtitle: const Text('La que trae tu proveedor o tu lista M3U'),
            value: _prov,
            onChanged: (v) async {
              setState(() => _prov = v);
              await Store.setFlag('epg_provider', v);
              _reload();
            },
          ),
          const ListTile(
            leading: Icon(Icons.lock, color: kAccent),
            title: Text('Guía integrada IPTV DIGITAL MX'),
            subtitle: Text(
                'Fija: siempre activa. Llena los canales que el servidor no trae.'),
          ),
          for (final u in _urls)
            ListTile(
              leading: const Icon(Icons.link),
              title: Text(u, maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Quitar',
                onPressed: () => _removeUrl(u),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Agregar URL de guía externa'),
            onTap: _addUrl,
          ),
          ListTile(
            leading: const Icon(Icons.refresh),
            title: const Text('Actualizar guía ahora'),
            onTap: _reload,
          ),
          ListenableBuilder(
            listenable: widget.epg,
            builder: (context, _) => Column(
              children: [
                for (final s in widget.epg.sources.where((x) => !x.temp))
                  ListTile(
                    dense: true,
                    leading: Icon(
                      s.ok
                          ? Icons.check_circle
                          : (s.status.startsWith('error')
                              ? Icons.error_outline
                              : Icons.hourglass_top),
                      color: s.ok
                          ? Colors.greenAccent
                          : (s.status.startsWith('error')
                              ? Colors.orangeAccent
                              : Colors.white54),
                    ),
                    title: Text(s.label),
                    subtitle: Text(
                        s.ok
                            ? 'Lista · ${s.progs.length} canales con programación'
                            : s.status,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
