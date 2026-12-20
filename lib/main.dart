import 'package:flutter/material.dart';
import 'models.dart';
import 'iptv_service.dart';
import 'storage.dart';
import 'screens/login.dart';
import 'package:media_kit/media_kit.dart' show MediaKit;
import 'parental.dart';
import 'screens/home.dart';

const kBg = Color(0xFF05050F);
const kCard = Color(0xFF12122A);
const kPrimary = Color(0xFF7B61FF);
const kAccent = Color(0xFF00E5FF);
const kViolet = Color(0xFF7B2FFF);
const kPurpleBg = Color(0xFF1A0B3D);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await Parental.i.load();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IPTV DIGITAL MX',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.dark(
          primary: kPrimary,
          secondary: kAccent,
          surface: kCard,
        ),
        focusColor: kAccent.withOpacity(0.25),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: kCard,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF2A2A55)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: kAccent, width: 2),
          ),
        ),
      ),
      home: const SplashGate(),
    );
  }
}

/// Pantalla inicial con el logo grande. Si hay un perfil guardado,
/// entra solo; si falla, abre el login mostrando el motivo.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key});
  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final minTime = Future.delayed(const Duration(milliseconds: 1500));
    final p = await Store.lastProfile();
    Library? lib;
    String? error;
    if (p != null) {
      try {
        lib = await IptvService.connect(p);
        Store.setActive(p);
      } catch (e) {
        error = friendlyError(e);
        await Store.clearLast();
      }
    }
    await minTime;
    if (!mounted) return;
    final Widget next = (lib != null && p != null)
        ? HomeScreen(lib: lib, profile: p)
        : LoginScreen(initialError: error);
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: (_) => next));
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size;
    final size = (w.shortestSide * 0.9).clamp(200.0, 700.0);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/logo.png', width: size, height: size),
            const SizedBox(height: 12),
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 3, color: kAccent),
            ),
          ],
        ),
      ),
    );
  }
}
