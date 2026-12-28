import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/look.dart';
import '../core/native.dart';
import '../core/theme.dart';
import 'common.dart';
import 'intro_films.dart';

/// Apparence rapide (bouton palette du menu / de la barre du haut, et Réglages > Apparence) :
/// thème, couleur, fond, taille, contour. Chaque choix s'applique tout de suite, pour ce profil.
Future<void> showLookPanel(BuildContext context) {
  final wide = isWide(context);
  Widget body() => ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(wide ? 26 : 14, wide ? 22 : 0, wide ? 26 : 14, 28),
          children: [
            Text('Apparence · ${AppState.I.profile.name}',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Seulement pour ce profil. Ça change tout de suite.', style: TextStyle(color: C.muted)),
            ),
            ...lookPickers(context),
          ],
        ),
      );
  if (wide) {
    return showDialog(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 60, vertical: 30),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 980), child: body()),
      ),
    );
  }
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SizedBox(height: MediaQuery.sizeOf(context).height * 0.85, child: body()),
  );
}

/// Les réglages d'apparence (même contenu dans le panneau rapide et dans les réglages).
List<Widget> lookPickers(BuildContext context, {bool autofocus = true}) {
  final s = AppState.I;
  final l = s.look;
  Future<void> set(Look v) => s.applyLook(v);
  final themes = builtInThemes;
  final themeOutline = l.isSet('focus') && l.c('focus') == l.c('primary');
  return [
    const _Title('Thème'),
    SizedBox(
      height: 134,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        itemCount: themes.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final t = themes[i];
          final on = t.look.sameAs(l);
          return SizedBox(
            width: 150,
            child: Focusable(
              autofocus: autofocus && i == 0,
              radius: 12,
              focusScale: 1.05,
              onTap: () => s.applyLook(t.look, t.name),
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: on ? 0.12 : 0.05),
                  border: Border.all(color: on ? C.accent : Colors.transparent, width: 2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _MiniPreview(look: t.look),
                    const SizedBox(height: 6),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topLeft,
                        child: Text(t.name.replaceFirst('UTOPIA ', ''),
                            maxLines: 1, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
    const _Title("Intro à l'ouverture"),
    _Chips(
      labels: [for (final e in AppState.introStyles) e.value],
      value: AppState.introStyles.indexWhere((e) => e.key == s.optStr(s.introKey, 'auto')),
      onTap: (i) => _setIntro(context, AppState.introStyles[i].key),
    ),
    const _Title("Son de l'intro Éclipse"),
    _Chips(
      labels: [for (final e in AppState.introSounds) e.key.isEmpty ? 'Aucun son (toutes les intros)' : e.value],
      value: AppState.introSounds.indexWhere((e) => e.key == s.introSound),
      onTap: (i) async {
        final v = AppState.introSounds[i].key;
        await s.setOpt('introSound', v);
        v.isEmpty ? Native.stopIntro() : Native.introSound(v); // on l'entend tout de suite
      },
    ),
    const _Title('Couleur'),
    Wrap(
      spacing: 9,
      runSpacing: 9,
      children: [
        for (final c in _accents)
          Focusable(
            radius: 20,
            focusScale: 1.15,
            onTap: () {
              var v = l.withColor('primary', Color(c));
              if (themeOutline) v = v.withColor('focus', Color(c));
              set(v);
            },
            child: _Dot(color: Color(c), selected: l.c('primary').toARGB32() == c),
          ),
      ],
    ),
    const _Title('Fond'),
    Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < appBackgrounds.length; i++)
          _BgTile(
            index: i,
            selected: _bgIndex(l) == i,
            onTap: () => set(_withBackground(l, i)),
          ),
      ],
    ),
    const _Title('Ce qui tombe en fond'),
    _Chips(
      labels: const ['Rien', 'Neige', 'Cœurs', 'Fleurs', 'Lumières d’été', 'Halloween'],
      value: l.snow ? 1 : const ['', '-', 'coeurs', 'fleurs', 'ete', 'halloween'].indexOf(l.fall),
      onTap: (i) => set(l.copyWith(snow: i == 1, fall: i < 2 ? '' : const ['', '', 'coeurs', 'fleurs', 'ete', 'halloween'][i])),
    ),
    const _Title("Taille de l'interface"),
    _Chips(
      labels: const ['Petite', 'Normale', 'Grande'],
      value: const {1: 0, 0: 1, 2: 2, 3: 0, 4: 2}[l.uiSize]!,
      onTap: (i) => set(l.copyWith(uiSize: const [1, 0, 2][i])),
    ),
    const _Title('Contour de sélection'),
    _Chips(
      labels: const ['Blanc', 'Couleur du thème'],
      value: themeOutline ? 1 : 0,
      onTap: (i) => set(i == 0 ? l.withColor('focus', null) : l.withColor('focus', l.c('primary'))),
    ),
    const SizedBox(height: 18),
    Align(
      alignment: Alignment.centerLeft,
      child: PillButton(
        label: 'Revenir à UTOPIA ORIGINAL',
        icon: Icons.restart_alt_rounded,
        onTap: () => s.applyLook(const Look(), 'UTOPIA ORIGINAL'),
      ),
    ),
  ];
}

/// « Bibliothèque » et « Mes films » se préparent avec les affiches du catalogue.
Future<void> _setIntro(BuildContext context, String v) async {
  final s = AppState.I;
  await s.setOpt(s.introKey, v);
  if (v != 'films' && v != 'biblio' || !context.mounted) return;
  final msg = ScaffoldMessenger.maybeOf(context);
  msg?.showSnackBar(const SnackBar(content: Text('Je prépare tes affiches…')));
  final ok = await FilmWall.prepare(force: true);
  msg?.hideCurrentSnackBar();
  msg?.showSnackBar(SnackBar(
      content: Text(ok ? "C'est prêt : tu la verras à la prochaine ouverture." : "Pas assez d'affiches pour l'instant : réessaie plus tard.")));
}

// Beaucoup de couleurs : plusieurs nuances de chaque famille
const _accents = [
  0xFF8B5CF6, 0xFF7C3AED, 0xFFA78BFA, 0xFF6366F1, 0xFF4F46E5, 0xFF3B82F6, 0xFF2563EB, 0xFF60A5FA,
  0xFF0EA5E9, 0xFF38CFFF, 0xFF06B6D4, 0xFF22D3EE, 0xFF14B8A6, 0xFF2DD4BF, 0xFF10B981, 0xFF22C55E,
  0xFF4ADE80, 0xFF84CC16, 0xFFB6FF00, 0xFFEAB308, 0xFFFACC15, 0xFFF59E0B, 0xFFF97316, 0xFFFB923C,
  0xFFEF4444, 0xFFDC2626, 0xFFF87171, 0xFFE11D48, 0xFFEC4899, 0xFFF472B6, 0xFFDB2777, 0xFFD946EF,
  0xFFE879F9, 0xFFC084FC, 0xFFFF2BD6, 0xFFD4AF37, 0xFFB87333, 0xFFC0C0C0, 0xFF94A3B8, 0xFFE5E5E5,
];

const _bgKeys = ['bg', 'surface', 'surface2', 'panel', 'nav', 'card', 'card2', 'tile', 'tile2'];

/// Fonds simples (Nuit = celui d'origine) : toutes les nuances des panneaux suivent.
Look _withBackground(Look l, int i) {
  final cols = Map<String, int>.from(l.colors)..removeWhere((k, _) => _bgKeys.contains(k));
  var v = l.copyWith(colors: cols, bgType: 0);
  if (i == 0) return v;
  final b = appBackgrounds[i];
  final accent = l.c('primary');
  Color tint(Color c, double a) => b.tinted ? Color.alphaBlend(accent.withValues(alpha: a), c) : c;
  final bg = tint(b.bg, 0.07), sf = tint(b.surface, 0.09), sf2 = tint(b.surface2, 0.11);
  final m = {
    'bg': bg,
    'surface': sf,
    'surface2': sf2,
    'panel': Color.lerp(bg, sf, 0.55)!,
    'nav': Color.lerp(bg, sf, 0.25)!,
    'card': Color.lerp(sf, sf2, 0.4)!,
    'card2': Color.lerp(bg, sf, 0.6)!,
    'tile': Color.lerp(sf2, Colors.white, 0.07)!,
    'tile2': Color.lerp(sf, sf2, 0.6)!,
  };
  for (final e in m.entries) {
    v = v.withColor(e.key, e.value);
  }
  return v;
}

int _bgIndex(Look l) {
  if (!l.isSet('bg')) return 0;
  for (var i = 1; i < appBackgrounds.length; i++) {
    if (_withBackground(l, i).c('bg') == l.c('bg')) return i;
  }
  return -1;
}

class _Title extends StatelessWidget {
  final String text;
  const _Title(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
        child: Text(text.toUpperCase(),
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.5, color: C.muted)),
      );
}

