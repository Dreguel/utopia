import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/look.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../core/tmdb.dart' show showTitle;
import '../widgets/common.dart';
import '../widgets/pin_pad.dart';
import '../widgets/tv_text_field.dart';

// Les 8 premières gardent leur place (profils déjà créés)
const avatarGradients = <List<Color>>[
  [Color(0xFF8B5CF6), Color(0xFF2DD4BF)],
  [Color(0xFFEC4899), Color(0xFFF59E0B)],
  [Color(0xFF3B82F6), Color(0xFF06B6D4)],
  [Color(0xFF22C55E), Color(0xFF14B8A6)],
  [Color(0xFFF97316), Color(0xFFEF4444)],
  [Color(0xFF6366F1), Color(0xFFA855F7)],
  [Color(0xFFEAB308), Color(0xFF84CC16)],
  [Color(0xFF64748B), Color(0xFF0EA5E9)],
  // Unies et vives
  [Color(0xFFEF4444), Color(0xFFB91C1C)],
  [Color(0xFFF59E0B), Color(0xFFD97706)],
  [Color(0xFF10B981), Color(0xFF047857)],
  [Color(0xFF06B6D4), Color(0xFF0E7490)],
  [Color(0xFF2563EB), Color(0xFF1E3A8A)],
  [Color(0xFFA855F7), Color(0xFF6B21A8)],
  [Color(0xFFF472B6), Color(0xFFBE185D)],
  [Color(0xFF1F2937), Color(0xFF4B5563)],
  // Dégradés
  [Color(0xFFFF5F6D), Color(0xFFFFC371)],
  [Color(0xFF00C9FF), Color(0xFF92FE9D)],
  [Color(0xFFFC466B), Color(0xFF3F5EFB)],
  [Color(0xFFF7971E), Color(0xFFFFD200)],
  [Color(0xFF11998E), Color(0xFF38EF7D)],
  [Color(0xFFDA22FF), Color(0xFF9733EE)],
  [Color(0xFFFF512F), Color(0xFFDD2476)],
  [Color(0xFF4568DC), Color(0xFFB06AB3)],
  [Color(0xFF43C6AC), Color(0xFF191654)],
  [Color(0xFFFFAFBD), Color(0xFFFFC3A0)],
  [Color(0xFF834D9B), Color(0xFFD04ED6)],
  [Color(0xFF0F2027), Color(0xFF2C5364)],
];

/// Dessins d'avatar (à la place de l'initiale)
const avatarIcons = <IconData>[
  Icons.face_rounded,
  Icons.face_3_rounded,
  Icons.face_6_rounded,
  Icons.child_care_rounded,
  Icons.pets_rounded,
  Icons.cruelty_free_rounded,
  Icons.emoji_nature_rounded,
  Icons.sports_soccer_rounded,
  Icons.sports_basketball_rounded,
  Icons.sports_esports_rounded,
  Icons.music_note_rounded,
  Icons.headphones_rounded,
  Icons.movie_rounded,
  Icons.theater_comedy_rounded,
  Icons.rocket_launch_rounded,
  Icons.auto_awesome_rounded,
  Icons.star_rounded,
  Icons.favorite_rounded,
  Icons.bolt_rounded,
  Icons.whatshot_rounded,
  Icons.nightlight_round,
  Icons.wb_sunny_rounded,
  Icons.local_pizza_rounded,
  Icons.icecream_rounded,
  Icons.cake_rounded,
  Icons.coffee_rounded,
  Icons.directions_car_rounded,
  Icons.flight_rounded,
  Icons.beach_access_rounded,
  Icons.park_rounded,
  Icons.palette_rounded,
  Icons.diamond_rounded,
];

