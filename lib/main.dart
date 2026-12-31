import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'widgets/due_banner.dart';
import 'widgets/intro.dart';
import 'widgets/screensaver.dart';
import 'core/my_videos.dart';
import 'core/app_state.dart';
import 'core/downloads.dart';
import 'core/look.dart';
import 'core/errors.dart';
import 'core/event_show.dart';
import 'core/fluidity.dart';
import 'core/native.dart';
import 'core/reminders.dart';
import 'core/sync.dart';
import 'core/team_watch.dart';
import 'core/theme.dart';
import 'core/tv_link.dart';
import 'screens/login_screen.dart';
import 'screens/profiles_screen.dart';
import 'screens/shell.dart';

Future<void> main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await ErrorLog.init();

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      ErrorLog.add(details.exception, details.stack, where: details.library ?? '');
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      ErrorLog.add(error, stack, where: 'plateforme');
      return true;
    };
    // Au lieu d'un écran gris, un petit encart discret si un élément plante
    ErrorWidget.builder = (details) => Container(
          color: C.surface,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(8),
          child: Icon(Icons.error_outline_rounded, color: C.muted, size: 20),
        );


    MediaKit.ensureInitialized();
    await Native.init();
    // Télécommande : le focus se voit dès le premier écran (sinon il faut d’abord appuyer sur une flèche).
    if (Native.isTv) FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    // Limite la mémoire des images (les box TV ont peu de RAM)
    // (le plafond en nombre était atteint avant celui en Mo : les images repartaient au décodage)
    PaintingBinding.instance.imageCache
      ..maximumSize = 1000
      ..maximumSizeBytes = (Native.lowEnd ? 90 : 160) << 20;
    await AppState.I.init();
    Downloads.I.init();
    MyVideos.I.init(); // en fond : la liste en cache s'affiche tout de suite
    FastPageTransitions.fades = () => AppState.I.fades;
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: C.bg,
    ));
    Fluidity.start();
    Sync.I.start();
    Reminders.I
      ..onDue = showDue
      ..start();
    TeamWatch.I.start();
    EventShow.I.start(); // en fond
    if (Native.isTv) TvLink.listen(); // films envoyés depuis le téléphone
    // Thème de Noël : arrive et repart tout seul, même si l'appli reste ouverte à minuit
    Timer.periodic(const Duration(minutes: 5), (_) => AppState.I.checkSeason());
    AppLifecycleListener(onResume: AppState.I.checkSeason);
    runApp(const UtopiaApp());
  }, (error, stack) => ErrorLog.add(error, stack, where: 'zone'));
}

class UtopiaApp extends StatelessWidget {
  const UtopiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UTOPIA',
      navigatorKey: TvLink.navigator,
      debugShowCheckedModeBanner: false,
      showPerformanceOverlay: AppState.I.perfOverlay,
      theme: buildTheme(),
      scrollBehavior: const _Elastic(),
      shortcuts: tvShortcuts,
      // Toucher en dehors d'un champ de texte ferme le clavier (iPhone notamment)
      builder: (context, child) => _TvScaler(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () {
            final f = FocusManager.instance.primaryFocus;
            if (f?.context?.findAncestorWidgetOfExactType<EditableText>() != null) f!.unfocus();
          },
          child: child,
        ),
      ),
      home: IdleWatch(child: UtopiaIntro(
        child: ListenableBuilder(
          listenable: AppState.I,
          builder: (_, __) {
            final s = AppState.I;
            if (s.current == null) return const LoginScreen();
            if (!s.profileChosen) return const ProfilesScreen();
            return const Shell();
          },
        ),
      )),
    );
  }
}

/// Certaines TV affichent l'interface en 1920×1080 « réels » : tout paraîtrait minuscule.
/// Au-delà de 1400 px de large (écran paysage), on agrandit l'interface proportionnellement
/// (comme si l'écran faisait 1280 px de large).
class _TvScaler extends StatelessWidget {
  final Widget child;
  const _TvScaler({required this.child});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final size = mq.size;
    final tv = size.width >= 1400 && size.width >= size.height * 1.4;
    final base = tv ? size.width / 1280 : 1.0;
    // + taille de l'interface choisie dans les réglages (petite / normale / grande),
    // sans jamais faire basculer la disposition (TV/tablette ↔ téléphone)
    var scale = base * AppState.I.uiScale;
    final wideBase = size.width / base >= 900;
    if (wideBase && size.width / scale < 900) scale = size.width / 900;
    if (!wideBase && size.width / scale >= 900) scale = size.width / 899;
    // Taille du texte choisie dans Typographie (en plus de celle du système)
    final ts = Look.cur.textScale;
    final textScaler = ts == 1 ? mq.textScaler : TextScaler.linear(mq.textScaler.scale(1) * ts);
    if ((scale - 1).abs() < 0.001) {
      return ts == 1 ? child : MediaQuery(data: mq.copyWith(textScaler: textScaler), child: child);
    }
    final logical = Size(size.width / scale, size.height / scale);
    return FittedBox(
      fit: BoxFit.fill,
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: logical.width,
        height: logical.height,
        child: MediaQuery(
          data: mq.copyWith(
            size: logical,
            devicePixelRatio: mq.devicePixelRatio * scale,
            padding: mq.padding / scale,
            viewPadding: mq.viewPadding / scale,
            viewInsets: mq.viewInsets / scale,
            textScaler: textScaler,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Au doigt, les listes ont un peu d'élastique au bout au lieu de s'arrêter net. Sur TV, rien à tirer.
class _Elastic extends MaterialScrollBehavior {
  const _Elastic();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => Native.isTv ? const ClampingScrollPhysics() : const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}