class _Dot extends StatelessWidget {
  final Color color;
  final bool selected;
  const _Dot({required this.color, required this.selected});

  @override
  Widget build(BuildContext context) => Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: selected ? Colors.white : Colors.white24, width: selected ? 3 : 1),
        ),
        child: selected ? Icon(Icons.check_rounded, size: 20, color: C.on(color)) : null,
      );
}

class _Chips extends StatelessWidget {
  final List<String> labels;
  final int value;
  final ValueChanged<int> onTap;
  const _Chips({required this.labels, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (var i = 0; i < labels.length; i++)
            Focusable(
              radius: 22,
              focusScale: 1.05,
              onTap: () => onTap(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                color: i == value ? Colors.white : Colors.white.withValues(alpha: 0.06),
                child: Text(labels[i],
                    style: TextStyle(fontWeight: FontWeight.w700, color: i == value ? Colors.black : Colors.white, shadows: i == value ? const [] : null)),
              ),
            ),
        ],
      );
}

class _BgTile extends StatelessWidget {
  final int index;
  final bool selected;
  final VoidCallback onTap;
  const _BgTile({required this.index, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final b = appBackgrounds[index];
    Color tint(Color c, double a) => b.tinted ? Color.alphaBlend(C.accent.withValues(alpha: a), c) : c;
    return Focusable(
      radius: 14,
      focusScale: 1.06,
      onTap: onTap,
      child: Container(
        width: 96,
        padding: const EdgeInsets.fromLTRB(6, 9, 6, 8),
        decoration: BoxDecoration(
          color: selected ? Colors.white.withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.03),
          border: Border.all(color: selected ? C.accent : Colors.white10, width: 2),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 34,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: tint(b.bg, 0.07),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                children: [
                  Expanded(child: ColoredBox(color: tint(b.surface, 0.09))),
                  const SizedBox(width: 3),
                  Expanded(child: ColoredBox(color: tint(b.surface2, 0.11))),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(b.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: selected ? FontWeight.w800 : FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}

/// Petit aperçu d'un thème (fond, menu, affiches et leurs formes).
class _MiniPreview extends StatelessWidget {
  final Look look;
  const _MiniPreview({required this.look});

  @override
  Widget build(BuildContext context) {
    const w = 136.0, h = 76.0;
    final r = look.cardRadius / 3;
    final navW = look.navStyle == 3 ? 30.0 : (look.navStyle == 2 || look.navStyle == 1 ? 12.0 : 16.0);
    Widget card(Color a, Color b) => Container(
          width: 20 * look.posterScale,
          height: 30 * look.posterScale,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [a, b], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(r),
          ),
        );
    return Container(
      width: w,
      height: h,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: look.c('bg'),
        gradient: look.backgroundGradient,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        children: [
          Container(
            width: navW,
            color: look.c('nav'),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: i == 1 ? look.c('navSelected') : look.c('muted').withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    children: [
                      card(look.c('primary'), look.c('tertiary')),
                      SizedBox(width: look.cardGap / 5),
                      card(look.c('secondary'), look.c('primary')),
                      SizedBox(width: look.cardGap / 5),
                      card(look.c('card'), look.c('card2')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
