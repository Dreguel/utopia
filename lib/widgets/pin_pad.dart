import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/launcher.dart';
import '../core/theme.dart';
import 'common.dart';

/// Pavé numérique pour le code PIN (utilisable à la télécommande, au doigt ou au clavier).
Future<String?> askPin(BuildContext context, {required String title, String subtitle = ''}) {
  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fermer',
    barrierColor: Colors.black.withValues(alpha: 0.7),
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (ctx, _, __) => _PinPad(title: title, subtitle: subtitle),
    transitionBuilder: (ctx, a, _, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(a), child: child),
    ),
  );
}

/// Vrai si aucun code n'est défini, ou si le bon code est saisi.
Future<bool> checkPin(BuildContext context, {String reason = ''}) async {
  final pin = AppState.I.pin;
  if (pin.isEmpty) return true;
  final v = await askPin(context, title: 'Code parental', subtitle: reason);
  if (v == null) return false;
  if (v == pin) return true;
  if (context.mounted) showToast(context, 'Code incorrect', icon: Icons.lock_outline_rounded);
  return false;
}

/// Sur un profil enfant, demande le code avant une action réservée aux parents.
Future<bool> parentOnly(BuildContext context, String reason) async => !AppState.I.profile.kids || await checkPin(context, reason: reason);

class _PinPad extends StatefulWidget {
  final String title;
  final String subtitle;
  const _PinPad({required this.title, required this.subtitle});

  @override
  State<_PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<_PinPad> {
  String value = '';

  void _press(String k) {
    if (k == '⌫') {
      if (value.isNotEmpty) setState(() => value = value.substring(0, value.length - 1));
      return;
    }
    if (value.length >= 4) return;
    setState(() => value += k);
    if (value.length == 4) {
      Future.delayed(const Duration(milliseconds: 180), () {
        if (mounted) Navigator.of(context).pop(value);
      });
    }
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final c = e.character;
    if (c != null && RegExp(r'^[0-9]$').hasMatch(c)) {
      _press(c);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _press('⌫');
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _key(String k, {bool autofocus = false}) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Focusable(
        autofocus: autofocus,
        radius: 32,
        focusScale: 1.08,
        onTap: () => _press(k),
        child: Container(
          width: 64,
          height: 64,
          alignment: Alignment.center,
          color: Colors.white.withValues(alpha: 0.08),
          child: k == '⌫'
              ? const Icon(Icons.backspace_outlined, size: 22)
              : Text(k, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Téléphone couché : le pavé rétrécit pour rester entier
    return SafeArea(child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Padding(padding: const EdgeInsets.all(8), child: _pad(context)))));
  }

  Widget _pad(BuildContext context) {
    return Focus(
        // Écoute les chiffres sans être sélectionnable (sinon ←/→ tombait dessus et s'y perdait)
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: Material(
          color: const Color(0xF7111118),
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_rounded, color: C.accent, size: 30),
                const SizedBox(height: 10),
                Text(widget.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                if (widget.subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: SizedBox(
                      width: 240,
                      child: Text(widget.subtitle,
                          textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: 13)),
                    ),
                  ),
                const SizedBox(height: 18),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 4; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < value.length ? Colors.white : Colors.transparent,
                          border: Border.all(color: Colors.white54, width: 2),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                for (final row in const [
                  ['1', '2', '3'],
                  ['4', '5', '6'],
                  ['7', '8', '9'],
                ])
                  Row(mainAxisSize: MainAxisSize.min, children: [for (final k in row) _key(k, autofocus: k == '5')]),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(width: 76),
                    _key('0'),
                    _key('⌫'),
                  ],
                ),
              ],
            ),
          ),
        ),
    );
  }
}
