import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/my_videos.dart';
import 'my_videos_screen.dart';
import 'downloads_screen.dart';
import '../core/app_state.dart';
import '../core/downloads.dart';
import '../core/fluidity.dart';
import '../core/image_cache.dart';
import '../core/kid_time.dart';
import '../core/backup.dart';
import '../core/errors.dart';
import '../core/launcher.dart';
import '../core/look.dart';
import '../core/models.dart';
import '../core/native.dart';
import '../core/reminders.dart';
import '../core/subs_online.dart';
import '../core/sync.dart';
import '../core/theme.dart';
import '../core/tmdb.dart';
import '../core/updater.dart';
import '../player/tracks.dart';
import '../widgets/common.dart';
import '../widgets/list_menu.dart';
import '../widgets/look_panel.dart';
import '../widgets/panels.dart';
import '../widgets/pin_pad.dart';
import '../widgets/screensaver.dart';
import '../widgets/tv_text_field.dart';
import '../widgets/zones.dart';
import 'profiles_screen.dart';
import 'remote_screen.dart';
import 'shell.dart';
import 'speed_screen.dart';
import 'sync_screen.dart';
import 'teams_screen.dart';
import 'year_screen.dart';

/// Une case des réglages : une ou plusieurs rubriques.
class _Sec {
  final String id;
  final String title;
  final String hint;
  final IconData icon;

  /// (rubrique, titre de son groupe) ; sans titre pour la première.
  final List<(String, String)> parts;
  const _Sec(this.id, this.title, this.hint, this.icon, this.parts);
}

const _allSections = [
  _Sec('profil', 'Mon profil', 'Équipes, bilan de l’année, profils', Icons.person_rounded, [('profil', '')]),
  _Sec('appareils', 'Mes appareils', 'Synchro et télécommande', Icons.devices_rounded, [('synchro', ''), ('telechargements', ''), ('telecommande', ''), ('sauvegarde', 'Sauvegarde')]),
  _Sec('lecture', 'Lecture', 'Langues, sous-titres, épisode suivant', Icons.play_circle_rounded, [('lecture', '')]),
  _Sec('direct', 'Direct', 'Zapping, ordre des chaînes', Icons.live_tv_rounded, [('direct', '')]),
  _Sec('apparence', 'Apparence', 'Couleurs, intro, accueil', Icons.palette_rounded, [('apparence', ''), ('accueil', 'Écran d’accueil')]),
  _Sec('contenu', 'Contenu', 'Catégories, code parental, mes vidéos', Icons.category_rounded, [('contenu', ''), ('parental', 'Contrôle parental'), ('mesvideos', 'Mes vidéos')]),
  _Sec('abonnement', 'Abonnement', 'Compte, expiration, catalogue', Icons.account_circle_rounded, [('compte', '')]),
  _Sec('aide', 'Aide', 'Mise à jour, vitesse, erreurs', Icons.info_rounded, [('apropos', ''), ('perf', 'Performances')]),
];

String _two(int n) => n.toString().padLeft(2, '0');
String _date(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';

class SettingsScreen extends StatefulWidget {
  final bool showHeader;
  const SettingsScreen({super.key, this.showHeader = true});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  _Sec? open; // case ouverte (TV, tablette)
  _Sec? last;
  final _zones = GlobalKey<ZonesState>();
  final Map<String, FocusNode> _nodes = {};

  @override
  void initState() {
    super.initState();
    if (widget.showHeader) Shell.backHandler = _onBack; // (téléphone : page ouverte par-dessus, Retour la ferme)
  }

  @override
  void dispose() {
    if (Shell.backHandler == _onBack) Shell.backHandler = null;
    for (final n in _nodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  bool _onBack() {
    if (!mounted || open == null) return false;
    _show(null);
    return true;
  }

  void _show(_Sec? x) {
    setState(() {
      last = open;
      open = x;
    });
    _zones.currentState?.forget();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final n = x == null ? _nodes[last?.id] : null;
      n?.context != null ? n!.requestFocus() : _zones.currentState?.go(1);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!isWide(context)) {
      // Téléphone : la liste des rubriques, chacune ouvre sa page
      return SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
          children: [
            if (widget.showHeader)
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 4, 8, 12),
                child: Text('Réglages', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
              ),
            for (final x in _allSections)
              _SecTile(
                sec: x,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: Text(x.title), backgroundColor: C.scaffold),
                    body: _SectionBody(sec: x),
                  ),
                )),
              ),
          ],
        ),
      );
    }
    // TV, tablette : huit grandes cases, chacune s'ouvre à la place
    final x = open, side = pageSide(context);
    return Zones(
      key: _zones,
      onTop: Shell.toMenu,
      bars: [PageTitle(x?.title ?? 'Réglages', note: x == null ? '' : 'Retour : tous les réglages')],
      body: x != null
          ? _SectionBody(key: ValueKey(x.id), sec: x, wide: true)
          : LayoutBuilder(builder: (context, box) {
              final n = box.maxWidth >= 820 ? 4 : 3, lines = (_allSections.length / n).ceil();
              final h = ((box.maxHeight - 40 - 16 * (lines - 1)) / lines).clamp(142 * MediaQuery.textScalerOf(context).scale(1), 210.0);
              return GridView.builder(
                padding: EdgeInsets.fromLTRB(side, 16, side, 24),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: n, crossAxisSpacing: 16, mainAxisSpacing: 16, mainAxisExtent: h),
                itemCount: _allSections.length,
                itemBuilder: (_, i) {
                  final e = _allSections[i];
                  return _Box(key: ValueKey('reglage-${e.id}'), sec: e, node: _nodes.putIfAbsent(e.id, () => FocusNode(debugLabel: 'reglage-${e.id}')), autofocus: i == 0, onTap: () => _show(e));
                },
              );
            }),
    );
  }
}

/// Une grande case : blanche quand elle est choisie.
class _Box extends StatefulWidget {
  final _Sec sec;
  final FocusNode node;
  final bool autofocus;
  final VoidCallback onTap;
  const _Box({super.key, required this.sec, required this.node, required this.autofocus, required this.onTap});

  @override
  State<_Box> createState() => _BoxState();
}

class _BoxState extends State<_Box> {
  bool on = false;

