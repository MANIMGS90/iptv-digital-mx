import 'package:flutter/material.dart';
import '../iptv_service.dart';
import '../main.dart';
import '../models.dart';
import '../parental.dart';
import 'pin_pad.dart';

/// Control parental: PIN de 4 numeros, categorias bloqueadas y adultos.
class ParentalScreen extends StatefulWidget {
  final Profile profile;
  final Library lib;
  const ParentalScreen({super.key, required this.profile, required this.lib});
  @override
  State<ParentalScreen> createState() => _ParentalScreenState();
}

class _ParentalScreenState extends State<ParentalScreen> {
  Future<void> _createPin() async {
    final a = await pinPad(context, 'Crea tu PIN', subtitle: '4 números');
    if (a == null || !mounted) return;
    final b = await pinPad(context, 'Confirma tu PIN',
        subtitle: 'Escríbelo otra vez', validator: (p) => p == a);
    if (b == null) return;
    await Parental.i.setPin(a);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('PIN guardado')));
    }
  }

  Future<void> _changePin() async {
    final cur = await pinPad(context, 'PIN actual',
        validator: Parental.i.verify);
    if (cur == null || !mounted) return;
    await _createPin();
  }

  Future<void> _removePin() async {
    final cur = await pinPad(context, 'Escribe tu PIN para quitarlo',
        validator: Parental.i.verify);
    if (cur == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitar PIN'),
        content: const Text(
            'Se borrarán el PIN y todos los bloqueos (categorías y adultos). La app quedará como al inicio.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Quitar todo')),
        ],
      ),
    );
    if (ok != true) return;
    await Parental.i.clearAll();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Control parental desactivado: todo desbloqueado')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: kBg, title: const Text('Control parental')),
      body: ListenableBuilder(
        listenable: Parental.i,
        builder: (context, _) {
          final par = Parental.i;
          if (!par.hasPin) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline, size: 54, color: kAccent),
                    const SizedBox(height: 12),
                    const Text(
                        'Crea un PIN de 4 números para bloquear categorías y las categorías para adultos.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70)),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      autofocus: true,
                      style: FilledButton.styleFrom(backgroundColor: kViolet),
                      onPressed: _createPin,
                      icon: const Icon(Icons.pin),
                      label: const Text('Crear PIN'),
                    ),
                  ],
                ),
              ),
            );
          }
          final n = par.blocked.length;
          return ListView(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.no_adult_content),
                title: const Text('Bloquear categorías para adultos'),
                subtitle: const Text(
                    'Detecta nombres como ADULTOS, XXX, +18, 18+ en canales, películas y series'),
                value: par.autoAdult,
                onChanged: (v) => par.setAutoAdult(v),
              ),
              ListTile(
                leading: const Icon(Icons.lock),
                title: const Text('Elegir categorías a bloquear'),
                subtitle: Text(n == 0 ? 'Ninguna elegida' : '$n bloqueadas'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => _BlockedPicker(
                        profile: widget.profile, lib: widget.lib))),
              ),
              ListTile(
                leading: const Icon(Icons.lock_reset),
                title: const Text('Volver a bloquear ahora'),
                subtitle: const Text(
                    'Las categorías que abriste con el PIN se cierran de nuevo'),
                onTap: () {
                  par.relockAll();
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Categorías bloqueadas de nuevo')));
                },
              ),
              ListTile(
                leading: const Icon(Icons.password),
                title: const Text('Cambiar PIN'),
                onTap: _changePin,
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.delete_forever, color: Colors.redAccent),
                title: const Text('Quitar PIN y desbloquear todo',
                    style: TextStyle(color: Colors.redAccent)),
                subtitle: const Text('Pide el PIN y deja todo como al inicio'),
                onTap: _removePin,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Row {
  final String? header;
  final String kind;
  final Cat? cat;
  const _Row.header(this.header)
      : kind = '',
        cat = null;
  const _Row.cat(this.kind, this.cat) : header = null;
}

class _BlockedPicker extends StatefulWidget {
  final Profile profile;
  final Library lib;
  const _BlockedPicker({required this.profile, required this.lib});
  @override
  State<_BlockedPicker> createState() => _BlockedPickerState();
}

class _BlockedPickerState extends State<_BlockedPicker> {
  late Future<List<List<Cat>>> _f;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _f = _load();
  }

  Future<List<List<Cat>>> _load() async {
    if (widget.profile.mode != 'xtream') {
      return [widget.lib.categories, <Cat>[], <Cat>[]];
    }
    Future<List<Cat>> safe(Future<List<Cat>> f) async {
      try {
        return await f;
      } catch (_) {
        return <Cat>[];
      }
    }

    final r = await Future.wait([
      safe(IptvService.loadVodCategories(widget.profile)),
      safe(IptvService.loadSeriesCategories(widget.profile)),
    ]);
    return [widget.lib.categories, r[0], r[1]];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: kBg,
        title: TextField(
          onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          decoration: const InputDecoration(
              hintText: 'Buscar categoría...',
              prefixIcon: Icon(Icons.search),
              isDense: true),
        ),
      ),
      body: FutureBuilder<List<List<Cat>>>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: kAccent));
          }
          final d = snap.data!;
          final rows = <_Row>[];
          void add(String title, String kind, List<Cat> l) {
            final f = l
                .where((c) => _q.isEmpty || c.name.toLowerCase().contains(_q))
                .toList();
            if (f.isEmpty) return;
            rows.add(_Row.header(title));
            for (final c in f) {
              rows.add(_Row.cat(kind, c));
            }
          }

          add('CANALES EN VIVO', 'live', d[0]);
          add('PELÍCULAS', 'vod', d[1]);
          add('SERIES', 'series', d[2]);
          return ListenableBuilder(
            listenable: Parental.i,
            builder: (context, _) => ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final r = rows[i];
                if (r.header != null) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: Text(r.header!,
                        style: const TextStyle(
                            color: kAccent,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                            fontSize: 12)),
                  );
                }
                final c = r.cat!;
                final key = '${r.kind}:${c.id}';
                final auto = Parental.i.autoAdult && isAdultName(c.name);
                return CheckboxListTile(
                  dense: true,
                  title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: auto
                      ? const Text('Adultos (bloqueada automáticamente)',
                          style: TextStyle(color: Colors.orangeAccent, fontSize: 12))
                      : null,
                  value: auto || Parental.i.blocked.contains(key),
                  onChanged:
                      auto ? null : (v) => Parental.i.setBlocked(key, v ?? false),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
