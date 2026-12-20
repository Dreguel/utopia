// Clavier UTOPIA à la télécommande : toutes les touches atteignables aux flèches,
// et le focus reste dans le clavier même quand l'écran derrière se met à jour.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onde/core/native.dart';
import 'package:onde/widgets/tv_text_field.dart';

void main() {
  testWidgets('clavier TV : lettres, ligne du bas, vol de focus', (tester) async {
    Native.isTv = true;
    addTearDown(() => Native.isTv = false);
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final ctrl = TextEditingController();
    final other = FocusNode();
    var submitted = '';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          TvTextField(
            child: TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: tvKeyboardType(),
              // comme la recherche : chaque lettre fait apparaître des résultats qui prennent le focus
              onChanged: (_) => other.requestFocus(),
              onSubmitted: (v) => submitted = v,
            ),
          ),
          Focus(focusNode: other, child: const SizedBox(width: 50, height: 50)),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    Future<void> key(LogicalKeyboardKey k, [int n = 1]) async {
      for (var i = 0; i < n; i++) {
        await tester.sendKeyEvent(k);
        await tester.pumpAndSettle();
      }
    }

    await key(LogicalKeyboardKey.select); // ouvre le clavier, focus sur « a »
    expect(find.text('espace'), findsOneWidget);
    await key(LogicalKeyboardKey.select);
    expect(ctrl.text, 'a');
    // le focus a été volé derrière puis rendu au clavier : on continue
    await key(LogicalKeyboardKey.arrowRight);
    await key(LogicalKeyboardKey.select);
    expect(ctrl.text, 'az');
    // ligne du bas : ↓ ×3 depuis la 2e ligne, puis espace
    await key(LogicalKeyboardKey.arrowDown, 3);
    await key(LogicalKeyboardKey.arrowLeft, 2);
    await key(LogicalKeyboardKey.arrowRight, 2);
    await key(LogicalKeyboardKey.select);
    expect(ctrl.text, 'az ');
    // effacer une lettre
    await key(LogicalKeyboardKey.arrowRight);
    await key(LogicalKeyboardKey.select);
    expect(ctrl.text, 'az');
    // OK valide
    await key(LogicalKeyboardKey.arrowRight, 2);
    await key(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('espace'), findsNothing);
    expect(submitted, 'az');
  });
}