class ProfileAvatar extends StatelessWidget {
  final Profile profile;
  final double size;
  const ProfileAvatar({super.key, required this.profile, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final g = avatarGradients[profile.color % avatarGradients.length];
    final initial = profile.name.trim().isEmpty ? '?' : profile.name.trim().characters.first.toUpperCase();
    final icon = profile.icon >= 0 && profile.icon < avatarIcons.length ? avatarIcons[profile.icon] : null;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.24),
        gradient: LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      alignment: Alignment.center,
      child: Stack(
        // Toute la vignette : le badge « ENFANT » va bien dans le coin, pas sur la lettre
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          Center(
            child: icon != null
                ? Icon(icon, size: size * 0.58, color: Colors.white)
                : Text(initial,
                    style: TextStyle(fontSize: size * 0.46, fontWeight: FontWeight.w800, color: Colors.white, height: 1)),
          ),
          if (profile.kids)
            Positioned(
              right: size * 0.06,
              bottom: size * 0.06,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: size * 0.06, vertical: size * 0.02),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(size * 0.08)),
                child: Text('ENFANT',
                    style: TextStyle(fontSize: size * 0.1, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
              ),
            ),
        ],
      ),
    );
  }
}

/// « Qui regarde ? »
class ProfilesScreen extends StatefulWidget {
  final bool startInEdit;
  const ProfilesScreen({super.key, this.startInEdit = false});