  @override
  Widget build(BuildContext context) {
    final f = on && FocusManager.instance.highlightMode == FocusHighlightMode.traditional, fg = f ? C.buttonText : C.text;
    return Focusable(
      focusNode: widget.node,
      autofocus: widget.autofocus,
      radius: 20,
      focusScale: 1.03,
      onFocus: (v) => setState(() => on = v),
      onTap: widget.onTap,
      child: Container(
        color: f ? C.button : C.surface,
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(widget.sec.icon, size: 26, color: f ? C.buttonText : C.accent),
          const Spacer(),
          Text(widget.sec.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: fg, shadows: f ? const [] : null)),
          const SizedBox(height: 4),
          Text(widget.sec.hint, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.3, color: f ? C.buttonText.withValues(alpha: .65) : const Color(0xFFA7AEBB), shadows: f ? const [] : null)),
        ]),
      ),
    );
  }
}

class _SecTile extends StatelessWidget {
  final _Sec sec;
  final VoidCallback onTap;
  const _SecTile({required this.sec, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: _RowShell(
        onTap: onTap,
        builder: (focused) {
          final fg = focused ? Colors.black : Colors.white;
          return Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: focused ? Colors.black.withValues(alpha: 0.08) : C.accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(sec.icon, size: 21, color: focused ? Colors.black : C.accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sec.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 15)),
                    Text(sec.hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: focused ? Colors.black54 : C.muted, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: focused ? Colors.black45 : C.muted),
            ],
          );
        },
      ),
    );
  }
}

/// Ligne de réglage : surlignée en blanc à la télécommande (comme les panneaux du lecteur).
class _RowShell extends StatefulWidget {
  final Widget Function(bool focused) builder;
  final VoidCallback? onTap;
  final bool autofocus;
  const _RowShell({required this.builder, this.onTap, this.autofocus = false});

  @override
  State<_RowShell> createState() => _RowShellState();
}

class _RowShellState extends State<_RowShell> {
  bool focused = false;

  @override
  Widget build(BuildContext context) {
    final visible = focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      enabled: widget.onTap != null,
      onFocusChange: (f) {
        setState(() => focused = f);
        if (f) {
          Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 160));
        }
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          widget.onTap?.call();
          return null;
        }),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: visible ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: widget.builder(visible),
        ),
      ),
    );
  }
}

/// Une ligne : icône, titre, sous-titre, et à droite une valeur / un interrupteur / une flèche.
class _Row extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String value;
  final bool? toggle;
  final bool danger;
  final bool chevron, autofocus;
  final VoidCallback? onTap;
  const _Row({
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.value = '',
    this.toggle,
    this.danger = false,
    this.chevron = false,
    this.onTap,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled || toggle == null && value.isEmpty && !chevron ? 1 : 0.45,
      child: _RowShell(
        onTap: onTap,
        autofocus: autofocus,
        builder: (f) {
          final fg = f ? Colors.black : (danger ? C.danger : Colors.white);
          return Row(
            children: [
              Icon(icon, size: 22, color: f ? Colors.black87 : (danger ? C.danger : Colors.white70)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
                    if (subtitle.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(subtitle,
                            style: TextStyle(color: f ? Colors.black54 : C.muted, fontSize: 12.5, height: 1.3)),
                      ),
                  ],
                ),
              ),
              if (value.isNotEmpty) ...[
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: (MediaQuery.sizeOf(context).width * 0.36).clamp(80.0, 220.0)),
                  child: Text(value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          color: f ? Colors.black87 : C.accent2, fontSize: 14, fontWeight: FontWeight.w600)),
                ),
              ],
              if (toggle != null) ...[const SizedBox(width: 12), _Toggle(on: toggle!, focused: f)],
              if (chevron || value.isNotEmpty)
                Icon(Icons.chevron_right_rounded, color: f ? Colors.black45 : C.muted),
            ],
          );
        },
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  final bool on;
  final bool focused;
  const _Toggle({required this.on, required this.focused});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 46,
      height: 26,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: on ? C.accent : (focused ? Colors.black26 : Colors.white24),
        borderRadius: BorderRadius.circular(13),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        // Interrupteur « écrasé » : la pastille s'étire pendant qu'elle glisse puis reprend sa forme.
        child: TweenAnimationBuilder<double>(
          key: ValueKey(on),
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: Look.cur.animations ? 220 : 0),
          builder: (_, t, __) => Container(
            width: 20 + 9 * math.sin(math.pi * t),
            height: 20 - 2 * math.sin(math.pi * t),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final String title;
  const _Group(this.title);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 22, 14, 6),
        child: Text(title.toUpperCase(),
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.5, color: Color(0xFF8D8DA0))),
      );
}

/// Contenu d'une rubrique.
class _SectionBody extends StatelessWidget {
  final _Sec sec;
  final bool wide;
  const _SectionBody({super.key, required this.sec, this.wide = false});

  Future<void> _pick<T>(BuildContext context, String title, List<MapEntry<T, String>> options, T current,
      ValueChanged<T> onPick,
      {String subtitle = ''}) {
    return showPanel(context, title: title, subtitle: subtitle, sections: [
      PanelSection('', [
        for (final o in options) PanelOption(label: o.value, selected: o.key == current, onTap: () => onPick(o.key)),
      ]),
    ]);
  }

