import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../iptv_service.dart';
import '../main.dart';
import '../models.dart';

/// Pantalla pensada para la TV: levanta un mini servidor web en la red
/// local. El usuario abre la dirección (o escanea el QR) con su celular,
/// escribe los datos con el teclado del celular y se envían a la TV.
/// Devuelve el [Profile] recibido (o null si se cancela).
class RemoteSetupScreen extends StatefulWidget {
  const RemoteSetupScreen({super.key});
  @override
  State<RemoteSetupScreen> createState() => _RemoteSetupScreenState();
}

class _RemoteSetupScreenState extends State<RemoteSetupScreen> {
  HttpServer? _server;
  int _port = 0;
  List<String> _ips = [];
  String? _error;
  late final String _pin;
  int _tries = 0;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _pin = (1000 + Random.secure().nextInt(9000)).toString();
    _start();
  }

  @override
  void dispose() {
    _server?.close(force: true);
    super.dispose();
  }

  Future<void> _start() async {
    for (var port = 8080; port < 8090; port++) {
      try {
        _server = await HttpServer.bind(InternetAddress.anyIPv4, port);
        _port = port;
        break;
      } catch (_) {}
    }
    if (_server == null) {
      if (mounted) {
        setState(() => _error = 'No se pudo abrir el servidor local.');
      }
      return;
    }
    _ips = await _localIps();
    if (mounted) setState(() {});
    _server!.listen(_handle);
  }

  int _rank(String ip) => ip.startsWith('192.168.')
      ? 0
      : ip.startsWith('10.')
          ? 1
          : ip.startsWith('172.')
              ? 2
              : 3;

  Future<List<String>> _localIps() async {
    final out = <String>[];
    try {
      final list = await NetworkInterface.list(type: InternetAddressType.IPv4);
      for (final i in list) {
        for (final a in i.addresses) {
          if (!a.isLoopback) out.add(a.address);
        }
      }
    } catch (_) {}
    out.sort((a, b) => _rank(a).compareTo(_rank(b)));
    return out;
  }

  Future<void> _reply(HttpRequest req, bool ok, String msg) async {
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode({'ok': ok, 'msg': msg}));
    await req.response.close();
  }

  Future<void> _handle(HttpRequest req) async {
    try {
      if (req.method == 'GET' && req.uri.path == '/') {
        req.response.headers.contentType = ContentType.html;
        req.response.write(_page);
        await req.response.close();
        return;
      }
      if (req.method == 'POST' && req.uri.path == '/save') {
        final body = await utf8.decoder.bind(req).join();
        final j = jsonDecode(body);
        if (j is! Map) throw const FormatException();
        if (_done) {
          await _reply(req, false, 'Ya se recibieron los datos.');
          return;
        }
        if (_tries >= 5) {
          await _reply(req, false,
              'Demasiados intentos. Cierra y vuelve a abrir esta pantalla en la TV.');
          return;
        }
        if ('${j['pin']}'.trim() != _pin) {
          _tries++;
          await _reply(req, false,
              'El código no coincide. Míralo en la pantalla de la TV.');
          return;
        }
        final p = buildProfile(
          xtream: j['xtream'] == true,
          name: '${j['name'] ?? ''}',
          server: '${j['server'] ?? ''}',
          user: '${j['user'] ?? ''}',
          pass: '${j['pass'] ?? ''}',
          m3u: '${j['m3u'] ?? ''}',
        );
        final valid = p.mode == 'xtream'
            ? (p.server.isNotEmpty && p.user.isNotEmpty && p.pass.isNotEmpty)
            : p.m3u.isNotEmpty;
        if (!valid) {
          await _reply(req, false, 'Faltan datos. Revisa los campos.');
          return;
        }
        _done = true;
        await _reply(req, true, '¡Listo! Mira la pantalla de la TV.');
        if (mounted) Navigator.of(context).pop(p);
        return;
      }
      req.response.statusCode = 404;
      await req.response.close();
    } catch (_) {
      try {
        req.response.statusCode = 400;
        await req.response.close();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = _ips.isEmpty ? null : 'http://${_ips.first}:$_port';
    return Scaffold(
      appBar: AppBar(
        backgroundColor: kBg,
        title: const Text('Llenar datos desde el celular'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: _error != null
                ? Text(_error!, style: const TextStyle(color: Colors.redAccent))
                : url == null
                    ? const Text(
                        'Buscando la red WiFi... Si tarda, revisa que la TV esté conectada al WiFi.',
                        textAlign: TextAlign.center,
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            spacing: 32,
                            runSpacing: 24,
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                color: Colors.white,
                                padding: const EdgeInsets.all(12),
                                child: QrImageView(data: url, size: 220),
                              ),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 440),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                        '1. Conecta tu celular al mismo WiFi que esta TV.',
                                        style: TextStyle(fontSize: 17)),
                                    const SizedBox(height: 10),
                                    const Text(
                                        '2. Escanea el QR, o abre esta dirección en el navegador del celular:',
                                        style: TextStyle(fontSize: 17)),
                                    const SizedBox(height: 6),
                                    SelectableText(url,
                                        style: const TextStyle(
                                            fontSize: 24,
                                            fontWeight: FontWeight.bold,
                                            color: kAccent)),
                                    const SizedBox(height: 10),
                                    const Text('3. Escribe este código:',
                                        style: TextStyle(fontSize: 17)),
                                    Text(_pin,
                                        style: const TextStyle(
                                            fontSize: 44,
                                            fontWeight: FontWeight.bold,
                                            letterSpacing: 8)),
                                    const SizedBox(height: 6),
                                    const Text(
                                        '4. Llena tus datos y toca ENVIAR A LA TV.',
                                        style: TextStyle(fontSize: 17)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (_ips.length > 1) ...[
                            const SizedBox(height: 16),
                            Text(
                              'Si no abre, prueba con: ${_ips.skip(1).map((e) => 'http://$e:$_port').join('  ·  ')}',
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
          ),
        ),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          heightFactor: 1,
          child: OutlinedButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text('CANCELAR'),
            ),
          ),
        ),
      ),
    );
  }
}

