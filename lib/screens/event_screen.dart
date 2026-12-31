import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_state.dart';
import '../core/event_show.dart';
import '../core/launcher.dart' show showToast;
import '../core/look.dart';
import '../core/theme.dart';
import '../player/player_screen.dart';
import '../widgets/common.dart';

/// Lance un épisode de la série maison ; l'autre suit tout seul.
Future<void> playEvent(BuildContext context, [int? i, bool fromStart = false]) async {
  final x = EventShow.I;
  if (!x.out) return showToast(context, 'Cette vidéo n’est plus disponible', icon: Icons.info_outline_rounded);
  final at = (i ?? x.nextIndex).clamp(0, x.episodes.length - 1);
  if (fromStart) await AppState.I.removeProgress(x.key(x.episodes[at]));
  if (!context.mounted) return;
  return PlayerScreen.open(context, x.playlist, at);
}

/// À la première ouverture après la sortie : l'annonce, une seule fois par appareil. Vrai si c'est réglé.
Future<bool> announceEvent(BuildContext context) async {
  final x = EventShow.I;
  if (!x.featured) return false;
  final p = await SharedPreferences.getInstance(), k = 'eventShow.seen|${x.slug}';
  if (p.getBool(k) ?? false) return true;
  if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
  if (x.poster.isNotEmpty) await NetImage.precache(context, x.poster, 700).timeout(const Duration(seconds: 5), onTimeout: () => false);
  if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
  await p.setBool(k, true);
  if (!context.mounted) return true;
  final go = await showDialog<bool>(context: context, barrierColor: const Color(0xD9000000), builder: (_) => const _Announce());
  if (go == true && context.mounted) await playEvent(context);
  return true;
}

class _Announce extends StatelessWidget {
  const _Announce();

  @override
  Widget build(BuildContext context) {
    final x = EventShow.I, size = MediaQuery.sizeOf(context), side = size.width > size.height;
    final h = side ? math.min(size.height * .74, 520.0) : math.min(size.height * .46, size.width * .62 * 1.5);
    final art = ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(width: h / 1.5, height: h, child: NetImage(x.poster, label: x.title, cacheWidth: 700)));
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: side ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Text('Ça vient de sortir', style: TextStyle(color: C.accent2, fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(x.title, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: side ? TextAlign.start : TextAlign.center, style: TextStyle(fontSize: side ? 36 : 28, height: 1.08, fontWeight: FontWeight.w900, letterSpacing: -.8)),
        const SizedBox(height: 10),
        Text(
          x.plot.isNotEmpty ? x.plot : '${x.episodes.length} épisodes à regarder maintenant sur UTOPIA.',
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          textAlign: side ? TextAlign.start : TextAlign.center,
          style: const TextStyle(color: Color(0xFFD5DAE3), fontSize: 15, height: 1.4),
        ),
        const SizedBox(height: 22),
        Wrap(spacing: 10, runSpacing: 10, alignment: side ? WrapAlignment.start : WrapAlignment.center, children: [
          PillButton(label: 'Regarder', icon: Icons.play_arrow_rounded, primary: true, autofocus: true, onTap: () => Navigator.pop(context, true)),
          PillButton(label: 'Plus tard', icon: Icons.schedule_rounded, onTap: () => Navigator.pop(context, false)),
        ]),
      ],
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: side ? 860 : 440),
        child: SingleChildScrollView(
          child: side
              ? Row(children: [art, const SizedBox(width: 34), Expanded(child: text)])
              : Column(mainAxisSize: MainAxisSize.min, children: [art, const SizedBox(height: 22), text]),
        ),
      ),
    );
  }
}

/// La fiche de la série maison.
class EventScreen extends StatelessWidget {
  const EventScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EventScreen()));

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0),
        body: ListenableBuilder(
          listenable: Listenable.merge([EventShow.I, AppState.I]),
          builder: (context, _) {
            final x = EventShow.I;
            if (!x.out) return const EmptyState(Icons.movie_outlined, 'Cette série n’est plus disponible.');
            final wide = isWide(context), size = MediaQuery.sizeOf(context), side = pageSide(context);
            final cardW = wide ? math.min((size.width - side * 2 - 18) / 2, 380.0) : size.width - side * 2;
            return Stack(children: [
              if (x.backdrop.isNotEmpty)
                Positioned(
                  top: 0,
                  left: wide ? size.width * .3 : 0, // sur TV l'image est à droite, le texte à gauche
                  right: 0,
                  height: wide ? size.width * .7 * 9 / 16 : math.min(size.width * .72, size.height * .6),
                  child: NetImage(x.backdrop, label: '', cacheWidth: 1280, quiet: true),
                ),
              if (wide)
                Positioned(
                  top: 0,
                  left: size.width * .3 - 1,
                  right: 0,
                  height: size.width * .7 * 9 / 16 + 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: LinearGradient(colors: [C.bg, C.bg.withValues(alpha: .35), C.bg.withValues(alpha: 0)], stops: const [0, .3, .6])),
                    child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [C.bg.withValues(alpha: 0), C.bg], stops: const [.55, 1]))),
                  ),
                )
              else
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [C.bg.withValues(alpha: .1), C.bg], stops: [0, math.min(.8, size.width * .72 / size.height)]),
                    ),
                  ),
                ),
              Positioned.fill(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(side, wide ? size.height * .1 : math.min(size.width * .56, size.height * .4), side, 40),
                  children: [
                    Text(x.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: wide ? 44 : 30, height: 1.06, fontWeight: FontWeight.w900, letterSpacing: -1)),
                    const SizedBox(height: 8),
                    Text('Série UTOPIA · ${x.episodes.length} épisode${x.episodes.length > 1 ? 's' : ''}', style: const TextStyle(color: Color(0xFFD5DAE3), fontSize: 14, fontWeight: FontWeight.w600)),
                    if (x.plot.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      ConstrainedBox(constraints: BoxConstraints(maxWidth: wide ? math.min(620, size.width * .46) : 620), child: Text(x.plot, style: const TextStyle(color: Color(0xFFC3C9D4), fontSize: 15, height: 1.45))),
                    ],
                    const SizedBox(height: 18),
                    Align(alignment: Alignment.centerLeft, child: PillButton(label: x.playLabel, icon: Icons.play_arrow_rounded, primary: true, autofocus: true, onTap: () => playEvent(context))),
                    SizedBox(height: wide ? 26 : 24),
                    const Text('Épisodes', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Wrap(spacing: 18, runSpacing: 14, children: [
                      for (final (i, e) in x.episodes.indexed)
                        SizedBox(
                          width: cardW,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            WideCard(width: cardW, title: e.title, subtitle: AppState.I.isWatched(x.key(e)) ? 'Déjà vu' : '', image: e.image.isNotEmpty ? e.image : x.backdrop, progress: x.progress(e), onTap: () => playEvent(context, i), onLongPress: () => playEvent(context, i, true)),
                            if (e.plot.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(e.plot, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFA7AEBB), fontSize: 13.5, height: 1.35))),
                          ]),
                        ),
                    ]),
                    SizedBox(height: Look.cur.cardGap),
                  ],
                ),
              ),
            ]);
          },
        ),
      );
}