  String _label<T>(List<MapEntry<T, String>> options, T v) =>
      options.firstWhere((o) => o.key == v, orElse: () => options.first).value;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.I, MyVideos.I]),
      builder: (context, _) {
        final rows = [
          for (final (id, title) in sec.parts)
            if (id != 'telecommande' || !Native.isTv) ...[if (title.isNotEmpty) _Group(title), ..._rows(context, AppState.I, id)],
        ];
        return Appear(dy: 10, durationMs: 240, child: ListView(
          padding: EdgeInsets.fromLTRB(wide ? pageSide(context) - 14 : 8, 8, wide ? 40 : 8, 40),
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
            ),
          ],
        ));
      },
    );
  }

  List<Widget> _rows(BuildContext context, AppState s, String id) {
    switch (id) {
      case 'profil':
        return [
          _RowShell(
            onTap: () {
              Navigator.of(context).popUntil((r) => r.isFirst);
              s.askProfile();
            },
            builder: (f) => Row(
              children: [
                ProfileAvatar(profile: s.profile, size: 44),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.profile.name,
                          style: TextStyle(color: f ? Colors.black : Colors.white, shadows: f ? const [] : null, fontSize: 18, fontWeight: FontWeight.w800)),
                      Text(
                          s.profile.kids
                              ? 'Profil enfant · appuie pour changer de profil'
                              : '${s.profiles.length} profil${s.profiles.length > 1 ? 's' : ''} sur cet appareil · appuie pour changer',
                          style: TextStyle(color: f ? Colors.black54 : C.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                Icon(Icons.swap_horiz_rounded, color: f ? Colors.black54 : C.muted),
              ],
            ),
          ),
          _Row(
            icon: Icons.auto_graph_rounded,
            title: 'Ton année ${yearToTell()}',
            subtitle: 'Tes heures, tes films, tes séries et tes records',
            chevron: true,
            onTap: () => openYear(context),
          ),
          _Row(
            icon: Icons.sports_soccer_rounded,
            title: 'Mes équipes',
            subtitle: 'Les clubs, sélections et sportifs à suivre',
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TeamsScreen())),
          ),
          _Row(
            icon: Icons.manage_accounts_rounded,
            title: 'Ajouter ou modifier des profils',
            subtitle: 'Nom, couleur, profil enfant. Chaque profil a sa liste et son historique.',
            chevron: true,
            onTap: () async {
              if (!await parentOnly(context, 'Pour gérer les profils')) return;
              if (!context.mounted) return;
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfilesScreen(startInEdit: true)));
            },
          ),
        ];

      case 'compte':
        final a = s.current;
        final st = s.status;
        final hours = [for (var h = -1; h <= 6; h++) MapEntry(h, h < 0 ? 'Jamais' : 'Chaque nuit à $h h')];
        return [
          _Row(
            icon: Icons.dns_rounded,
            title: a?.name ?? 'Compte',
            subtitle: '${a?.username ?? ''}\n${a?.server ?? ''}',
          ),
          if (st != null) ...[
            _Row(
              icon: Icons.event_available_rounded,
              title: st.expires != null ? 'Expire le ${_date(st.expires!)}' : "Pas de date d'expiration",
              subtitle: st.expires == null
                  ? 'Abonnement ${st.status.isEmpty ? 'actif' : st.status}'
                  : 'Il reste ${st.expires!.difference(DateTime.now()).inDays.clamp(0, 99999)} jours · statut : ${st.status.isEmpty ? '?' : st.status}',
            ),
            _Row(
              icon: Icons.devices_rounded,
              title: 'Écrans connectés : ${st.activeConnections} / ${st.maxConnections}',
              subtitle: 'Nombre de lectures en même temps autorisées par ton abonnement',
            ),
          ],
          const _Group('Catalogue'),
          _Row(
            icon: Icons.refresh_rounded,
            title: s.refreshing || s.loading ? 'Mise à jour en cours…' : 'Recharger maintenant',
            subtitle: s.lastRefresh == null
                ? 'Chaînes, films et séries'
                : 'Dernière mise à jour à ${_two(s.lastRefresh!.hour)}:${_two(s.lastRefresh!.minute)}',
            onTap: s.refreshing || s.loading
                ? null
                : () {
                    s.loadCatalog();
                  },
          ),
          _Row(
            icon: Icons.schedule_rounded,
            title: 'Recharge automatique',
            subtitle: "Pour voir les nouveautés sans rien faire (si l'appli est ouverte, sinon au lancement suivant)",
            value: _label(hours, s.refreshHour),
            onTap: () => _pick(context, 'Recharge automatique', hours, s.refreshHour, (v) async {
              await s.setOpt('refreshHour', v);
              s.rescheduleRefresh?.call();
            }),
          ),
          const _Group('Compte'),
          _Row(
            icon: Icons.logout_rounded,
            title: 'Changer de compte / se déconnecter',
            subtitle: 'Tes profils et ta progression restent enregistrés',
            danger: true,
            onTap: () async {
              if (await parentOnly(context, 'Pour changer de compte')) s.logout();
            },
          ),
        ];

      case 'lecture':
        final steps = [for (final v in [5, 10, 15, 30]) MapEntry(v, '$v secondes')];
        final delays = [for (final v in [5, 10, 15, 20, 30]) MapEntry(v, '$v secondes')];
        const skips = [
          MapEntry(0, 'Bouton « Passer »'),
          MapEntry(1, 'Automatique'),
          MapEntry(2, 'Désactivé'),
        ];
        const langs = [
          MapEntry('', 'Automatique'),
          MapEntry('fr', 'Français'),
          MapEntry('en', 'Anglais'),
          MapEntry('es', 'Espagnol'),
          MapEntry('pt', 'Portugais'),
          MapEntry('it', 'Italien'),
          MapEntry('de', 'Allemand'),
          MapEntry('ar', 'Arabe'),
        ];
        final subLangs = [const MapEntry('', 'Désactivés'), ...langs.skip(1)];
        const fits = [
          MapEntry(0, 'Original'),
          MapEntry(1, 'Remplir (zoom)'),
          MapEntry(2, "Étirer à l'écran"),
          MapEntry(3, 'Forcer 16:9'),
          MapEntry(4, 'Forcer 4:3'),
        ];
        const buffers = [
          MapEntry(32, '32 Mo (petite box)'),
          MapEntry(64, '64 Mo (recommandé)'),
          MapEntry(128, '128 Mo'),
          MapEntry(256, '256 Mo (box puissante)'),
        ];
        final audioNow = s.audioTitle.isNotEmpty ? s.audioTitle : (langName(s.audioLang).isEmpty ? 'Automatique' : langName(s.audioLang));
        final uaName = userAgentPresets.entries
            .firstWhere((e) => e.value == s.userAgent, orElse: () => const MapEntry('Personnalisé', ''))
            .key;
        return [
          const _Group('Séries'),
          _Row(
            icon: Icons.skip_next_rounded,
            title: "Lecture automatique de l'épisode suivant",
            subtitle: 'Un compte à rebours apparaît pendant le générique de fin',
            toggle: s.autoNext,
            onTap: () => s.setOpt('autoNext', !s.autoNext),
          ),
          _Row(
            icon: Icons.subtitles_outlined,
            title: 'Sous-titres en ligne',
            subtitle: 'Clé gratuite : crée un compte sur opensubtitles.com, puis « API consumers » et « New consumer »',
            value: SubsOnline.key.isEmpty ? 'Aucune clé' : 'Clé ajoutée',
            onTap: () async {
              final k = await askText(context, title: 'Clé OpenSubtitles', initial: SubsOnline.key, helper: 'Plus simple depuis le téléphone, avec la télécommande UTOPIA', max: 80);
              if (k != null) await s.setOpt('subsKey', k);
            },
          ),
          _Row(
            icon: Icons.weekend_outlined,
            title: '« Tu regardes toujours ? »',
            subtitle: 'Pour les séries seulement, après 8 épisodes et 5 heures sans toucher à rien',
            toggle: s.stillThere,
            onTap: () => s.setOpt('stillThere', !s.stillThere),
          ),
          _Row(
            icon: Icons.timer_outlined,
            title: 'Délai avant l\'épisode suivant',
            value: _label(delays, s.autoNextDelay),
            onTap: s.autoNext ? () => _pick(context, 'Délai', delays, s.autoNextDelay, (v) => s.setOpt('autoNextDelay', v)) : null,
          ),
          _Row(
            icon: Icons.fast_forward_rounded,
            title: "Passer l'intro et le récap",
            subtitle: 'Timings de la base communautaire TheIntroDB, sinon appris quand tu passes l\'intro toi-même',
            value: _label(skips, s.skipMode),
            onTap: () => _pick(context, "Passer l'intro", skips, s.skipMode, (v) => s.setOpt('skipMode', v)),
          ),
          const _Group('Commandes'),
          _Row(
            icon: Icons.forward_10_rounded,
            title: 'Avance / retour rapide',
            subtitle: 'Flèches gauche/droite et double appui',
            value: _label(steps, s.seekStep),
            onTap: () => _pick(context, 'Avance / retour rapide', steps, s.seekStep, (v) => s.setOpt('seekStep', v)),
          ),
          _Row(
            icon: Icons.photo_size_select_large_rounded,
            title: "Aperçu en image quand tu avances",
            subtitle: "Montre l'endroit visé au-dessus de la barre",
            toggle: s.seekThumbs,
            onTap: () => s.setOpt('seekThumbs', !s.seekThumbs),
          ),
          _Row(
            icon: Icons.aspect_ratio_rounded,
            title: "Format d'image par défaut",
            value: _label(fits, s.fitMode.clamp(0, 4)),
            onTap: () => _pick(context, "Format d'image", fits, s.fitMode.clamp(0, 4), (v) async {
              await s.setFitMode(v);
              s.touch();
            }),
          ),
          const _Group('Langues'),
          _Row(
            icon: Icons.record_voice_over_rounded,
            title: 'Langue audio préférée',
            subtitle: 'Choisie automatiquement quand le film en propose plusieurs',
            value: audioNow,
            onTap: () => _pick(context, 'Langue audio', langs, s.audioTitle.isNotEmpty ? '' : s.audioLang,
                (v) => s.setAudioPref(v, '')),
          ),
          _Row(
            icon: Icons.subtitles_rounded,
            title: 'Sous-titres par défaut',
            value: _label(subLangs, s.subtitleLang),
            onTap: () => _pick(context, 'Sous-titres', subLangs, s.subtitleLang, s.setSubtitlePref),
          ),
          _Row(
            icon: Icons.format_size_rounded,
            title: 'Taille des sous-titres',
            value: _label(AppState.subSizes, s.subSize),
            onTap: () => _pick(context, 'Taille des sous-titres', AppState.subSizes, s.subSize, (v) => s.setOpt('subSize', v)),
          ),
          _Row(
            icon: Icons.rectangle_rounded,
            title: 'Fond noir derrière les sous-titres',
            subtitle: 'Plus lisible sur les images claires',
            toggle: s.subBackground,
            onTap: () => s.setOpt('subBackground', !s.subBackground),
          ),
          const _Group('Son'),
          _Row(
            icon: Icons.record_voice_over_rounded,
            title: 'Voix et bruitages',
            subtitle: "Remonte les voix et retient les explosions. Aussi dans le lecteur, menu Audio",
            value: _label(AppState.voiceModes, s.voiceMode),
            onTap: () => _pick(context, 'Voix et bruitages', AppState.voiceModes, s.voiceMode, (v) => s.setOpt('voice', v)),
          ),
          const _Group('Technique'),
          _Row(
            icon: Icons.developer_board_rounded,
            title: 'Décodage matériel',
            subtitle: "Plus fluide. Désactive-le si l'image est verte, noire ou saccadée",
            toggle: s.hwDecode,
            onTap: () => s.setHwDecode(!s.hwDecode),
          ),
          _Row(
            icon: Icons.memory_rounded,
            title: 'Mémoire tampon',
            subtitle: 'Plus = moins de coupures, mais plus de mémoire utilisée',
            value: _label(buffers, s.bufferMb),
            onTap: () => _pick(context, 'Mémoire tampon', buffers, s.bufferMb, s.setBufferMb),
          ),
          _Row(
            icon: Icons.stream_rounded,
            title: 'Format des chaînes en direct',
            subtitle: 'HLS est parfois plus stable, MPEG-TS zappe plus vite',
            value: s.preferHls ? 'HLS (.m3u8)' : 'MPEG-TS (.ts)',
            onTap: () => _pick(context, 'Format des chaînes', const [MapEntry(false, 'MPEG-TS (.ts)'), MapEntry(true, 'HLS (.m3u8)')],
                s.preferHls, s.setPreferHls),
          ),
          _Row(
            icon: Icons.badge_rounded,
            title: 'Identité du lecteur (User-Agent)',
            subtitle: "À changer seulement si ton serveur bloque l'appli",
            value: uaName,
            onTap: () => _pick(context, 'User-Agent', [for (final e in userAgentPresets.entries) MapEntry(e.value, e.key)],
                s.userAgent, s.setUserAgent),
          ),
        ];

      case 'direct':
        const sorts = [MapEntry(0, 'Numéro du serveur'), MapEntry(1, 'Ordre alphabétique')];
        return [
          _Row(
            icon: Icons.swap_vert_rounded,
            title: 'Zapper avec haut / bas',
            subtitle: 'Pendant une chaîne : un bandeau montre la chaîne et le programme, elle se lance quand tu t\'arrêtes',
            toggle: s.zapping,
            onTap: () => s.setOpt('zapping', !s.zapping),
          ),
          _Row(
            icon: Icons.import_export_rounded,
            title: 'Inverser le sens du zapping',
            subtitle: s.zapInvert ? 'Haut = chaîne suivante' : 'Haut = chaîne précédente',
            toggle: s.zapInvert,
            onTap: s.zapping ? () => s.setOpt('zapInvert', !s.zapInvert) : null,
          ),
          _Row(
            icon: Icons.published_with_changes_rounded,
            title: 'Chaîne de secours',
            subtitle: 'Une chaîne ne répond pas : son autre version (HD, FHD…) prend le relais',
            toggle: s.spareChannel,
            onTap: () => s.setOpt('spareChannel', !s.spareChannel),
          ),
          _Row(
            icon: Icons.notifications_active_outlined,
            title: 'Mes rappels',
            subtitle: 'Se posent depuis le Guide TV ou les Matchs du jour',
            chevron: true,
            onTap: () async {
              await Reminders.I.load();
              if (!context.mounted) return;
              final l = Reminders.I.list;
              if (l.isEmpty) return showToast(context, 'Aucun rappel posé', icon: Icons.notifications_none_rounded);
              showPanel(context, title: 'Mes rappels', subtitle: 'Appuie sur un rappel pour l’enlever', sections: [
                PanelSection('', [
                  for (final r in l)
                    PanelOption(label: r.title, sublabel: '${r.channelName} · ${Reminders.when(r.start)}', icon: Icons.notifications_active_outlined, onTap: () => Reminders.I.remove(r)),
                ]),
              ]);
            },
          ),
          _Row(
            icon: Icons.sort_rounded,
            title: 'Ordre des chaînes',
            value: _label(sorts, s.channelSort),
            onTap: () => _pick(context, 'Ordre des chaînes', sorts, s.channelSort, (v) => s.setOpt('channelSort', v, refilter: true)),
          ),
          _Row(
            icon: Icons.history_rounded,
            title: 'Effacer les chaînes récentes',
            subtitle: '${s.recentChannels.length} chaîne${s.recentChannels.length > 1 ? 's' : ''} dans l\'historique',
            danger: true,
            onTap: s.recentChannels.isEmpty
                ? null
                : () {
                    s.clearRecentChannels();
                    showToast(context, 'Chaînes récentes effacées');
                  },
          ),
        ];

      case 'synchro':
        return [
          ListenableBuilder(
            listenable: Sync.I,
            builder: (_, __) => _Row(
              icon: Icons.sync_rounded,
              title: 'Synchroniser mes appareils',
              subtitle: Sync.I.on ? 'Activée. Même progression et mêmes listes partout.' : 'Reprends sur ton téléphone ce que tu as commencé sur la TV',
              chevron: true,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SyncScreen())),
            ),
          ),
        ];

      case 'telechargements':
        return [
          if (Downloads.supported)
            _Row(
              icon: Icons.download_rounded,
              title: 'Téléchargements',
              subtitle: 'Tes films et épisodes à regarder sans internet',
              chevron: true,
              onTap: () => openDownloads(context),
            ),
        ];

      case 'telecommande':
        return [
          _Row(
            icon: Icons.settings_remote_rounded,
            title: 'Ouvrir la télécommande',
            subtitle: 'Flèches, OK, retour, son, et le clavier du téléphone pour écrire sur la TV',
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RemoteScreen())),
          ),
        ];

      case 'accueil':
        const rails = [
          MapEntry('continue', 'Continuer à regarder'),
          MapEntry('top10', 'Top 10 de la semaine'),
          MapEntry('foryou', 'Recommandé pour toi'),
          MapEntry('teams', 'Les matchs de mes équipes'),
          MapEntry('newepisodes', 'Nouveaux épisodes'),
          MapEntry('mychannels', 'Mes chaînes (favoris)'),
          MapEntry('recents', 'Chaînes récentes'),
          MapEntry('mylist', 'Ma liste'),
          MapEntry('newmovies', 'Films ajoutés récemment'),
          MapEntry('newseries', 'Séries mises à jour'),
          MapEntry('games', 'À plusieurs (quiz, on regarde quoi)'),
          MapEntry('platforms', 'Par plateforme (Netflix, Disney+…)'),
          MapEntry('categories', 'Lignes par genre (action, comédies…)'),
          MapEntry('anime', 'Animés'),
        ];
        final hidden = s.hiddenRails;
        const tq = [MapEntry(0, 'Auto (720p)'), MapEntry(1, '480p'), MapEntry(2, '720p'), MapEntry(3, '1080p')];
        return [
          const _Group('Lignes affichées'),
          for (final r in rails)
            _Row(
              icon: Icons.view_day_rounded,
              title: r.value,
              subtitle: r.key == 'top10' && !Tmdb.available ? 'Nécessite une clé TMDB (voir À propos)' : '',
              toggle: !hidden.contains(r.key),
              onTap: () => s.setRailHidden(r.key, !hidden.contains(r.key)),
            ),
          if (Native.isTv)
            _Row(
              icon: Icons.photo_size_select_actual_outlined,
              title: 'Écran de veille',
              subtitle: 'Les images de tes films et l’heure, quand on ne touche à rien',
              value: const {0: 'Jamais', 2: '2 min', 5: '5 min', 10: '10 min', 20: '20 min'}[IdleWatch.delay] ?? '${IdleWatch.delay} min',
              onTap: () => _pick(context, 'Écran de veille', const [MapEntry(0, 'Jamais'), MapEntry(2, 'Après 2 minutes'), MapEntry(5, 'Après 5 minutes'), MapEntry(10, 'Après 10 minutes'), MapEntry(20, 'Après 20 minutes')], IdleWatch.delay, (v) => s.setOpt('veille', v)),
            ),
          const _Group('Alertes'),
          _Row(
            icon: Icons.notifications_active_outlined,
            title: 'Nouveaux épisodes',
            subtitle: Native.canNotify ? 'Une notification le jour où un épisode de tes séries sort' : 'Un message à l’ouverture quand tes séries ont un nouvel épisode',
            toggle: s.episodeAlerts,
            onTap: () => s.setOpt('episodeAlerts', !s.episodeAlerts),
          ),
          const _Group('Animations'),
          _Row(
            icon: Icons.animation_rounded,
            title: "Image animée en haut de l'accueil",
            subtitle: s.lite ? 'Désactivée en mode léger (Performances)' : "Léger zoom lent sur l'image du titre sélectionné",
            toggle: s.animations,
            onTap: s.lite ? null : () => s.setOpt('animations', !s.animations),
          ),
          _Row(
            icon: Icons.movie_filter_rounded,
            title: 'Bandes-annonces automatiques',
            subtitle: "Sur la fiche d'un film ou d'une série, après 3 secondes",
            toggle: s.trailers,
            onTap: () => s.setOpt('trailers', !s.trailers),
          ),
          _Row(
            icon: Icons.volume_up_rounded,
            title: 'Son des bandes-annonces',
            subtitle: 'Désactivé conseillé : tu peux toujours l\'activer avec le bouton 🔊',
            toggle: s.trailerSound,
            onTap: s.trailers ? () => s.setOpt('trailerSound', !s.trailerSound) : null,
          ),
          _Row(
            icon: Icons.high_quality_rounded,
            title: 'Qualité des bandes-annonces',
            subtitle: 'Baisse-la si la bande-annonce saccade',
            value: _label(tq, s.trailerQuality),
            onTap: () => _pick(context, 'Qualité des bandes-annonces', tq, s.trailerQuality, (v) => s.setOpt('trailerQuality', v)),
          ),
        ];

      case 'apparence':
        return [
          ...lookPickers(context, autofocus: false),
          const _Group('Fêtes'),
          _Row(
            icon: Icons.celebration_outlined,
            title: 'Thèmes de fête automatiques',
            subtitle: 'Noël, Saint-Valentin, Pâques, été et Halloween, le jour même. Ton apparence revient toute seule après.',
            toggle: s.seasonThemes,
            onTap: () async {
              await s.setOpt('seasonThemes', !s.seasonThemes);
              s.checkSeason();
            },
          ),
          if (Native.canSwitchIcon) ...[const _Group("Icône de l'appli"), const _IconChooser()],
        ];

      case 'contenu':
        final hc = s.hiddenCats;
        int count(String t) => hc.where((k) => k.startsWith('$t:')).length;
        String hint(String t) => count(t) == 0 ? 'Aucune masquée' : '${count(t)} masquée${count(t) > 1 ? 's' : ''}';
        return [
          const _Group('Catégories masquées'),
          _Row(
            icon: Icons.live_tv_rounded,
            title: 'Catégories de chaînes',
            value: hint('live'),
            onTap: () => _openCats(context, 'live', 'Catégories de chaînes'),
          ),
          _Row(
            icon: Icons.movie_rounded,
            title: 'Catégories de films',
            value: hint('vod'),
            onTap: () => _openCats(context, 'vod', 'Catégories de films'),
          ),
          _Row(
            icon: Icons.video_library_rounded,
            title: 'Catégories de séries',
            value: hint('series'),
            onTap: () => _openCats(context, 'series', 'Catégories de séries'),
          ),
          const _Group('Contenus sensibles'),
          _Row(
            icon: Icons.no_adult_content_rounded,
            title: 'Masquer les contenus adultes',
            subtitle: s.profile.kids ? 'Toujours actif sur un profil enfant' : 'Catégories « XXX », « Adultes », « +18 »…',
            toggle: s.hideAdult || s.profile.kids,
            onTap: s.profile.kids
                ? null
                : () async {
                    if (s.hideAdult && !await checkPin(context, reason: 'Pour afficher les contenus adultes')) return;
                    s.setHideAdult(!s.hideAdult);
                  },
          ),
          const _Group('Recherche'),
          _Row(
            icon: Icons.manage_search_rounded,
            title: "Effacer l'historique de recherche",
            subtitle: '${s.searchHistory.length} recherche${s.searchHistory.length > 1 ? 's' : ''}',
            danger: true,
            onTap: s.searchHistory.isEmpty ? null : s.clearSearchHistory,
          ),
        ];

      case 'parental':
        final has = s.pin.isNotEmpty;
        return [
          _Row(
            icon: has ? Icons.lock_rounded : Icons.lock_open_rounded,
            title: has ? 'Code PIN activé' : 'Aucun code PIN',
            subtitle: 'Le code est demandé pour afficher les contenus adultes, quitter un profil enfant '
                'et gérer les profils depuis un profil enfant.',
          ),
          _Row(
            icon: Icons.pin_rounded,
            title: has ? 'Changer le code' : 'Créer un code à 4 chiffres',
            chevron: true,
            onTap: () async {
              if (has && !await checkPin(context, reason: 'Code actuel')) return;
              if (!context.mounted) return;
              final a = await askPin(context, title: 'Nouveau code');
              if (a == null || !context.mounted) return;
              final b = await askPin(context, title: 'Confirme le code');
              if (b == null || !context.mounted) return;
              if (a != b) {
                showToast(context, 'Les deux codes sont différents', icon: Icons.error_outline_rounded);
                return;
              }
              await s.setOpt('pin', a);
              if (context.mounted) showToast(context, 'Code PIN enregistré');
            },
          ),
          if (has)
            _Row(
              icon: Icons.no_encryption_rounded,
              title: 'Supprimer le code',
              danger: true,
              onTap: () async {
                if (!await checkPin(context, reason: 'Pour supprimer le code')) return;
                await s.setOpt('pin', '');
                if (context.mounted) showToast(context, 'Code PIN supprimé');
              },
            ),
          const _Group('Temps d’écran des enfants'),
          if (!s.profiles.any((p) => p.kids))
            const _Row(icon: Icons.child_care_rounded, title: 'Aucun profil enfant', subtitle: 'Crée-en un dans Profil > Ajouter ou modifier des profils'),
          for (final p in s.profiles.where((p) => p.kids)) ...[
            _Row(
              icon: Icons.hourglass_bottom_rounded,
              title: '${p.name} : par jour',
              subtitle: has ? 'Un adulte peut accorder 15 minutes de plus avec le code' : 'Crée un code PIN pour que l’enfant ne puisse pas changer la limite',
              value: KidTime.limits[KidTime.limit(p.id)] ?? '',
              onTap: () async {
                if (!await parentOnly(context, 'Pour changer le temps d’écran') || !context.mounted) return;
                _pick(context, 'Temps par jour pour ${p.name}', KidTime.limits.entries.toList(), KidTime.limit(p.id), (v) => s.setOpt('kidLimit#${p.id}', v));
              },
            ),
            _Row(
              icon: Icons.nightlight_outlined,
              title: '${p.name} : heure limite le soir',
              subtitle: 'Plus rien ne se lance ensuite, jusqu’à 6 h du matin',
              value: KidTime.nights[KidTime.night(p.id)] ?? '',
              onTap: () async {
                if (!await parentOnly(context, 'Pour changer l’heure limite') || !context.mounted) return;
                _pick(context, 'Heure limite pour ${p.name}', KidTime.nights.entries.toList(), KidTime.night(p.id), (v) => s.setOpt('kidNight#${p.id}', v));
              },
            ),
          ],
        ];

      case 'mesvideos':
        final mv = MyVideos.I;
        return [
          _Row(
            icon: Icons.video_library_rounded,
            title: 'Ouvrir Mes vidéos',
            subtitle: mv.configured ? '${mv.list.length} vidéo(s) dans ton dossier' : 'Pas encore de dossier',
            chevron: true,
            onTap: () => MyVideosScreen.open(context),
          ),
          _Row(
            icon: Icons.add_to_drive_rounded,
            title: 'Dossier Google Drive',
            subtitle: mv.configured
                ? (mv.folderId == MyVideos.defaultFolder ? 'Ton dossier « Films »' : 'Autre dossier choisi sur cet appareil')
                : 'Colle le lien d\'un dossier partagé (« Tous les utilisateurs disposant du lien »)',
            value: mv.configured ? 'Changer' : 'Ajouter',
            onTap: () => askMyVideosFolder(context),
          ),
        ];

      case 'sauvegarde':
        final last = DateTime.tryParse(s.optStr('backupLast', ''));
        return [
          _Row(
            icon: Icons.info_outline_rounded,
            title: 'Facultatif',
            subtitle: Backup.supported
                ? 'Garde dans un fichier tes profils, ta progression, tes listes, tes réglages et tes comptes. '
                    'Le fichier reste sur l\'appareil même si tu désinstalles l\'appli '
                    '(Android : Téléchargements/UTOPIA · iPhone : app Fichiers › UTOPIA).'
                : "La sauvegarde n'est pas disponible sur cet appareil.",
          ),
          _Row(
            icon: Icons.backup_rounded,
            title: 'Activer la sauvegarde sur cet appareil',
            toggle: s.backupEnabled,
            onTap: Backup.supported ? () => s.setOpt('backup', !s.backupEnabled) : null,
          ),
          if (s.backupEnabled) ...[
            _Row(
              icon: Icons.save_alt_rounded,
              title: 'Sauvegarder maintenant',
              subtitle: last == null ? 'Aucune sauvegarde pour le moment' : 'Dernière : ${_date(last)} à ${_two(last.hour)}:${_two(last.minute)}',
              onTap: () async {
                final where = await withLoading(context, Backup.save());
                if (where != null && context.mounted) showToast(context, 'Sauvegardé dans $where');
              },
            ),
            _Row(
              icon: Icons.nightlight_round,
              title: 'Sauvegarde automatique chaque nuit',
              toggle: s.backupAuto,
              onTap: () => s.setOpt('backupAuto', !s.backupAuto),
            ),
          ],
          _Row(
            icon: Icons.restore_rounded,
            title: 'Restaurer une sauvegarde',
            subtitle: "Remplace les données de l'appli par celles du fichier",
            onTap: Backup.supported
                ? () async {
                    if (await parentOnly(context, 'Pour restaurer une sauvegarde') && context.mounted) _restore(context);
                  }
                : null,
          ),
        ];

      case 'perf':
        final auto = 'Automatique (${s.lowEndDevice ? 'peu de mémoire : animations légères' : s.opt('perfSlow', false) ? 'saccades mesurées : animations légères' : 'animations complètes'})';
        final modes = [MapEntry(0, auto), const MapEntry(1, 'Léger — fluidité maximale'), const MapEntry(2, 'Qualité maximale')];
        return [
          _Row(
            icon: Icons.speed_rounded,
            title: 'Mode de fonctionnement',
            subtitle: 'Automatique : UTOPIA mesure la fluidité et allège les animations si ton appareil a du mal.',
            value: _label(modes, s.perfMode),
            onTap: () => _pick(context, 'Mode', modes, s.perfMode, (v) async {
              await s.setOpt('perfSlow', false); // on repart d'une mesure neuve
              Fluidity.reset(all: true);
              await s.setOpt('perf', v);
              rebuildEverything();
            }),
          ),
          _Row(
            icon: Icons.network_check_rounded,
            title: 'Test de connexion',
            subtitle: 'Dit si un problème vient de ton Wi-Fi, du serveur ou de la chaîne',
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SpeedScreen())),
          ),
          _Row(
            icon: Icons.monitor_heart_rounded,
            title: "Afficher le compteur d'images",
            subtitle: 'Deux courbes en haut de l\'écran : vertes = fluide, rouges = saccades. Pour vérifier la fluidité.',
            toggle: s.perfOverlay,
            onTap: () async {
              await s.setOpt('perfOverlay', !s.perfOverlay);
              rebuildEverything();
            },
          ),
          const _Group('Stockage'),
          _Row(
            icon: Icons.image_rounded,
            title: 'Vider le cache des images',
            subtitle: 'Libère de la place ; les affiches seront retéléchargées',
            onTap: () async {
              PaintingBinding.instance.imageCache.clear();
              await Posters.empty();
              if (context.mounted) showToast(context, 'Cache des images vidé');
            },
          ),
          _Row(
            icon: Icons.cloud_download_rounded,
            title: 'Retélécharger tout le catalogue',
            subtitle: 'Si des chaînes ou des films semblent manquer',
            onTap: s.refreshing || s.loading
                ? null
                : () {
                    s.loadCatalog(force: true);
                    showToast(context, 'Téléchargement du catalogue…', icon: Icons.cloud_download_rounded);
                  },
          ),
        ];

      default: // à propos
        return [
          _Row(
            icon: Icons.info_rounded,
            title: 'UTOPIA 1.0.$kBuild',
            subtitle: 'Lecteur IPTV Xtream Codes. Aucun contenu fourni : tu utilises ton propre abonnement.',
          ),
          if (Updater.supported) ...[
            _Row(
              icon: Icons.system_update_rounded,
              title: 'Rechercher une mise à jour',
              chevron: true,
              onTap: () async {
                final info = await withLoading(context, Updater.check());
                if (!context.mounted) return;
                if (info == null) {
                  showToast(context, 'Tu as déjà la dernière version');
                } else {
                  await Updater.offer(context, info);
                }
              },
            ),
            _Row(
              icon: Icons.update_rounded,
              title: 'Proposer les mises à jour au lancement',
              toggle: s.autoUpdate,
              onTap: () => s.setOpt('autoUpdate', !s.autoUpdate),
            ),
          ],
          _Row(
            icon: Icons.bug_report_rounded,
            title: 'Journal des erreurs',
            subtitle: ErrorLog.entries.isEmpty ? 'Aucune erreur enregistrée' : '${ErrorLog.entries.length} erreur(s) — à envoyer si quelque chose plante',
            chevron: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _ErrorLogPage())),
          ),
          _Row(
            icon: Icons.key_rounded,
            title: 'Clé TMDB (avancé)',
            subtitle: Tmdb.available
                ? 'Top 10 et bandes-annonces activés'
                : 'Facultatif : active le Top 10 et plus de bandes-annonces',
            value: s.tmdbKeyCustom.isEmpty ? (Tmdb.builtIn ? 'Intégrée' : 'Aucune') : 'Personnelle',
            onTap: () => _editTmdbKey(context),
          ),
          const _Row(
            icon: Icons.favorite_rounded,
            title: 'Crédits',
            subtitle: "Ce produit utilise l'API TMDB mais n'est ni approuvé ni certifié par TMDB. "
                'Timings des intros : TheIntroDB (communauté). Police : Inter.',
          ),
        ];
    }
  }

  Future<void> _openCats(BuildContext context, String type, String title) async {
    if (!await parentOnly(context, 'Pour changer les catégories masquées') || !context.mounted) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => _HiddenCatsPage(type: type, title: title)));
  }

  Future<void> _restore(BuildContext context) async {
    try {
      var found = await withLoading<(DateTime?, Map<String, dynamic>)?>(context, Backup.find());
      if (found == null && context.mounted) {
        found = await withLoading<(DateTime?, Map<String, dynamic>)?>(context, Backup.find(pick: true));
      }
      if (!context.mounted) return;
      if (found == null) {
        showToast(context, 'Aucune sauvegarde trouvée', icon: Icons.search_off_rounded);
        return;
      }
      final (date, prefs) = found;
      var ok = false;
      await showPanel(context,
          title: 'Restaurer la sauvegarde ?',
          subtitle: date == null ? '' : 'Du ${_date(date)} à ${_two(date.hour)}:${_two(date.minute)}',
          sections: [
            PanelSection('', [
              PanelOption(label: 'Oui, restaurer', icon: Icons.restore_rounded, onTap: () => ok = true),
              PanelOption(label: 'Annuler', icon: Icons.close_rounded, onTap: () {}),
            ]),
          ]);
      if (!ok || !context.mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      await Backup.restore(prefs);
      AppState.I.loadCatalog();
    } catch (e) {
      if (context.mounted) showToast(context, 'Restauration impossible : $e', icon: Icons.error_outline_rounded);
    }
  }

  Future<void> _editTmdbKey(BuildContext context) async {
    final c = TextEditingController(text: AppState.I.tmdbKeyCustom);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true, // petit téléphone couché, clavier ouvert
        title: const Text('Clé TMDB'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Clé « API v3 » gratuite de themoviedb.org. Laisse vide pour utiliser la clé intégrée.',
                style: TextStyle(color: C.muted, fontSize: 13)),
            const SizedBox(height: 12),
            TvTextField(
              child: TextField(
                  keyboardType: tvKeyboardType(), controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'Clé API v3')),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (v == null) return;
    await AppState.I.setOpt('tmdbKey', v);
    Tmdb.reset();
  }
}

