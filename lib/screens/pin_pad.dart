import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';

final _pinKeys = <LogicalKeyboardKey, int>{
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

/// Teclado numerico para el PIN (4 numeros). Devuelve el PIN escrito o null si
/// se cancela. Si se pasa [validator], solo se cierra cuando devuelve true
/// (si no, muestra "PIN incorrecto" y deja volver a intentar).
Future<String?> pinPad(
  BuildContext context,
  String title, {
  String? subtitle,
  bool Function(String pin)? validator,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _PinPad(title: title, subtitle: subtitle, validator: validator),
  );
}

class _PinPad extends StatefulWidget {
  final String title;
  final String? subtitle;
  final bool Function(String pin)? validator;
  const _PinPad({required this.title, this.subtitle, this.validator});
  @override
  State<_PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<_PinPad> {
  String _pin = '';
  String? _err;

  void _digit(int d) {
    if (_pin.length >= 4) return;
    setState(() {
      _pin += '$d';
      _err = null;
    });
    if (_pin.length == 4) _submit();
  }

  void _back() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _submit() {
    final v = widget.validator;
    if (v == null || v(_pin)) {
      Navigator.of(context).pop(_pin);
    } else {
      setState(() {
        _err = 'PIN incorrecto';
        _pin = '';
      });
    }
  }

  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final d = _pinKeys[e.logicalKey];
    if (d != null) {
      _digit(d);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _back();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _key(String label, VoidCallback onTap, {bool autofocus = false}) {
    return SizedBox(
      width: 72,
      height: 54,
      child: FilledButton.tonal(
        autofocus: autofocus,
        onPressed: onTap,
        style: FilledButton.styleFrom(
            padding: EdgeInsets.zero,
            backgroundColor: const Color(0xFF241A55)),
        child: Text(label,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: kCard,
      child: Focus(
        onKeyEvent: _onKey,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                if (widget.subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(widget.subtitle!,
                      textAlign: TextAlign.center,
                      style:
                          const TextStyle(color: Colors.white60, fontSize: 13)),
                ],
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 4; i++)
                      Container(
                        width: 16,
                        height: 16,
                        margin: const EdgeInsets.symmetric(horizontal: 7),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < _pin.length ? kAccent : Colors.transparent,
                          border: Border.all(color: kAccent, width: 2),
                        ),
                      ),
                  ],
                ),
                SizedBox(
                  height: 24,
                  child: Center(
                    child: Text(_err ?? '',
                        style: const TextStyle(
                            color: Colors.redAccent, fontSize: 13)),
                  ),
                ),
                for (final row in const [
                  [1, 2, 3],
                  [4, 5, 6],
                  [7, 8, 9]
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final d in row)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: _key('$d', () => _digit(d),
                                autofocus: d == 5),
                          ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: _key('⌫', _back),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: _key('0', () => _digit(0)),
                      ),
                      const SizedBox(width: 80),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
