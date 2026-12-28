// Explorateur : visite l'appli tout seul, sur chaque type d'appareil, en allant toujours vers ce qu'il n'a
// pas encore essayé. Il signale : erreurs, débordements, écrans vides, sélection perdue ou hors écran (TV),
// et boutons que la télécommande n'atteint jamais.
//
//   flutter test checks/explorateur_test.dart --dart-define=PAS=600 --dart-define=GRAINES=3
// ignore_for_file: non_constant_identifier_names, invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
import 'dart:math';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' show MediaKit;
import 'package:onde/core/app_state.dart';
import 'package:onde/core/models.dart';
import 'package:onde/core/native.dart';
import 'package:onde/main.dart';
import 'package:onde/player/player_screen.dart';
import 'package:onde/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_data.dart';
import 'donnees_tordues.dart';

const pas = int.fromEnvironment('PAS', defaultValue: 40);
const graines = int.fromEnvironment('GRAINES', defaultValue: 1);
const depart = int.fromEnvironment('DEPART', defaultValue: 1);

/// Absences normales dans un test : pas de vrai téléphone derrière.
final _normal = RegExp(r'MissingPlugin|WebViewPlatform|PlatformException|path_provider|HttpException|SocketException|HandshakeException|'
    r'Connection (refused|failed)|TimeoutException|google_cast|bonsoir|test://', caseSensitive: false);

/// Textes d'essai tapés dans les champs.
const _saisies = ['', 'a', 'é', "l'été", '   ', '%s%n', '<b>x</b>', '👩‍👩‍👧‍👦🇵🇹', '((((', r'\d+[', 'http://', '-1', '99999999999999999999', 'مرحبا', 'zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz'];

class Constat {
  int fois = 0;
  final String ou, chemin, detail;
  Constat(this.ou, this.chemin, this.detail);
}

final constats = <String, Constat>{};
final vus = <String, Set<String>>{}; // écran → éléments vus
final touches = <String, Set<String>>{}; // écran → éléments sélectionnés (TV)

class Explorateur {
  final WidgetTester tester;
  final Device appareil;
  final Random g;
  final chemin = <String>[];
  final essais = <String, int>{};
  int perdue = 0;
  String dernierEcran = '?'; // jamais relu pendant une erreur : on peut être en pleine mise en page
  Explorateur(this.tester, this.appareil, int graine) : g = Random(graine);

  void note(String genre, String quoi, [String detail = '']) {
    if (_normal.hasMatch(quoi)) return;
    final k = '$genre : ${quoi.replaceAll(RegExp(r'\s+'), ' ')}';
    final cle = k.replaceAll(RegExp(r'by \d+(\.\d+)?'), 'by #');
    (constats[cle.length > 260 ? cle.substring(0, 260) : cle] ??=
            Constat('${appareil.name} · $dernierEcran', chemin.reversed.take(9).toList().reversed.join(' › '), detail))
        .fois++;
  }

  List<String> textes(Element? racine, [int max = 4]) {
    final out = <String>[];
    void lit(Element e) {
      if (out.length >= max) return;
      final w = e.widget;
      if (w is Text && (w.data ?? '').trim().isNotEmpty) out.add(w.data!.trim());
      if (w is Icon && w.icon != null && out.isEmpty) out.add('i${w.icon!.codePoint.toRadixString(16)}');
      e.debugVisitOnstageChildren(lit);
    }

    if (racine != null && racine.mounted) lit(racine);
    return out;
  }

  /// Nom de l'écran au premier plan (type du widget de page, ou panneau).
  String ecran() {
    var nom = '?';
    void lit(Element e) {
      final t = e.widget.runtimeType.toString();
      if (t.endsWith('Screen') || t.endsWith('Page') || t.endsWith('Panel') || t.endsWith('Dialog') || t.endsWith('Pad') || t == '_Shell' || t.endsWith('Sheet')) nom = t;
      e.debugVisitOnstageChildren(lit);
    }

    final r = tester.binding.rootElement;
    if (r != null) lit(r);
    return dernierEcran = nom;
  }