  @override
  State<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends State<ProfilesScreen> {
  late bool editing = widget.startInEdit;

  /// Plusieurs titres à l'affiche : l'image change toute seule toutes les 8 secondes.
  List<_Featured> _feats = [];
  int _fi = 0;
  Timer? _rotate;
  int _catVersion = -1;
  final Set<String> _ready = {};

  /// Images gardées de la dernière fois : au démarrage, le catalogue n'est pas encore chargé.
  static String get _savedKey => 'profilePicks.${AppState.I.current?.id ?? ''}';

  @override
  void initState() {
    super.initState();
    _feats = _pickFeatured();
    if (_feats.isEmpty) {
      try {
        _feats = [for (final m in jsonDecode(AppState.I.optStr(_savedKey, '[]')) as List) _Featured.of(m as Map<String, dynamic>)]..shuffle();
      } catch (_) {/* réglage illisible : écran simple en attendant le catalogue */}
    } else {
      _save();
    }
    _catVersion = AppState.I.catalogVersion;
    AppState.I.addListener(_onState);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prepare();
      // Le catalogue se charge pendant qu'on choisit : images derrière les profils, et accueil déjà prêt
      if (AppState.I.current != null && !AppState.I.hasCatalog) AppState.I.loadCatalog();
    });
    _rotate = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted || _feats.length < 2) return;
      // Image suivante seulement si elle est déjà prête (jamais de fond vide ou d'image cassée)
      final next = (_fi + 1) % _feats.length;
      if (_ready.contains(_feats[next].image)) setState(() => _fi = next);
      _prepare();
    });
  }

  // Catalogue chargé après l'ouverture de l'écran : l'image affichée reste, les suivantes sont renouvelées
  void _onState() {
    if (!mounted || AppState.I.catalogVersion == _catVersion) return;
    _catVersion = AppState.I.catalogVersion;
    final fresh = _pickFeatured();
    if (fresh.isEmpty) return;
    final cur = _feat;
    setState(() {
      _feats = [if (cur != null) cur, ...fresh.where((x) => x.image != cur?.image)];
      _fi = 0;
    });
    _save(fresh);
    _prepare();
  }

  void _save([List<_Featured>? l]) {
    final json = jsonEncode([for (final f in l ?? _feats) f.toJson()]);
    WidgetsBinding.instance.addPostFrameCallback((_) => AppState.I.setOpt(_savedKey, json));
  }

  bool _preparing = false;

  /// Prépare l'image affichée puis la suivante, pas toutes d'un coup : huit images plein écran
  /// en mémoire faisaient ramer les TV. Une image cassée sur le serveur est retirée.
  Future<void> _prepare() async {
    if (_preparing) return;
    _preparing = true;
    for (var k = 0; k < 2 && mounted && k < _feats.length;) {
      final f = _feats[(_fi + k) % _feats.length];
      final ok = _ready.contains(f.image) || await NetImage.precache(context, f.image, _bgWidth(MediaQuery.of(context)));
      if (!mounted) return;
      if (ok) {
        _ready.add(f.image);
        k++;
      } else {
        final cur = _feat;
        setState(() {
          _feats.remove(f);
          _fi = cur == f || cur == null ? (_feats.isEmpty ? 0 : _fi % _feats.length) : math.max(0, _feats.indexOf(cur));
        });
      }
    }
    _preparing = false;
  }

  /// L'image remplit toute sa zone (sans [layoutBuilder], elle gardait ses proportions : une bande au milieu).
  Widget _background(_Featured f) => AnimatedSwitcher(
        duration: Duration(milliseconds: AppState.I.fades ? 900 : 0),
        layoutBuilder: (cur, old) => Stack(fit: StackFit.expand, children: [...old, if (cur != null) cur]),
        child: _Backdrop(key: ValueKey(f.image), url: f.image),
      );

  @override
  void dispose() {
    _rotate?.cancel();
    AppState.I.removeListener(_onState);
    super.dispose();
  }

  Future<void> _edit(Profile? p) async {
    final result = await showDialog<_ProfileEdit>(
      context: context,
      builder: (_) => _ProfileDialog(profile: p),
    );
    if (result == null) return;
    final s = AppState.I;
    if (result.delete && p != null) {
      if (!mounted || !await _confirmDelete(p)) return;
      await s.deleteProfile(p);
    } else if (p == null) {
      await s.addProfile(result.name, result.color, result.kids, icon: result.icon);
    } else {
      await s.updateProfile(p, name: result.name, color: result.color, icon: result.icon, kids: result.kids);
    }
    if (mounted) setState(() {});
  }

  /// Un appui de trop effaçait toute la progression du profil, sans retour possible.
  Future<bool> _confirmDelete(Profile p) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Supprimer « ${p.name} » ?'),
          content: const Text('Sa liste, ses favoris et sa progression seront effacés pour de bon.'),
          actions: [
            TextButton(autofocus: true, onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Supprimer', style: TextStyle(color: C.danger))),
          ],
        ),
      ) ??
      false;

  Future<void> _choose(Profile p) async {
    if (editing) {
      if (AppState.I.profile.kids && !await checkPin(context, reason: 'Pour modifier les profils')) return;
      return _edit(p);
    }
    // Quitter un profil enfant pour un profil adulte : code parental
    final cur = AppState.I.profile;
    // (aussi à l'ouverture de l'appli : sinon un enfant n'avait qu'à choisir le profil d'un adulte)
    final guarded = cur.kids && cur.id != p.id || !AppState.I.profileChosen && AppState.I.profiles.any((x) => x.kids);
    if (guarded && !p.kids && !await checkPin(context, reason: cur.kids ? 'Pour quitter le profil enfant' : 'Pour ouvrir ce profil')) return;
    await AppState.I.selectProfile(p);
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  /// Titre mis en avant derrière le choix du profil (comme Netflix) : une série ou un film
  /// de ton serveur avec une belle image, tiré au hasard à chaque ouverture.
  _Featured? get _feat => _feats.isEmpty ? null : _feats[_fi % _feats.length];

  static List<_Featured> _pickFeatured() {
    final s = AppState.I;
    final r = math.Random();
    final series = s.series.where((x) => x.backdrop.isNotEmpty).toList();
    final movies = <_Featured>[];
    for (final m in s.movies.take(3000)) {
      final info = s.cachedMovieInfo(m.id);
      if (info != null && info.backdrop.isNotEmpty) {
        movies.add(_Featured(showTitle(m.name), info.backdrop, m.rating, yearOf(info.releaseDate), 'Film'));
      }
    }
    final all = <_Featured>[
      for (final x in (series..shuffle(r)).take(20)) _Featured(showTitle(x.name), x.backdrop, x.rating, yearOf(x.year), 'Série'),
      ...(movies..shuffle(r)).take(20),
    ];
    all.shuffle(r);
    return all.take(s.lite ? 3 : 8).toList(); // petite box : peu d'images plein écran en mémoire
  }

  Widget _tiles(double size, bool wide) {
    final s = AppState.I;
    var n = 0;
    Widget stagger(Widget w) => Appear(delayMs: 120 + 70 * n++, child: w);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: wide ? 28 : 18,
      runSpacing: 22,
      children: [
        for (var i = 0; i < s.profiles.length; i++)
          stagger(_ProfileTile(
            size: size,
            autofocus: s.profiles[i].id == s.profile.id,
            onTap: () => _choose(s.profiles[i]),
            label: s.profiles[i].name,
            child: Stack(
              children: [
                ProfileAvatar(profile: s.profiles[i], size: size),
                if (editing)
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(size * 0.24),
                      ),
                      child: const Icon(Icons.edit_rounded, size: 34),
                    ),
                  ),
              ],
            ),
          )),
        if (s.profiles.length < 8)
          stagger(_ProfileTile(
            size: size,
            onTap: () => _edit(null),
            label: 'Ajouter',
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: C.surface2,
                borderRadius: BorderRadius.circular(size * 0.24),
                border: Border.all(color: Colors.white24),
              ),
              child: Icon(Icons.add_rounded, size: size * 0.42, color: C.muted),
            ),
          )),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final size = wide ? 120.0 : 96.0;
    final f = _feat;
    final title = Text(editing ? 'Gérer les profils' : 'Qui regarde ?',
        style: TextStyle(fontSize: wide ? 34 : 26, fontWeight: FontWeight.w800, letterSpacing: -0.5));
    final manage = PillButton(
      label: editing ? 'Terminé' : 'Gérer les profils',
      icon: editing ? Icons.check_rounded : Icons.edit_outlined,
      onTap: () => setState(() => editing = !editing),
    );

    // Pas encore de catalogue (premier lancement) : écran simple, comme avant
    if (f == null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandLogo(size: 34),
                  const SizedBox(height: 28),
                  title,
                  const SizedBox(height: 28),
                  _tiles(size, wide),
                  const SizedBox(height: 34),
                  manage,
                ],
              ),
            ),
          ),
        ),
      );
    }

    final media = MediaQuery.sizeOf(context);
    final chips = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: wide ? WrapAlignment.start : WrapAlignment.center,
      children: [
        if (f.rating > 0) _Chip(icon: Icons.star_rounded, text: '${f.rating.toStringAsFixed(1).replaceAll('.', ',')}/10'),
        if (f.year.isNotEmpty) _Chip(text: f.year),
        _Chip(text: f.kind),
      ],
    );
    final featTitle = Text(
      f.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: wide ? TextAlign.start : TextAlign.center,
      style: TextStyle(fontSize: wide ? (media.height < 620 ? 30 : 40) : 30, fontWeight: FontWeight.w900, height: 1.05, shadows: const [
        Shadow(color: Colors.black87, blurRadius: 16),
      ]),
    );

    if (wide) {
      // TV / tablette : l'image occupe tout l'écran, le choix du profil par-dessus
      return Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            _background(f),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black.withAlpha(0x66), Colors.black.withAlpha(0x22), C.bg.withAlpha(0xF0), C.bg],
                  stops: const [0, 0.35, 0.7, 1],
                ),
              ),
            ),
            SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(48, 28, 48, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const BrandLogo(size: 30),
                    // L'espace libre va au-dessus du titre : les profils restent toujours visibles
                    SizedBox(height: math.max(12.0, media.height - 540)),
                    SoftSwitcher(ms: 500, alignment: Alignment.topLeft, child: KeyedSubtree(key: ValueKey(f.title), child: featTitle)),
                    const SizedBox(height: 12),
                    SoftSwitcher(ms: 500, alignment: Alignment.topLeft, child: KeyedSubtree(key: ValueKey('c${f.title}'), child: chips)),
                    const SizedBox(height: 36),
                    Center(child: title),
                    const SizedBox(height: 24),
                    Center(child: _tiles(size, wide)),
                    const SizedBox(height: 26),
                    Center(child: manage),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Téléphone : grande image en haut, titre et infos, puis les profils
    // Paysage sur téléphone : image plus basse pour que les profils restent visibles
    final imgH = media.height * (media.width > media.height ? 0.3 : 0.56);
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            SizedBox(
              height: imgH,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _background(f),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black.withAlpha(0x80), Colors.transparent, C.bg.withAlpha(0xC0), C.bg],
                        stops: const [0, 0.3, 0.8, 1],
                      ),
                    ),
                  ),
                  Positioned(
                    top: MediaQuery.paddingOf(context).top + 14,
                    left: 0,
                    right: 0,
                    child: const Center(child: BrandLogo(size: 26)),
                  ),
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 8,
                    child: Column(
                      children: [
                        SoftSwitcher(ms: 500, alignment: Alignment.center, child: KeyedSubtree(key: ValueKey(f.title), child: featTitle)),
                        const SizedBox(height: 12),
                        SoftSwitcher(ms: 500, alignment: Alignment.center, child: KeyedSubtree(key: ValueKey('c${f.title}'), child: chips)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            title,
            const SizedBox(height: 22),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _tiles(size, wide)),
            const SizedBox(height: 28),
            manage,
            SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
          ],
        ),
      ),
    );
  }
}