/// Liste des catégories avec interrupteur « afficher ».
class _HiddenCatsPage extends StatefulWidget {
  final String type;
  final String title;
  const _HiddenCatsPage({required this.type, required this.title});

  @override
  State<_HiddenCatsPage> createState() => _HiddenCatsPageState();
}

class _HiddenCatsPageState extends State<_HiddenCatsPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title), backgroundColor: C.scaffold),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final s = AppState.I;
          final cats = s.allCats(widget.type);
          final hidden = s.hiddenCats;
          final hiddenHere = cats.where((c) => hidden.contains('${widget.type}:${c.id}')).toList();
          if (cats.isEmpty) return const EmptyState(Icons.category_outlined, 'Aucune catégorie.');
          return ListView(
            padding: EdgeInsets.symmetric(horizontal: isWide(context) ? 40 : 8, vertical: 12),
            children: [
              _Row(
                autofocus: isWide(context), // la télécommande a tout de suite sa place
                icon: Icons.visibility_rounded,
                title: 'Tout afficher',
                subtitle: '${hiddenHere.length} catégorie${hiddenHere.length > 1 ? 's' : ''} masquée${hiddenHere.length > 1 ? 's' : ''} sur ${cats.length}',
                // Toujours sélectionnable : sinon la télécommande perdait sa place juste après l'appui
                onTap: () async {
                  if (hiddenHere.isNotEmpty) await s.setCatsHidden([for (final c in hiddenHere) '${widget.type}:${c.id}'], false);
                },
              ),
              const _Group('Appuie sur une catégorie pour la masquer ou l\'afficher'),
              for (final XCategory c in cats)
                _Row(
                  icon: Icons.folder_rounded,
                  title: c.name,
                  toggle: !hidden.contains('${widget.type}:${c.id}'),
                  onTap: () => s.setCatHidden('${widget.type}:${c.id}', !hidden.contains('${widget.type}:${c.id}')),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Choix de l'icône de l'appli (UTOPIA ou l'image perso).
class _IconChooser extends StatefulWidget {
  const _IconChooser();

  @override
  State<_IconChooser> createState() => _IconChooserState();
}

class _IconChooserState extends State<_IconChooser> {
  bool? alt;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    Native.isAltIcon().then((v) {
      if (mounted) setState(() => alt = v);
    });
  }

  Future<void> _set(bool v) async {
    if (busy || v == alt) return;
    setState(() => busy = true);
    try {
      await Native.setAltIcon(v);
      if (mounted) {
        setState(() => alt = v);
        showToast(context, "Icône changée. Elle peut mettre quelques secondes à s'afficher.");
      }
    } catch (e) {
      if (mounted) showToast(context, "Impossible de changer l'icône : $e");
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _option(String asset, String label, bool value) {
    final sel = alt == value;
    return Focusable(
      onTap: () => _set(value),
      radius: 14,
      focusScale: 1.05,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: sel ? C.accent.withValues(alpha: 0.22) : Colors.transparent,
          border: Border.all(color: sel ? C.accent : Colors.white12, width: 2),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.asset(asset, width: 64, height: 64, cacheWidth: 192),
            ),
            const SizedBox(height: 6),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: sel ? FontWeight.w700 : FontWeight.w400)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      child: Row(
        children: [
          _option('assets/icon.png', 'UTOPIA', false),
          const SizedBox(width: 14),
          _option('assets/alt_icon.png', 'Perso', true),
          if (busy) ...[
            const SizedBox(width: 16),
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          ],
        ],
      ),
    );
  }
}

class _ErrorLogPage extends StatefulWidget {
  const _ErrorLogPage();

  @override
  State<_ErrorLogPage> createState() => _ErrorLogPageState();
}

class _ErrorLogPageState extends State<_ErrorLogPage> {
  @override
  Widget build(BuildContext context) {
    final entries = ErrorLog.entries;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Journal des erreurs'),
        backgroundColor: C.bg,
        actions: [
          IconButton(
            tooltip: 'Copier',
            icon: const Icon(Icons.copy_rounded),
            onPressed: entries.isEmpty
                ? null
                : () {
                    Clipboard.setData(ClipboardData(text: entries.join('\n\n')));
                    showToast(context, 'Copié : tu peux le coller dans un message');
                  },
          ),
          IconButton(
            tooltip: 'Effacer',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: entries.isEmpty
                ? null
                : () async {
                    await ErrorLog.clear();
                    if (!context.mounted) return;
                    showToast(context, 'Journal effacé');
                    Navigator.of(context).pop();
                  },
          ),
        ],
      ),
      body: entries.isEmpty
          ? const EmptyState(Icons.check_circle_outline_rounded, 'Aucune erreur. Tout va bien !')
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const Divider(color: Colors.white12),
              itemBuilder: (_, i) => Focusable(
                onTap: () {},
                showBorder: true,
                focusScale: 1.0,
                child: SelectableText(entries[i], style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace')),
              ),
            ),
    );
  }
}