  Size get taille => tester.view.physicalSize / tester.view.devicePixelRatio;

  /// Tout ce qui se touche, visible et vraiment atteignable au doigt.
  List<(String, Offset)> cibles() {
    final out = <(String, Offset)>[];
    for (final e in find.byWidgetPredicate((w) => w is GestureDetector && w.onTap != null || w is InkResponse && w.onTap != null || w is EditableText).evaluate()) {
      final r = e.renderObject;
      if (r is! RenderBox || !r.attached || !r.hasSize || r.size.isEmpty) continue;
      final c = r.localToGlobal(r.size.center(Offset.zero));
      if (c.dx < 0 || c.dy < 0 || c.dx > taille.width || c.dy > taille.height) continue;
      final h = HitTestResult();
      tester.binding.hitTestInView(h, c, tester.view.viewId);
      if (!h.path.any((x) => x.target == r)) continue;
      out.add((e.widget is EditableText ? 'champ de texte' : textes(e, 2).join(' '), c));
    }
    return out;
  }

  Future<void> attend([int ms = 350]) async {
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(Duration(milliseconds: ms));
  }

  void remet() {
    final s = AppState.I;
    if (s.current == null || !s.hasCatalog) setupCatalog();
  }

  Future<void> doigt() async {
    final c = cibles(), lieu = ecran();
    (vus[lieu] ??= {}).addAll(c.map((x) => x.$1));
    final de = g.nextDouble();
    if (de < .10 || c.isEmpty) {
      chemin.add('retour');
      await tester.binding.handlePopRoute();
    } else if (de < .22) {
      final v = g.nextBool();
      chemin.add(v ? 'défile' : 'défile à côté');
      final p = Offset(taille.width * (.3 + .4 * g.nextDouble()), taille.height * (.35 + .4 * g.nextDouble()));
      final d = (g.nextDouble() < .7 ? -1 : 1) * (v ? taille.height : taille.width) * .45;
      final geste = await tester.startGesture(p, kind: PointerDeviceKind.touch);
      for (var i = 0; i < 5; i++) {
        await geste.moveBy(v ? Offset(0, d / 5) : Offset(d / 5, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await geste.up();
    } else if (de < .25 && appareil.w < 700) {
      chemin.add('tourne le téléphone');
      final t = tester.view.physicalSize;
      tester.view.physicalSize = Size(t.height, t.width);
      x_marges(tester);
    } else {
      c.shuffle(g);
      c.sort((a, b) => (essais['$lieu|${a.$1}'] ?? 0).compareTo(essais['$lieu|${b.$1}'] ?? 0));
      final x = c.first, cle = '$lieu|${x.$1}';
      essais[cle] = (essais[cle] ?? 0) + 1;
      if (x.$1 == 'champ de texte') {
        final s = _saisies[g.nextInt(_saisies.length)];
        chemin.add('écrit « ${s.length > 12 ? '${s.substring(0, 12)}…' : s} »');
        await tester.tapAt(x.$2);
        await attend(100);
        if (tester.testTextInput.hasAnyClients) {
          tester.testTextInput.enterText(s);
          await attend(100);
          if (g.nextBool()) await tester.testTextInput.receiveAction(TextInputAction.done);
        }
      } else if (g.nextDouble() < .15) {
        chemin.add('appui long « ${x.$1} »');
        await tester.longPressAt(x.$2);
      } else {
        chemin.add('« ${x.$1} »');
        await tester.tapAt(x.$2);
      }
    }
    await attend();
  }

  static const _touches = {
    '↓': LogicalKeyboardKey.arrowDown,
    '→': LogicalKeyboardKey.arrowRight,
    '↑': LogicalKeyboardKey.arrowUp,
    '←': LogicalKeyboardKey.arrowLeft,
    'OK': LogicalKeyboardKey.select,
    'menu': LogicalKeyboardKey.contextMenu,
  };

  String selection() {
    final f = FocusManager.instance.primaryFocus;
    if (f == null || f is FocusScopeNode || f.context == null) return '';
    return '${f.debugLabel ?? ''}|${textes(f.context as Element, 2).join(' ')}';
  }

  bool _egaree() {
    final f = FocusManager.instance.primaryFocus;
    if (f == null || f is FocusScopeNode || f.context == null) return true;
    final r = f.rect;
    return f.debugLabel != 'player-root' && f.debugLabel != 'bande-annonce' && f.debugLabel != 'deux chaînes' && r.width * r.height > taille.width * taille.height * .9;
  }

  Future<void> telecommande() async {
    final lieu = ecran(), sel = selection();
    (touches[lieu] ??= {}).add(sel.split('|').last);
    (vus[lieu] ??= {}).addAll([
      for (final e in find.byType(Focusable).evaluate())
        if (e.renderObject case final RenderBox r when r.attached && r.hasSize && (Offset.zero & taille).contains(r.localToGlobal(r.size.center(Offset.zero)))) textes(e, 2).join(' ')
    ]);
    if (g.nextDouble() < .07) {
      chemin.add('retour');
      await tester.binding.handlePopRoute();
    } else {
      final ks = _touches.keys.toList()..shuffle(g);
      // Le moins essayé d'abord, à partir de cet élément précis
      ks.sort((a, b) => ((essais['$lieu|$sel|$a'] ?? 0) + (a == 'menu' ? 2 : 0)).compareTo((essais['$lieu|$sel|$b'] ?? 0) + (b == 'menu' ? 2 : 0)));
      final k = g.nextDouble() < .75 ? ks.first : ks[g.nextInt(ks.length)];
      essais['$lieu|$sel|$k'] = (essais['$lieu|$sel|$k'] ?? 0) + 1;
      chemin.add('$k${sel.split('|').last.isEmpty ? '' : ' (depuis ${sel.split('|').last})'}');
      if (g.nextDouble() < .06) {
        await tester.sendKeyDownEvent(_touches[k]!);
        for (var i = 0; i < 8; i++) {
          await tester.sendKeyRepeatEvent(_touches[k]!);
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.sendKeyUpEvent(_touches[k]!);
        chemin.add('(maintenu)');
      } else {
        await tester.sendKeyEvent(_touches[k]!);
      }
    }
    await attend();
    if (tester.testTextInput.isVisible && g.nextBool()) {
      tester.testTextInput.enterText(_saisies[g.nextInt(_saisies.length)]);
      await attend(100);
    }
    if (_egaree()) {
      await attend(900); // le temps d'une ouverture d'écran
      if (_egaree()) {
        final ou = ecran(), trace = List.of(chemin);
        var revient = false;
        for (final k in ['↓', '→', '↑', '←']) {
          await tester.sendKeyEvent(_touches[k]!);
          await attend(250);
          if (!_egaree()) revient = true;
        }
        chemin
          ..clear()
          ..addAll(trace);
        note(revient ? 'sélection absente (une flèche la ramène)' : 'SÉLECTION PERDUE', ou, 'focus ${FocusManager.instance.primaryFocus} ; écran ${textes(tester.binding.rootElement, 8)}');
      }
    } else {
      final r = FocusManager.instance.primaryFocus!.rect;
      if (!r.overlaps(Offset.zero & taille)) {
        await attend(700);
        if (!_egaree() && !FocusManager.instance.primaryFocus!.rect.overlaps(Offset.zero & taille)) note('sélection hors écran', '${ecran()} ${selection()}');
      }
    }
  }

  Future<void> visite(int n) async {
    var vides = 0;
    for (var i = 0; i < n; i++) {
      appareil.tv ? await telecommande() : await doigt();
      if (textes(tester.binding.rootElement, 2).isEmpty && find.byType(PlayerScreen).evaluate().isEmpty) {
        if (++vides == 4) note('écran vide', ecran());
      } else {
        vides = 0;
      }
      textesCasses();
      remet();
    }
  }

  /// Un texte avec une moitié d'emoji ne s'affiche pas : on dit lequel, et qui l'a créé.
  void textesCasses() {
    void lit(Element e) {
      final w = e.widget;
      final t = w is Text ? w.data ?? w.textSpan?.toPlainText() ?? '' : w is RichText ? w.text.toPlainText() : '';
      if (texteSain(t) != t) note('texte cassé', '${t.runes.map((r) => r.toRadixString(16)).join(' ')} dans ${e.debugGetCreatorChain(9)}');
      e.visitChildren(lit);
    }

    if (tester.binding.rootElement case final r?) lit(r);
  }
}

/// Encoche, barre d'état et barre de navigation d'un vrai téléphone, debout ou couché.
void x_marges(WidgetTester tester) {
  final r = tester.view.devicePixelRatio, t = tester.view.physicalSize / r;
  if (min(t.width, t.height) > 600) return;
  final m = t.width > t.height
      ? FakeViewPadding(left: 47 * r, right: 47 * r, bottom: 21 * r, top: 24 * r)
      : FakeViewPadding(top: 47 * r, bottom: 34 * r);
  tester.view.padding = m;
  tester.view.viewPadding = m;
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    NetImage.offline = true;
    PlayerScreen.headless = true;
    try {
      MediaKit.ensureInitialized();
    } catch (_) {}
    await loadFonts();
    await AppState.I.init();
  });

  for (final tordu in [false, true]) {
    for (final d in devices) {
      for (var n = depart; n < depart + graines; n++) {
        testWidgets('${tordu ? 'données tordues' : 'visite'} · ${d.name} · $n', (tester) async {
          tordu ? catalogueTordu() : setupCatalog();
          Native.isTv = d.tv && !d.name.startsWith('iPad');
          tester.view.physicalSize = Size(d.w * d.dpr, d.h * d.dpr);
          tester.view.devicePixelRatio = d.dpr;
          x_marges(tester);
          addTearDown(AppState.I.flushArt);
          final x = Explorateur(tester, d, n * 1000 + d.name.length);
          final avant = FlutterError.onError;
          FlutterError.onError = (e) {
            final long = e.toString();
            final ou = RegExp(r'(\w+:file:///\S*/(lib/\S+))').firstMatch(long)?.group(2) ?? RegExp(r'package:onde/\S+').firstMatch(e.stack.toString())?.group(0) ?? '';
            x.note('erreur', '${e.exceptionAsString().split('\n').first} [$ou]', '${e.stack}'.split('\n').where((l) => ou.isEmpty || l.contains('package:onde')).take(9).join(' ← '));
          };
          await tester.pumpWidget(const UtopiaApp());
          for (var i = 0; i < 14; i++) {
            await tester.pump(const Duration(milliseconds: 400));
          }
          await x.visite(pas);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 70)); // les minuteries en cours se terminent
          FlutterError.onError = avant;
          tester.takeException();
          Native.isTv = false;
          tester.view.reset();
          FocusManager.instance.primaryFocus?.unfocus();
        }, timeout: const Timeout(Duration(minutes: 12)));
      }
    }
  }

  tearDownAll(() {
    final b = StringBuffer('\n===== EXPLORATEUR =====\n');
    for (final e in vus.entries) {
      final jamais = e.value.difference(touches[e.key] ?? {}).where((x) => x.isNotEmpty);
      b.writeln('ÉCRAN ${e.key} : ${e.value.length} éléments');
      if (touches[e.key] != null && jamais.isNotEmpty) b.writeln('   jamais atteints à la télécommande : ${jamais.take(12).join(' | ')}');
    }
    for (final e in constats.entries) {
      b.writeln('CONSTAT x${e.value.fois} ${e.key}\n   où : ${e.value.ou}\n   chemin : ${e.value.chemin}${e.value.detail.isEmpty ? '' : '\n   détail : ${e.value.detail}'}');
    }
    b.writeln('BILAN ${constats.length} constat(s), ${vus.length} écrans');
    // ignore: avoid_print
    print(b);
    if (constats.keys.any((k) => !k.startsWith('sélection absente'))) fail('${constats.length} constat(s), voir plus haut');
  });
}
