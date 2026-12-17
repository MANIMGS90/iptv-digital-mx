import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../models.dart';
import '../iptv_service.dart';
import '../storage.dart';
import 'home.dart';
import 'remote_setup.dart';

class LoginScreen extends StatefulWidget {
  final String? initialError;
  const LoginScreen({super.key, this.initialError});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _m3u = TextEditingController();
  bool _xtream = true;
  bool _hide = true;
  bool _busy = false;
  String? _error;
  List<Profile> _saved = [];

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final l = await Store.profiles();
    if (mounted) setState(() => _saved = l);
  }

  void _fill(Profile p) {
    setState(() {
      _xtream = p.mode == 'xtream';
      _name.text = p.name;
      _server.text = p.server;
      _user.text = p.user;
      _pass.text = p.pass;
      _m3u.text = p.m3u;
      _error = null;
    });
  }

  Future<void> _paste(TextEditingController c) async {
    final d = await Clipboard.getData('text/plain');
    final t = d?.text?.trim();
    if (t != null && t.isNotEmpty) setState(() => c.text = t);
  }

  Future<void> _connect() async {
    FocusScope.of(context).unfocus();
    final p = buildProfile(
      xtream: _xtream,
      name: _name.text,
      server: _server.text,
      user: _user.text,
      pass: _pass.text,
      m3u: _m3u.text,
    );
    await _run(p);
  }

  /// Abre la pantalla que recibe los datos escritos desde el celular.
  Future<void> _openRemote() async {
    final p = await Navigator.of(context).push<Profile>(
        MaterialPageRoute(builder: (_) => const RemoteSetupScreen()));
    if (p == null || !mounted) return;
    _fill(p);
    await _run(p);
  }

  Future<void> _run(Profile p) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final lib = await IptvService.connect(p);
      Store.setActive(p);
      await Store.saveProfile(p);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => HomeScreen(lib: lib, profile: p)));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final logo = (w * 0.7).clamp(220.0, 420.0);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Image.asset('assets/logo.png',
                        width: logo, height: logo),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Xtream Codes')),
                      ButtonSegment(value: false, label: Text('URL M3U')),
                    ],
                    selected: {_xtream},
                    onSelectionChanged: (s) =>
                        setState(() => _xtream = s.first),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _name,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del perfil',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_xtream) ...[
                    TextField(
                      controller: _server,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: 'URL del servidor',
                        hintText: 'http://servidor.com:80',
                        prefixIcon: const Icon(Icons.dns_outlined),
                        suffixIcon: IconButton(
                          tooltip: 'Pegar',
                          icon: const Icon(Icons.content_paste),
                          onPressed: () => _paste(_server),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _user,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Usuario',
                        prefixIcon: Icon(Icons.account_circle_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pass,
                      autocorrect: false,
                      obscureText: _hide,
                      decoration: InputDecoration(
                        labelText: 'Contraseña',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(_hide
                              ? Icons.visibility_off
                              : Icons.visibility),
                          onPressed: () => setState(() => _hide = !_hide),
                        ),
                      ),
                    ),
                  ] else
                    TextField(
                      controller: _m3u,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: 'URL de la lista M3U / M3U8',
                        prefixIcon: const Icon(Icons.link),
                        suffixIcon: IconButton(
                          tooltip: 'Pegar',
                          icon: const Icon(Icons.content_paste),
                          onPressed: () => _paste(_m3u),
                        ),
                      ),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF3A1A22),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF7A2E3C)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline,
                              color: Color(0xFFFF9AA8)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(_error!,
                                style:
                                    const TextStyle(color: Color(0xFFFFB3BE))),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 54,
                    child: FilledButton(
                      onPressed: _busy ? null : _connect,
                      style: FilledButton.styleFrom(
                        backgroundColor: kPrimary,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _busy
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                  strokeWidth: 3, color: Colors.white))
                          : const Text('CONECTAR',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.5)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 54,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _openRemote,
                      icon: const Icon(Icons.smartphone),
                      label: const Text('LLENAR DATOS DESDE MI CELULAR',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kAccent,
                        side: const BorderSide(color: kAccent),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text(
                        'Conectando... puede tardar hasta un minuto con listas grandes.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ),
                  if (_saved.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('PERFILES GUARDADOS',
                        style: TextStyle(
                            color: kAccent,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                            fontSize: 12)),
                    const SizedBox(height: 8),
                    for (final p in _saved)
                      Card(
                        color: kCard,
                        child: ListTile(
                          leading: Icon(p.mode == 'xtream'
                              ? Icons.dns_outlined
                              : Icons.link),
                          title: Text(p.name),
                          subtitle: Text(
                              p.mode == 'xtream' ? p.server : p.m3u,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              await Store.deleteProfile(p);
                              _loadSaved();
                            },
                          ),
                          onTap: () => _fill(p),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
