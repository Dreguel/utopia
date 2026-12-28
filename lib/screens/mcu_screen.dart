import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/launcher.dart';
import '../core/mcu.dart';
import '../core/native.dart';
import '../core/platforms.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/item_menu.dart';

/// Marathon Marvel : tous les films et séries dans l'ordre de ta liste, avec ce qui est
/// disponible sur ton serveur, ce que tu as vu, et « Reprendre le marathon ».
class McuScreen extends StatefulWidget {
  const McuScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const McuScreen()));

  @override
  State<McuScreen> createState() => _McuScreenState();
}

class _McuScreenState extends State<McuScreen> {
  List<McuMatch> list = [];
  bool bonus = true; // afficher les films Fox / Sony

  @override
  void initState() {
    super.initState();
    Mcu.matches().then((l) {
      if (mounted) setState(() => list = l);
    });
  }

  static String _key(McuMatch e) => 'mcu:${e.entry.n}';

  /// Film : vu dans l'appli. Série : une même série revient à plusieurs endroits de la liste (S.H.I.E.L.D.),
  /// chaque étape se coche donc à la main (appui long).
  bool _seen(McuMatch e) {
    final s = AppState.I;
    return s.isWatched(_key(e)) || e.movie != null && s.isWatched('movie:${e.movie!.id}');
  }

  void _menu(McuMatch e) {
    final s = AppState.I, seen = _seen(e);
    showItemMenu(context, title: e.entry.label, entries: [
      MenuEntry(Icons.info_outline_rounded, e.movie != null ? 'Voir le film' : 'Voir les épisodes', () => _open(e)),
      MenuEntry(seen ? Icons.visibility_off_outlined : Icons.check_circle_outline_rounded, seen ? 'Marquer comme non vu' : 'Marquer comme vu', () async {
        await s.markWatched(_key(e), const {'type': 'mcu'}, !seen);
        final m = e.movie;
        if (m != null) await s.markWatched('movie:${m.id}', Launcher.movieItem(m).meta, !seen);
      }),
    ]);
  }

  void _open(McuMatch e) {
    if (e.movie != null) Menus.openMovie(context, e.movie!);
    if (e.series != null) Menus.openSeries(context, e.series!);
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    // (dans le ListenableBuilder : la barre et « Reprendre » avancent dès qu'un titre est vu)
    return Scaffold(body: ListenableBuilder(listenable: AppState.I, builder: (context, _) => _page(context, wide)));
  }

  Widget _page(BuildContext context, bool wide) {
    final shown = [for (final e in list) if (bonus || !e.entry.bonus) e];
    final found = shown.where((e) => e.found).toList();
    final seen = found.where(_seen).length;
    final next = found.where((e) => !_seen(e)).firstOrNull;
    final logo = Platforms.I.logos['marvel'];
    return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Container(
                padding: EdgeInsets.fromLTRB(wide ? 32 : 16, MediaQuery.paddingOf(context).top + 16, 16, 18),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xB0E62429), Color(0x00000000)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      if (!Native.isTv) BackButton(onPressed: () => Navigator.of(context).maybePop()),
                      if (logo != null)
                        SizedBox(height: 40, width: 150, child: NetImage(logo, fit: BoxFit.contain, quiet: true, cacheWidth: 400))
                      else
                        const Text('MARVEL', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                    ]),
                    const SizedBox(height: 10),
                    const Text('Le marathon, dans l\'ordre de ta liste',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(
                      list.isEmpty
                          ? 'Recherche de tes films et séries…'
                          : '$seen vus sur ${found.length} disponibles sur ton serveur · ${shown.length} titres au total\nAppui long sur un titre pour le cocher',
                      style: TextStyle(color: C.muted),
                    ),
                    if (found.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: seen / found.length,
                          minHeight: 5,
                          color: const Color(0xFFE62429),
                          backgroundColor: Colors.white12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      if (next != null)
                        PillButton(
                          label: seen == 0 ? 'Commencer le marathon' : 'Reprendre : ${next.entry.n}. ${next.entry.fr}',
                          icon: Icons.play_arrow_rounded,
                          primary: true,
                          autofocus: true,
                          onTap: () => _open(next),
                        ),
                      PillButton(
                        label: bonus ? 'Masquer les bonus (Fox, Sony)' : 'Afficher les bonus',
                        icon: bonus ? Icons.filter_alt_rounded : Icons.filter_alt_off_rounded,
                        onTap: () => setState(() => bonus = !bonus),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(wide ? 32 : 12, 0, wide ? 32 : 12, 40),
              sliver: SliverList.builder(
                itemCount: shown.length,
                itemBuilder: (_, i) => _Row(match: shown[i], seen: _seen(shown[i]), onTap: () => _open(shown[i]), onMenu: () => _menu(shown[i])),
              ),
            ),
          ],
    );
  }
}

class _Row extends StatelessWidget {
  final McuMatch match;
  final bool seen;
  final VoidCallback onTap, onMenu;
  const _Row({required this.match, required this.seen, required this.onTap, required this.onMenu});

  @override
  Widget build(BuildContext context) {
    final e = match.entry;
    final poster = match.movie?.poster ?? match.series?.poster ?? '';
    final status = !match.found
        ? (e.kind == 'x' ? 'Court-métrage / web-série' : 'Pas sur ton serveur')
        : (e.kind == 'm' ? 'Film' : 'Série');
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text('${e.n}',
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: match.found ? C.text : C.muted)),
          ),
          const SizedBox(width: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 46,
              height: 69,
              child: poster.isEmpty
                  ? ColoredBox(color: C.surface2, child: Icon(Icons.movie_outlined, color: C.muted, size: 20))
                  : NetImage(poster, fit: BoxFit.cover, quiet: true, cacheWidth: 120),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: match.found ? C.text : C.muted)),
                const SizedBox(height: 3),
                Text(status, style: TextStyle(fontSize: 12, color: C.muted)),
              ],
            ),
          ),
          if (seen) const Icon(Icons.check_circle_rounded, color: Color(0xFF4CAF50)),
        ],
      ),
    );
    if (!match.found) return Opacity(opacity: 0.55, child: row);
    return Focusable(onTap: onTap, onLongPress: onMenu, radius: 10, child: row);
  }
}