const String _page = r'''<!doctype html><html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>IPTV DIGITAL MX</title>
<style>
body{margin:0 auto;background:#05050f;color:#fff;font-family:system-ui,sans-serif;padding:20px;max-width:480px}
h1{font-size:22px;color:#00e5ff;margin:8px 0}
p{color:#bbb}
label{display:block;margin:14px 0 6px;font-size:14px;color:#aaa}
input{width:100%;box-sizing:border-box;padding:14px;border-radius:12px;border:1px solid #2a2a55;background:#12122a;color:#fff;font-size:16px}
.tabs{display:flex;gap:8px;margin:16px 0 4px}
.tabs button{flex:1;padding:12px;border-radius:12px;border:1px solid #2a2a55;background:#12122a;color:#fff;font-size:15px}
.tabs button.on{background:#00e5ff;color:#000;font-weight:bold}
.go{width:100%;margin-top:22px;padding:16px;border:0;border-radius:12px;background:#7b61ff;color:#fff;font-size:17px;font-weight:bold}
#msg{margin-top:16px;padding:12px;border-radius:12px;display:none}
</style></head><body>
<h1>IPTV DIGITAL MX</h1>
<p>Escribe aquí tus datos y se envían a la TV.</p>
<label>Código que se ve en la TV</label>
<input id="pin" inputmode="numeric" maxlength="4" autocomplete="off">
<div class="tabs"><button id="t1" class="on" onclick="mode(1)">Xtream Codes</button><button id="t2" onclick="mode(2)">URL M3U</button></div>
<label>Nombre del perfil</label><input id="name" autocomplete="off">
<div id="x">
<label>URL del servidor</label><input id="server" placeholder="http://servidor.com:80" autocapitalize="off" autocorrect="off" autocomplete="off">
<label>Usuario</label><input id="user" autocapitalize="off" autocorrect="off" autocomplete="off">
<label>Contraseña</label><input id="pass" autocapitalize="off" autocorrect="off" autocomplete="off">
</div>
<div id="m" style="display:none">
<label>URL de la lista M3U / M3U8</label><input id="m3u" autocapitalize="off" autocorrect="off" autocomplete="off">
</div>
<button class="go" onclick="send()">ENVIAR A LA TV</button>
<div id="msg"></div>
<script>
var xt=true;
function mode(n){
  xt=(n==1);
  document.getElementById('x').style.display=xt?'block':'none';
  document.getElementById('m').style.display=xt?'none':'block';
  document.getElementById('t1').className=xt?'on':'';
  document.getElementById('t2').className=xt?'':'on';
}
function v(id){return document.getElementById(id).value.trim();}
function send(){
  var body=JSON.stringify({pin:v('pin'),xtream:xt,name:v('name'),server:v('server'),user:v('user'),pass:v('pass'),m3u:v('m3u')});
  var msg=document.getElementById('msg');
  msg.style.display='block';msg.style.background='#12122a';msg.textContent='Enviando...';
  fetch('/save',{method:'POST',headers:{'Content-Type':'application/json'},body:body})
    .then(function(r){return r.json();})
    .then(function(j){msg.textContent=j.msg;msg.style.background=j.ok?'#103a22':'#3a1a22';})
    .catch(function(){msg.textContent='No se pudo enviar. Revisa que el celular y la TV estén en el mismo WiFi.';msg.style.background='#3a1a22';});
}
</script></body></html>''';