class _Featured {
  final String title, image, year, kind;
  final double rating;
  const _Featured(this.title, this.image, this.rating, this.year, this.kind);
  _Featured.of(Map<String, dynamic> m)
      : title = m['t'] as String,
        image = m['i'] as String,
        rating = (m['r'] as num).toDouble(),
        year = m['y'] as String,
        kind = m['k'] as String;
  Map<String, dynamic> toJson() => {'t': title, 'i': image, 'r': rating, 'y': year, 'k': kind};
}

class _Chip extends StatelessWidget {
  final IconData? icon;
  final String text;
  const _Chip({this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withAlpha(0x8C),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 16), const SizedBox(width: 5)],
          Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}

/// Image de fond : apparition en fondu puis zoom très lent (désactivé si les animations sont coupées).
class _Backdrop extends StatefulWidget {
  final String url;
  const _Backdrop({super.key, required this.url});

  @override
  State<_Backdrop> createState() => _BackdropState();
}

class _BackdropState extends State<_Backdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 16));

  @override
  void initState() {
    super.initState();
    if (Look.cur.animations && AppState.I.fades) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final img = Appear(
        dy: 0,
        durationMs: 500,
        child: NetImage(widget.url,
            fit: BoxFit.cover, quiet: true, cacheWidth: _bgWidth(mq)));
    if (!Look.cur.animations) return img;
    if (!AppState.I.fades) return Stack(fit: StackFit.expand, children: [img, const VeilIn(ms: 700)]);
    return ClipRect(
      child: AnimatedBuilder(
        animation: _c,
        child: RepaintBoundary(child: img),
        builder: (_, child) => Transform.scale(scale: 1 + 0.06 * Curves.easeOut.transform(_c.value), child: child),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  final double size;
  final Widget child;
  final String label;
  final VoidCallback onTap;
  final bool autofocus;

  const _ProfileTile({
    required this.size,
    required this.child,
    required this.label,
    required this.onTap,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: size + 16,
        child: Column(
          children: [
            Focusable(
              onTap: onTap,
              autofocus: autofocus,
              radius: size * 0.24,
              focusScale: 1.1,
              child: child,
            ),
            const SizedBox(height: 10),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}

class _ProfileEdit {
  final String name;
  final int color;
  final int icon;
  final bool kids;
  final bool delete;
  _ProfileEdit(this.name, this.color, this.kids, {this.icon = -1, this.delete = false});
}

class _ProfileDialog extends StatefulWidget {
  final Profile? profile;
  const _ProfileDialog({this.profile});

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final _name = TextEditingController(text: widget.profile?.name ?? '');
  late int color = widget.profile?.color ?? (AppState.I.profiles.length % avatarGradients.length);
  late int icon = widget.profile?.icon ?? -1;
  late bool kids = widget.profile?.kids ?? false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final n = _name.text.trim();
    if (n.isEmpty) return;
    Navigator.pop(context, _ProfileEdit(n, color, kids, icon: icon));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final preview = Profile(id: 'x', name: _name.text.isEmpty ? '?' : _name.text, color: color, icon: icon, kids: kids);
    final wide = isWide(context);
    final sw = wide ? 34.0 : 38.0; // taille des pastilles
    final identity = <Widget>[
      Center(child: ProfileAvatar(profile: preview, size: wide ? 96 : 72)),
      const SizedBox(height: 16),
      TvTextField(
        child: TextField(
          keyboardType: tvKeyboardType(),
          controller: _name,
          autofocus: p == null,
          maxLength: 20,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
          decoration: const InputDecoration(labelText: 'Prénom', counterText: ''),
        ),
      ),
      const SizedBox(height: 4),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Profil enfant'),
        subtitle: Text('Les catégories adultes sont toujours masquées', style: TextStyle(fontSize: 12, color: C.muted)),
        value: kids,
        onChanged: (v) => setState(() => kids = v),
      ),
    ];
    final looks = <Widget>[
      Text('Couleur', style: TextStyle(color: C.muted)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 9,
        runSpacing: 9,
        children: [
          for (var i = 0; i < avatarGradients.length; i++)
            Focusable(
              onTap: () => setState(() => color = i),
              radius: sw / 2,
              focusScale: 1.12,
              child: Container(
                width: sw,
                height: sw,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: avatarGradients[i], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  border: Border.all(color: i == color ? Colors.white : Colors.transparent, width: 3),
                  borderRadius: BorderRadius.circular(sw / 2),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 16),
      Text('Avatar', style: TextStyle(color: C.muted)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = -1; i < avatarIcons.length; i++)
            Focusable(
              onTap: () => setState(() => icon = i),
              radius: 12,
              focusScale: 1.12,
              child: Container(
                width: sw + 4,
                height: sw + 4,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i == icon ? Colors.white.withValues(alpha: 0.16) : C.surface2,
                  border: Border.all(color: i == icon ? Colors.white : Colors.transparent, width: 2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: i < 0
                    ? Text(_name.text.trim().isEmpty ? 'A' : _name.text.trim().characters.first.toUpperCase(),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))
                    : Icon(avatarIcons[i], size: 21),
              ),
            ),
        ],
      ),
    ];
    return AlertDialog(
      title: Text(p == null ? 'Nouveau profil' : 'Modifier le profil'),
      content: SizedBox(
        // TV / tablette : identité à gauche, couleurs et avatars à droite (tout visible sans défiler)
        width: wide ? 880 : 420,
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 260,
                    child: Column(mainAxisSize: MainAxisSize.min, children: identity),
                  ),
                  const SizedBox(width: 32),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: looks),
                    ),
                  ),
                ],
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [...identity, const SizedBox(height: 14), ...looks],
                ),
              ),
      ),
      actions: [
        if (p != null && AppState.I.profiles.length > 1)
          TextButton(
            onPressed: () => Navigator.pop(context, _ProfileEdit('', 0, false, delete: true)),
            child: Text('Supprimer', style: TextStyle(color: C.danger)),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        // Télécommande : toujours quelque chose de sélectionné à l'ouverture
        FilledButton(autofocus: p != null, onPressed: _save, child: const Text('Enregistrer')),
      ],
    );
  }
}

/// Largeur de décodage des grandes images de fond (même valeur pour le préchargement et l'affichage).
int _bgWidth(MediaQueryData mq) => (mq.size.width * mq.devicePixelRatio).clamp(640, AppState.I.fades ? 1920 : 1280).round();
