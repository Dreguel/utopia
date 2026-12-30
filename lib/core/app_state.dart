import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color, Colors;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'secrets.dart';
import 'errors.dart';
import 'native.dart';
import 'look.dart';
import 'theme.dart';
import 'models.dart';
import 'watch_log.dart';
import 'xtream_api.dart';

/// User-Agents proposés dans les réglages. Certains serveurs refusent
/// les requêtes qui ne ressemblent pas à un lecteur IPTV connu.
const userAgentPresets = <String, String>{
  'VLC (recommandé)': 'VLC/3.0.20 LibVLC/3.0.20',
  'Lecteur IPTV': 'IPTVSmartersPlayer',
  'Navigateur': 'Mozilla/5.0 (Linux; Android 11) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36',
  'ExoPlayer': 'ExoPlayerLib/2.19.1',
};

/// Sections du catalogue : action Xtream -> nom de fichier du cache.
const _sections = <String, String>{
  'get_live_categories': 'live_cats',
  'get_live_streams': 'live',
  'get_vod_categories': 'vod_cats',
  'get_vod_streams': 'vod',
  'get_series_categories': 'series_cats',
  'get_series': 'series',
};

class Catalog {
  final read = <String>[], errors = <String>[]; // sections lues, problèmes rencontrés
  List<XCategory>? liveCats, vodCats, seriesCats;
  List<LiveChannel>? live;
  List<Movie>? movies;
  List<Series>? series;
}

/// Lecture du catalogue hors du fil d'affichage (des dizaines de Mo : sinon l'appli se fige).
/// [fresh] : réponses du serveur ; vide = on lit seulement le cache de l'appareil.
/// Une section identique au cache et déjà en mémoire ([loaded]) n'est ni relue ni réécrite.
@visibleForTesting
Catalog readCatalog((String?, Map<String, Uint8List>, Set<String>) args) {
  final (dir, fresh, loaded) = args;
  final c = Catalog();
  for (final name in _sections.values) {
    final file = dir == null ? null : File('$dir/$name.json');
    Uint8List? cached;
    try {
      if (file != null && file.existsSync()) cached = file.readAsBytesSync();
    } catch (_) {}
    var body = fresh[name];
    final start = body == null ? -1 : body.indexWhere((b) => b > 32);
    // Réponse vide ou page d'erreur : on garde ce qu'on a
    if (start < 0 || body![start] != 0x5B && body[start] != 0x7B) body = null;
    if (body == null && fresh.isNotEmpty) continue;
    if (body != null && loaded.contains(name) && cached != null && _same(body, cached)) continue;
    final data = body ?? cached;
    if (data == null) continue;
    try {
      final text = utf8.decode(data, allowMalformed: true);
      switch (name) {
        case 'live_cats':
          c.liveCats = parseCategories(text);
        case 'vod_cats':
          c.vodCats = parseCategories(text);
        case 'series_cats':
          c.seriesCats = parseCategories(text);
        case 'live':
          c.live = parseLive(text);
        case 'vod':
          c.movies = parseMovies(text);
        case 'series':
          c.series = parseSeries(text);
      }
      c.read.add(name);
      if (body != null && file != null) {
        // Écrit à côté puis renommé : jamais de cache à moitié écrit si l'appli est coupée
        file.parent.createSync(recursive: true);
        (File('${file.path}.tmp')..writeAsBytesSync(body, flush: true)).renameSync(file.path);
      }
    } catch (e) {
      c.errors.add('$name : $e');
    }
  }
  return c;
}

bool _same(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

final _adultRe = RegExp(r'(xxx|adult|adulte|\+ ?18|18 ?\+|porn|for adults|erotic|érotique)', caseSensitive: false);

class AppState extends ChangeNotifier {
  AppState._();
  static final AppState I = AppState._();

  late SharedPreferences _prefs;

  // Comptes
  List<Account> accounts = [];
  Account? current;
  AccountStatus? status;
  XtreamApi? api;

  // Réglages
  bool preferHls = false;
  String userAgent = userAgentPresets.values.first;
  String audioLang = ''; // langue audio préférée (ex: "fre", "fra", "fr")
  String audioTitle = ''; // titre de piste préféré (ex: "Français", "VFQ")
  String subtitleLang = ''; // '' = désactivés
  int bufferMb = 64;
  bool hwDecode = true; // décodage matériel (désactiver si image verte/noire)
  bool hideAdult = true; // masque les catégories adultes
  int fitMode = 0; // format d'image du lecteur
  List<String> searchHistory = [];

  // ---------------- Réglages « options » (stockés sous opt.*) ----------------
  bool opt(String key, bool def) => _prefs.getBool('opt.$key') ?? def;
  int optInt(String key, int def) => _prefs.getInt('opt.$key') ?? def;
  String optStr(String key, String def) => _prefs.getString('opt.$key') ?? def;

  Future<void> setOpt(String key, Object value, {bool refilter = false}) async {
    if (value is bool) await _prefs.setBool('opt.$key', value);
    if (value is int) await _prefs.setInt('opt.$key', value);
    if (value is String) await _prefs.setString('opt.$key', value);
    if (refilter) _applyFilter();
    notifyListeners();
  }

  /// Force un rafraîchissement des écrans.
  void touch() => notifyListeners();

  // ---------------- Séries déjà vues (badge « Nouvel épisode ») ----------------
  Map<int, int>? _seen;
  Map<int, int> get seriesSeen {
    if (_seen != null) return _seen!;
    try {
      final raw = _prefs.getString('seriesSeen');
      _seen = raw == null ? {} : Map<String, dynamic>.from(jsonDecode(raw)).map((k, v) => MapEntry(int.parse(k), asInt(v)));
    } catch (_) {
      _seen = {};
    }
    return _seen!;
  }

  void _saveSeen() => _prefs.setString('seriesSeen', jsonEncode(seriesSeen.map((k, v) => MapEntry('$k', v))));

  /// Appelé à l'ouverture d'une série : ses épisodes actuels sont « vus ».
  void markSeriesSeen(Series x) {
    if (x.lastModified <= 0 || seriesSeen[x.id] == x.lastModified) return;
    seriesSeen[x.id] = x.lastModified;
    _saveSeen();
  }

  bool hasNewEpisodes(Series x) {
    final seen = seriesSeen[x.id];
    return seen != null && x.lastModified > seen;
  }

  /// Séries suivies (en cours ou dans Ma liste) sans référence : on prend l'état actuel comme point de départ.
  void initSeenBaseline() {
    var changed = false;
    final followed = {
      for (final v in progress.values)
        if (v['seriesId'] != null) asInt(v['seriesId']),
      for (final f in favorites)
        if (f.startsWith('series:')) int.tryParse(f.substring(7)) ?? 0,
    };
    for (final x in series) {
      if (followed.contains(x.id) && !seriesSeen.containsKey(x.id) && x.lastModified > 0) {
        seriesSeen[x.id] = x.lastModified;
        changed = true;
      }
    }
    if (changed) _saveSeen();
  }

  /// Replanifie la recharge automatique (fourni par l'écran principal).
  VoidCallback? rescheduleRefresh;

  /// Appareil peu puissant (détecté au lancement) : réglages allégés par défaut.
  bool lowEndDevice = false;

  /// 0 = automatique, 1 = léger (fluidité max), 2 = qualité max
  int get perfMode => optInt('perf', 0);
  /// Automatique : peu de mémoire, ou trop d'images en retard mesurées à l'usage (voir Fluidity).
  bool get lite => perfMode == 1 || (perfMode == 0 && (lowEndDevice || opt('perfSlow', false)));

  /// Fondus transparents sur de grandes zones : chaque image oblige à tout recopier. Réservés aux
  /// téléphones et tablettes ; sur TV, on les remplace par des glissements et des voiles unis
  /// (sauf si « Qualité maximale » est choisie).
  bool get fades => !lite && (!Native.isTv || perfMode == 2);

  /// Affiches décodées plus petites : choisi une fois au lancement (sinon tout serait redécodé).
  late final bool smallImages = lite;

  // ---------------- Apparence (propre à chaque profil) ----------------
  /// Apparence enregistrée du profil actuel.
  Look look = const Look();

  /// Nom du thème d'où vient l'apparence (affiché dans le centre de personnalisation).
  String lookName = 'UTOPIA ORIGINAL';

  /// Les 24 et 25 décembre, le thème de Noël se met tout seul. Il a son propre rangement : ce qu'on
  /// change ces jours-là n'abîme pas l'apparence habituelle, qui revient d'elle-même le 26.
  String? _fete; // « noel2026 », « valentin2027 »…
  static DateTime Function()? clock; // pour les tests

  static int? noelOf(DateTime d) => d.month == 12 && (d.day == 24 || d.day == 25) ? d.year : null;

  /// Dimanche de Pâques.
  static DateTime easter(int y) {
    final a = y % 19, b = y ~/ 100, c = y % 100, d = b ~/ 4, e = b % 4, g = (b - (b + 8) ~/ 25 + 1) ~/ 3;
    final h = (19 * a + b - d - g + 15) % 30, l = (32 + 2 * e + 2 * (c ~/ 4) - h - c % 4) % 7, m = (a + 11 * h + 22 * l) ~/ 451;
    final n = h + l - 7 * m + 114;
    return DateTime(y, n ~/ 31, n % 31 + 1);
  }

  /// La fête du jour : identifiant du thème, ou rien.
  static String? feteOf(DateTime d) {
    if (noelOf(d) != null) return 'noel';
    if (d.month == 2 && d.day == 14) return 'valentin';
    if (d.month == 10 && d.day >= 30) return 'halloween';
    if (d.month == 6 && (d.day == 21 || d.day == 22)) return 'ete';
    final days = DateTime(d.year, d.month, d.day, 12).difference(DateTime(easter(d.year).year, easter(d.year).month, easter(d.year).day, 12)).inDays;
    return days == 0 || days == 1 ? 'paques' : null;
  }

  /// Les thèmes de fête arrivent tout seuls (Réglages > Apparence).
  bool get seasonThemes => opt('seasonThemes', true);

  String? _feteNow() {
    if (clock == null && Platform.environment.containsKey('FLUTTER_TEST') || !seasonThemes) return null;
    final d = (clock ?? DateTime.now)(), f = feteOf(d);
    return f == null ? null : '$f${d.year}';
  }

  /// « noel », « valentin »… pendant la fête.
  String get fete => (_fete ?? '').replaceAll(RegExp(r'\d+$'), '');

  String get _season => _fete == null ? '' : '.$_fete';
  String get _lookKey => 'look2$_season#${profile.id}';
  String get _lookNameKey => 'look2.name$_season#${profile.id}';

  void _loadLook() {
    _fete = null;
    final raw = _prefs.getString(_lookKey);
    look = raw != null ? Look.decode(raw) : _legacyLook();
    lookName = _prefs.getString(_lookNameKey) ?? (raw == null && look.sameAs(const Look()) ? 'UTOPIA ORIGINAL' : 'Personnalisé');
    _fete = _feteNow();
    if (_fete != null) {
      final mine = _prefs.getString(_lookKey), n = builtInThemes.firstWhere((t) => t.id == fete);
      // Couleurs et neige de Noël, en gardant la taille, le menu et les réglages du profil
      look = mine != null
          ? Look.decode(mine)
          : look.copyWith(colors: n.look.colors, bgType: n.look.bgType, bgDirection: n.look.bgDirection, bgIntensity: n.look.bgIntensity, snow: n.look.snow, fall: n.look.fall);
      lookName = _prefs.getString(_lookNameKey) ?? n.name;
    }
    C.apply(look);
    // Noël 2026 : la neige trop lourde a pu faire passer l'appareil pour lent. On remesure, une fois, sans elle.
    if (!look.snow && !opt('perfRemeasured', false)) {
      _prefs.setBool('opt.perfRemeasured', true);
      _prefs.setBool('opt.perfSlow', false);
    }
  }

  /// Minuit est passé pendant que l'appli était ouverte ou en veille.
  void checkSeason() {
    if (current == null || _feteNow() == _fete) return;
    _loadLook();
    notifyListeners();
    rebuildEverything();
  }

  /// Reprend les choix faits avec l'ancienne page Apparence (couleur, fond, taille, contour, badges).
  Look _legacyLook() {
    int old(String key, int def) => _prefs.getInt('look.$key#${profile.id}') ?? optInt(key, def);
    final theme = old('theme', 0), bgi = old('bg', 0), size = old('uiSize', 0), focusCol = old('focusColor', 0);
    var l = const Look();
    final cols = <String, int>{};
    if (theme > 0 && theme < appThemes.length) {
      final t = appThemes[theme];
      cols['primary'] = t.a.toARGB32();
      cols['secondary'] = t.b.toARGB32();
      cols['tertiary'] = t.c.toARGB32();
    }
    if (bgi > 0 && bgi < appBackgrounds.length) {
      final b = appBackgrounds[bgi];
      final accent = Color(cols['primary'] ?? 0xFF8B5CF6);
      Color tint(Color c, double a) => b.tinted ? Color.alphaBlend(accent.withValues(alpha: a), c) : c;
      final bg = tint(b.bg, 0.07), sf = tint(b.surface, 0.09), sf2 = tint(b.surface2, 0.11);
      cols.addAll({
        'bg': bg.toARGB32(),
        'surface': sf.toARGB32(),
        'surface2': sf2.toARGB32(),
        'panel': Color.lerp(bg, sf, 0.55)!.toARGB32(),
        'nav': Color.lerp(bg, sf, 0.25)!.toARGB32(),
        'card': Color.lerp(sf, sf2, 0.4)!.toARGB32(),
        'card2': Color.lerp(bg, sf, 0.6)!.toARGB32(),
        'tile': Color.lerp(sf2, Colors.white, 0.07)!.toARGB32(),
        'tile2': Color.lerp(sf, sf2, 0.6)!.toARGB32(),
      });
    }
    if (focusCol == 1) cols['focus'] = cols['primary'] ?? 0xFF8B5CF6;
    if (cols.isNotEmpty) l = l.copyWith(colors: cols);
    if (size > 0 && size <= 2) l = l.copyWith(uiSize: size);
    if (!opt('badges', true)) l = l.copyWith(showBadges: false);
    return l;
  }

  /// Change l'apparence de ce profil, tout de suite et partout.
  Future<void> applyLook(Look v, [String? name]) async {
    look = v;
    lookName = name ?? builtInThemes.where((t) => t.look.sameAs(v)).firstOrNull?.name ?? 'Personnalisé';
    await _prefs.setString(_lookKey, v.encode());
    await _prefs.setString(_lookNameKey, lookName);
    C.apply(v);
    notifyListeners();
    rebuildEverything();
  }

  double get uiScale => Look.cur.uiScale;

  // Sur TV, l'image animée redessine tout l'écran en continu : désactivée par défaut
  bool get animations => opt('animations', !Native.isTv) && !lite;
  bool get perfOverlay => opt('perfOverlay', false);
  /// Signature sonore de l'intro ('' = sans son)
  static const introSounds = [
    MapEntry('eclipse', 'Éclipse'),
    MapEntry('impact', 'Impact'),
    MapEntry('titan', 'Titan'),
    MapEntry('pulsar', 'Pulsar'),
    MapEntry('', 'Sans son'),
  ];
  String get introSound => optStr('introSound', 'eclipse');

  /// Le 31 décembre et le 1er janvier : l'année qui commence. Le film montre « 2026 » devenir « 2027 » :
  /// il ne passe tout seul que pour cette année-là (tool/nouvelan/ pour fabriquer celui d'après).
  static const newYearFilm = 2027;
  static int? newYearOf(DateTime d) => d.month == 12 && d.day == 31 ? d.year + 1 : d.month == 1 && d.day == 1 ? d.year : null;
  bool get _newYear =>
      (clock != null || !Platform.environment.containsKey('FLUTTER_TEST')) && newYearOf((clock ?? DateTime.now)()) == newYearFilm;

  /// Animation d'ouverture. « Automatique » : celle du Nouvel An les 31 et 1er, celle de Noël les 24 et
  /// 25 décembre et avec la neige.
  static const introStyles = [
    MapEntry('auto', 'Automatique'),
    MapEntry('eclipse', 'Éclipse'),
    MapEntry('3d', 'Éclipse 3D'),
    MapEntry('pelli', 'Pellicule'),
    MapEntry('biblio', 'Bibliothèque'),
    MapEntry('noel', 'Noël'),
    MapEntry('nouvelan', 'Nouvel An'),
    MapEntry('valentin', 'Saint-Valentin'),
    MapEntry('paques', 'Pâques'),
    MapEntry('ete', 'Été'),
    MapEntry('halloween', 'Halloween'),
    MapEntry('films', 'Mes films'),
  ];
  /// Ces jours-là, le choix est rangé à part : l'intro de la fête passe même si une autre est choisie
  /// le reste de l'année, et on peut quand même en changer ces jours-là.
  String get introKey => _newYear ? 'introStyle.an$newYearFilm' : 'introStyle$_season';
  String get introStyle => switch (optStr(introKey, 'auto')) { 'auto' => _newYear ? 'nouvelan' : fete.isNotEmpty ? fete : look.snow ? 'noel' : 'eclipse', final v => v };
  /// Équilibre entre les voix et les bruitages : 0 = son d'origine, 1 = voix claires, 2 = nuit, 3 = léger
  static const voiceModes = [
    MapEntry(3, 'Léger'),
    MapEntry(1, 'Voix claires'),
    MapEntry(2, 'Nuit'),
    MapEntry(0, "Son d'origine"),
  ];
  int get voiceMode => optInt('voice', 1).clamp(0, 3);
  bool get trailers => opt('trailers', true);
  bool get trailerSound => opt('trailerSound', false);
  // Qualité des bandes-annonces : 0 auto (720p), 1 = 480p, 2 = 720p, 3 = 1080p
  int get trailerQuality => optInt('trailerQuality', 0);
  int get trailerMaxHeight => const [720, 480, 720, 1080][trailerQuality.clamp(0, 3)];
  bool get badges => Look.cur.showBadges;
  bool get autoNext => opt('autoNext', true);

  /// Prévenir quand un épisode d'une série suivie sort.
  bool get episodeAlerts => opt('episodeAlerts', true);

  /// Chaîne en panne : une autre version de la même chaîne prend le relais.
  bool get spareChannel => opt('spareChannel', true);

  /// « Tu regardes toujours ? » après plusieurs épisodes sans toucher à rien.
  bool get stillThere => opt('stillThere', true);

  /// Petite image de l'endroit visé quand on avance ou recule.
  bool get seekThumbs => opt('seekThumbs', true);

  int get autoNextDelay => optInt('autoNextDelay', 10);
  /// 0 = bouton « Passer », 1 = passer automatiquement, 2 = désactivé
  int get skipMode => optInt('skipMode', 0);
  int get seekStep => optInt('seekStep', 10);
  bool get zapping => opt('zapping', true);
  bool get zapInvert => opt('zapInvert', false);
  /// 0 = numéro du serveur, 1 = alphabétique
  int get channelSort => optInt('channelSort', 0);
  static const subSizes = [MapEntry(75, 'Petite'), MapEntry(100, 'Normale'), MapEntry(130, 'Grande'), MapEntry(165, 'Très grande')];
  int get subSize {
    final v = optInt('subSize', 100);
    return topBy(subSizes, 1, (e) => -(e.key - v).abs()).first.key;
  }
  bool get subBackground => opt('subBackground', false);
  /// 0 = blanc, 1 = jaune
  int get subColor => optInt('subColor', 0);
  /// Position verticale mpv (100 = tout en bas)
  int get subPos => optInt('subPos', 100);
  /// Heure de la recharge automatique du catalogue (-1 = jamais)
  int get refreshHour => optInt('refreshHour', 1);
  bool get autoUpdate => opt('autoUpdate', true);
  String get pin => optStr('pin', '');
  bool get backupEnabled => opt('backup', false);
  bool get backupAuto => opt('backupAuto', false);
  String get tmdbKeyCustom => optStr('tmdbKey', '');

  /// Lignes de l'accueil masquées (identifiants : continue, top10, mychannels, recents, mylist, newmovies, newseries, newepisodes, categories)
  Set<String> get hiddenRails => (_prefs.getStringList('opt.hiddenRails') ?? []).toSet();
  Future<void> setRailHidden(String id, bool hidden) async {
    final h = hiddenRails;
    hidden ? h.add(id) : h.remove(id);
    await _prefs.setStringList('opt.hiddenRails', h.toList());
    notifyListeners();
  }

  /// Catégories masquées par l'utilisateur (« live:ID », « vod:ID », « series:ID »).
  Set<String> get hiddenCats => (_prefs.getStringList('opt.hiddenCats') ?? []).toSet();
  Future<void> setCatHidden(String key, bool hidden) => setCatsHidden([key], hidden);

  Timer? _refilter;
  Future<void> setCatsHidden(List<String> keys, bool hidden) async {
    final h = hiddenCats;
    hidden ? h.addAll(keys) : h.removeAll(keys);
    await _prefs.setStringList('opt.hiddenCats', h.toList());
    notifyListeners(); // l'interrupteur bouge tout de suite
    // Retrier 50 000 titres à chaque appui faisait ramer la page : une seule fois, quand on s'arrête
    _refilter?.cancel();
    _refilter = Timer(const Duration(milliseconds: 500), () {
      _applyFilter();
      notifyListeners();
    });
  }

  /// Toutes les catégories (y compris masquées), pour l'écran de réglage.
  List<XCategory> allCats(String type) =>
      (type == 'live' ? _raw.liveCats : type == 'vod' ? _raw.vodCats : _raw.seriesCats) ?? const [];

  /// Toutes les préférences (sauvegarde).
  Map<String, Object> exportPrefs() => {
        for (final k in _prefs.getKeys())
          if (_prefs.get(k) != null) k: _prefs.get(k)!,
      };

  Future<void> importPrefs(Map<String, dynamic> data) async {
    for (final e in data.entries) {
      final v = e.value;
      if (v is bool) await _prefs.setBool(e.key, v);
      if (v is int) await _prefs.setInt(e.key, v);
      if (v is double) await _prefs.setDouble(e.key, v);
      if (v is String) await _prefs.setString(e.key, v);
      if (v is List) await _prefs.setStringList(e.key, v.map((x) => '$x').toList());
    }
    _art = null;
    _seen = null;
    WatchLog.I.forget();
    await init();
    _clearCatalog();
    notifyListeners();
  }

  // Profils
  List<Profile> profiles = [];
  late Profile profile;
  bool profileChosen = true; // faux => afficher « Qui regarde ? »

  // Données perso (par compte et par profil)
  Set<String> favorites = {};
  Map<String, Map<String, dynamic>> progress = {};
  List<int> recentChannels = [];

  // Catalogue (filtré) + version brute
  bool loading = false;
  bool refreshing = false; // mise à jour en arrière-plan (catalogue déjà affiché)
  String? loadError;
  List<XCategory> liveCats = [], vodCats = [], seriesCats = [];
  List<LiveChannel> channels = [];
  List<Movie> movies = [];
  List<Series> series = [];
  Map<int, LiveChannel> channelById = {};
  Map<int, Movie> movieById = {};
  Map<int, Series> seriesById = {};
  final Catalog _raw = Catalog();

  /// Incrémenté à chaque nouveau catalogue (les écrans recalculent leurs listes).
  int catalogVersion = 0;

  /// Un film ordinaire et récent, pour mesurer le débit du serveur.
  Movie? get recentMovieForTest {
    final heavy = RegExp(r'\b(4k|uhd|2160|3d)\b', caseSensitive: false);
    final l = topBy(movies, 30, (m) => m.added);
    return l.where((m) => !heavy.hasMatch(m.name)).firstOrNull ?? l.firstOrNull;
  }

  /// Dernière mise à jour réussie depuis le serveur.
  DateTime? lastRefresh;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs.getString('accounts');
    if (raw != null) {
      try {
        accounts = (jsonDecode(raw) as List).map((e) => Account.fromJson(Map<String, dynamic>.from(e))).toList();
      } catch (_) {}
    }
    preferHls = _prefs.getBool('preferHls') ?? false;
    userAgent = _prefs.getString('userAgent') ?? userAgent;
    audioLang = _prefs.getString('audioLang') ?? '';
    audioTitle = _prefs.getString('audioTitle') ?? '';
    subtitleLang = _prefs.getString('subtitleLang') ?? '';
    bufferMb = _prefs.getInt('bufferMb') ?? 64;
    hwDecode = _prefs.getBool('hwDecode') ?? true;
    hideAdult = _prefs.getBool('hideAdult') ?? true;
    fitMode = _prefs.getInt('fitMode') ?? 0;
    lowEndDevice = Native.lowEnd;
    searchHistory = _prefs.getStringList('searchHistory') ?? [];
    _loadProfiles();
    _loadLook();
    final lastId = _prefs.getString('currentAccount');
    if (lastId != null) {
      for (final a in accounts) {
        if (a.id == lastId) current = a;
      }
    }
    if (current != null) _attach(current!);
  }

  // Le profil principal (p0) garde les données d'avant les profils
  String get scope => _scope;
  String get _scope => '${current?.id ?? 'none'}${profile.id == 'p0' ? '' : '#${profile.id}'}';

  void _loadProfiles() {
    try {
      final raw = _prefs.getString('profiles');
      if (raw != null) {
        profiles = (jsonDecode(raw) as List).map((e) => Profile.fromJson(Map<String, dynamic>.from(e))).toList();
      }
    } catch (_) {}
    if (profiles.isEmpty) profiles = [Profile(id: 'p0', name: 'Moi', color: 0)];
    final last = _prefs.getString('currentProfile');
    profile = profiles.firstWhere((p) => p.id == last, orElse: () => profiles.first);
    profileChosen = profiles.length <= 1;
  }

  Future<void> _saveProfiles() => _prefs.setString('profiles', jsonEncode(profiles.map((p) => p.toJson()).toList()));

  Future<void> selectProfile(Profile p) async {
    final lookChanged = p.id != profile.id, kidsChanged = p.kids != profile.kids;
    if (p.id != profile.id) unawaited(WatchLog.I.flush());
    profile = p;
    profileChosen = true;
    await _prefs.setString('currentProfile', p.id);
    if (current != null) _loadScoped();
    if (kidsChanged && !hideAdult) _applyFilter(); // refaire le tri du catalogue = saccade
    if (lookChanged) _loadLook();
    notifyListeners();
    // Chaque profil a ses couleurs, son fond, sa taille d'interface
    if (lookChanged) rebuildEverything();
  }

  /// Revient à l'écran « Qui regarde ? ».
  void askProfile() {
    profileChosen = false;
    notifyListeners();
  }

  Future<Profile> addProfile(String name, int color, bool kids, {int icon = -1}) async {
    final p = Profile(id: 'p${DateTime.now().millisecondsSinceEpoch}', name: name, color: color, icon: icon, kids: kids);
    profiles.add(p);
    await _saveProfiles();
    notifyListeners();
    return p;
  }

  Future<void> updateProfile(Profile p, {String? name, int? color, int? icon, bool? kids}) async {
    if (name != null) p.name = name;
    if (color != null) p.color = color;
    if (icon != null) p.icon = icon;
    if (kids != null) p.kids = kids;
    await _saveProfiles();
    if (p.id == profile.id) _applyFilter();
    notifyListeners();
  }

  Future<void> deleteProfile(Profile p) async {
    if (profiles.length <= 1) return;
    profiles.removeWhere((x) => x.id == p.id);
    WatchLog.I.forget();
    // Efface ses données sur tous les comptes
    for (final k in _prefs.getKeys().toList()) {
      if (k.endsWith('#${p.id}')) await _prefs.remove(k);
    }
    await _saveProfiles();
    if (profile.id == p.id) await selectProfile(profiles.first);
    notifyListeners();
  }

  void _attach(Account a) {
    if (current?.id != a.id) {
      // Les numéros de films changent d'un abonnement à l'autre
      flushArt();
      _art = null;
      _infoCache.clear();
      _infoReq.clear();
      _artAsked.clear();
    }
    current = a;
    api = XtreamApi(a, userAgent: userAgent);
    _loadScoped();
  }

  void _loadScoped() {
    tastes = {};
    lists = [];
    try {
      final t = jsonDecode(_prefs.getString('taste|$_scope') ?? '{}') as Map;
      tastes = {for (final e in t.entries) '${e.key}': asInt(e.value).clamp(-1, 1)};
      lists = [for (final l in jsonDecode(_prefs.getString('lists|$_scope') ?? '[]') as List) UserList.fromJson(l as Map)];
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'listes');
    }
    favorites = (_prefs.getStringList('fav|$_scope') ?? []).toSet();
    recentChannels =
        (_prefs.getStringList('recent|$_scope') ?? []).map(int.tryParse).whereType<int>().toList();
    try {
      final p = _prefs.getString('progress|$_scope');
      progress = p == null
          ? {}
          : Map<String, dynamic>.from(jsonDecode(p)).map((k, v) => MapEntry(k, Map<String, dynamic>.from(v)));
    } catch (_) {
      progress = {};
    }
  }

  /// Vérifie les identifiants, enregistre le compte et le sélectionne.
  /// Vient de se connecter sur cet appareil : le bon moment pour proposer de le relier aux autres.
  bool justLoggedIn = false;

  Future<void> login(Account a) async {
    final testApi = XtreamApi(a, userAgent: userAgent);
    status = await testApi.authenticate();
    accounts.removeWhere((x) => x.id == a.id);
    accounts.insert(0, a);
    await _prefs.setString('accounts', jsonEncode(accounts.map((e) => e.toJson()).toList()));
    await _prefs.setString('currentAccount', a.id);
    _attach(a);
    justLoggedIn = true;
    _clearCatalog();
    notifyListeners();
  }

  Future<void> removeAccount(Account a) async {
    accounts.removeWhere((x) => x.id == a.id);
    await _prefs.setString('accounts', jsonEncode(accounts.map((e) => e.toJson()).toList()));
    try {
      final d = await _cacheDirFor(a);
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
    if (current?.id == a.id) await logout();
    notifyListeners();
  }

  Future<void> logout() async {
    current = null;
    api = null;
    status = null;
    await _prefs.remove('currentAccount');
    _clearCatalog();
    notifyListeners();
  }

  void _clearCatalog() {
    _raw
      ..liveCats = null
      ..vodCats = null
      ..seriesCats = null
      ..live = null
      ..movies = null
      ..series = null;
    _applyFilter();
    loadError = null;
  }

  bool get hasCatalog => channels.isNotEmpty || movies.isNotEmpty || series.isNotEmpty;

  // ---------------- Cache disque ----------------
  static String _hash(String s) {
    var h = 0x811c9dc5;
    for (final c in utf8.encode(s)) {
      h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16);
  }

  Future<Directory> _cacheDirFor(Account a) async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/catalog/${_hash(a.id)}');
  }

  void _merge(Catalog c) {
    if (c.liveCats != null) _raw.liveCats = c.liveCats;
    if (c.vodCats != null) _raw.vodCats = c.vodCats;
    if (c.seriesCats != null) _raw.seriesCats = c.seriesCats;
    if (c.live != null) _raw.live = c.live;
    if (c.movies != null) _raw.movies = c.movies;
    if (c.series != null) _raw.series = c.series;
    _applyFilter();
  }

  void _applyFilter() {
    _refilter?.cancel();
    final hide = hideAdult || profile.kids;
    final mine = hiddenCats;
    Set<String> adult(List<XCategory>? cats, String type) => {
          for (final c in cats ?? const <XCategory>[])
            if ((hide && _adultRe.hasMatch(c.name)) || mine.contains('$type:${c.id}')) c.id,
        };
    final aLive = adult(_raw.liveCats, 'live'), aVod = adult(_raw.vodCats, 'vod'), aSer = adult(_raw.seriesCats, 'series');
    liveCats = (_raw.liveCats ?? []).where((c) => !aLive.contains(c.id)).toList();
    vodCats = (_raw.vodCats ?? []).where((c) => !aVod.contains(c.id)).toList();
    seriesCats = (_raw.seriesCats ?? []).where((c) => !aSer.contains(c.id)).toList();
    channels = (_raw.live ?? []).where((c) => !aLive.contains(c.categoryId)).toList();
    if (channelSort == 1) {
      final names = {for (final c in channels) c: c.name.toLowerCase()};
      channels.sort((x, y) => names[x]!.compareTo(names[y]!));
    } else {
      channels.sort((x, y) => (x.num == 0 ? 1 << 30 : x.num).compareTo(y.num == 0 ? 1 << 30 : y.num));
    }
    movies = (_raw.movies ?? []).where((m) => !aVod.contains(m.categoryId)).toList();
    series = (_raw.series ?? []).where((s) => !aSer.contains(s.categoryId)).toList();
    channelById = {for (final c in channels) c.id: c};
    movieById = {for (final m in movies) m.id: m};
    seriesById = {for (final x in series) x.id: x};
    catalogVersion++;
  }

  /// Pour les tests automatiques : injecte un compte et un catalogue sans réseau.
  @visibleForTesting
  void debugSetup({
    required Account account,
    required XtreamApi fakeApi,
    required List<XCategory> liveCats,
    required List<LiveChannel> live,
    required List<XCategory> vodCats,
    required List<Movie> movies,
    required List<XCategory> seriesCats,
    required List<Series> series,
  }) {
    current = account;
    api = fakeApi;
    _raw
      ..liveCats = liveCats
      ..live = live
      ..vodCats = vodCats
      ..movies = movies
      ..seriesCats = seriesCats
      ..series = series;
    _applyFilter();
    notifyListeners();
  }

  /// Affiche d'abord le catalogue en cache (instantané), puis le met à jour depuis le serveur.
  Future<void> loadCatalog({bool force = false}) async {
    // (l'écran des profils puis l'accueil le demandent presque en même temps)
    if (_loadingFor != null && _loadingFor == api) return;
    final mine = _loadingFor = api;
    try {
      await _loadCatalog(force);
    } finally {
      if (_loadingFor == mine) _loadingFor = null;
    }
    // Compte changé pendant le chargement : on charge le nouveau (sinon écran vide)
    if (api != mine && api != null && !hasCatalog) await loadCatalog();
  }

  Object? _loadingFor;

  /// Pas d'internet au dernier essai : on propose les téléchargements.
  bool offline = false;

  static bool _noNet(Object e) => e is IOException || e is TimeoutException || '$e'.contains('SocketException') || '$e'.contains('Failed host lookup') || e is XtreamException && '$e'.startsWith('Impossible de joindre') && !'$e'.contains('Erreur serveur');

  /// Internet est-il revenu ?
  Future<void> checkOnline() async {
    final a = api;
    if (a == null || !offline || loading || refreshing) return;
    try {
      final st = await a.authenticate();
      if (api == a) status = st;
      offline = false;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _loadCatalog(bool force) async {
    final a = api;
    final acc = current;
    if (a == null || acc == null || loading || refreshing) return;
    loadError = null;

    Directory? dir;
    try {
      dir = await _cacheDirFor(acc);
    } catch (_) {}

    Future<bool> load(Map<String, Uint8List> fresh) async {
      final loaded = <String>{
        if (_raw.liveCats != null) 'live_cats',
        if (_raw.vodCats != null) 'vod_cats',
        if (_raw.seriesCats != null) 'series_cats',
        if (_raw.live != null) 'live',
        if (_raw.movies != null) 'vod',
        if (_raw.series != null) 'series',
      };
      final c = await compute(readCatalog, (dir?.path, fresh, loaded));
      if (c.errors.isNotEmpty) ErrorLog.add(c.errors.join('\n'), null, where: 'catalogue');
      // Rien de neuf : on ne touche à rien (sinon toutes les listes se recalculent pour rien)
      if (api != a || c.read.isEmpty) return false;
      _merge(c);
      return true;
    }

    // 1) Cache
    if (!hasCatalog && !force && dir != null) {
      try {
        if (await load(const {})) notifyListeners();
      } catch (e, st) {
        ErrorLog.add(e, st, where: 'cache');
      }
    }

    // 2) Réseau
    if (hasCatalog) {
      refreshing = true;
    } else {
      loading = true;
    }
    notifyListeners();
    try {
      try {
        final st = await a.authenticate();
        if (api == a) status = st;
        offline = false;
      } catch (e) {
        offline = _noNet(e);
        if (!hasCatalog) rethrow;
      }
      final fresh = <String, Uint8List>{};
      await Future.wait([
        for (final e in _sections.entries) a.raw(e.key).then<void>((v) => fresh[e.value] = v).catchError((_) {}),
      ]);
      if (fresh.isNotEmpty) {
        await load(fresh);
        lastRefresh = DateTime.now();
      }
      if (!hasCatalog && api == a) loadError = "Le serveur n'a renvoyé aucun contenu.";
    } catch (e) {
      if (!hasCatalog && api == a) loadError = sansSecrets(e.toString());
    }
    loading = false;
    refreshing = false;
    notifyListeners();
  }

  // ---------------- Réglages ----------------
  Future<void> setPreferHls(bool v) async {
    preferHls = v;
    await _prefs.setBool('preferHls', v);
    notifyListeners();
  }

  Future<void> setUserAgent(String v) async {
    userAgent = v;
    api?.userAgent = v;
    await _prefs.setString('userAgent', v);
    notifyListeners();
  }

  Future<void> setAudioPref(String lang, String title) async {
    audioLang = lang;
    audioTitle = title;
    await _prefs.setString('audioLang', lang);
    await _prefs.setString('audioTitle', title);
    notifyListeners();
  }

  Future<void> setSubtitlePref(String lang) async {
    subtitleLang = lang;
    await _prefs.setString('subtitleLang', lang);
    notifyListeners();
  }

  Future<void> setHwDecode(bool v) async {
    hwDecode = v;
    await _prefs.setBool('hwDecode', v);
    notifyListeners();
  }

  Future<void> setBufferMb(int v) async {
    bufferMb = v;
    await _prefs.setInt('bufferMb', v);
    notifyListeners();
  }

  Future<void> setHideAdult(bool v) async {
    hideAdult = v;
    await _prefs.setBool('hideAdult', v);
    _applyFilter();
    notifyListeners();
  }

  Future<void> setFitMode(int v) async {
    fitMode = v;
    await _prefs.setInt('fitMode', v);
  }

  Future<void> addSearch(String q) async {
    final t = q.trim();
    if (t.length < 2) return;
    searchHistory.removeWhere((e) => e.toLowerCase() == t.toLowerCase());
    searchHistory.insert(0, t);
    if (searchHistory.length > 12) searchHistory = searchHistory.sublist(0, 12);
    await _prefs.setStringList('searchHistory', searchHistory);
  }

  Future<void> clearSearchHistory() async {
    searchHistory = [];
    await _prefs.remove('searchHistory');
    notifyListeners();
  }

  // ---------------- Favoris ----------------
  bool isFav(String key) => favorites.contains(key);

  Future<void> toggleFav(String key) async {
    if (!favorites.remove(key)) favorites.add(key);
    await _prefs.setStringList('fav|$_scope', favorites.toList());
    notifyListeners();
  }

  /// Reçu des autres appareils (synchro) : tout d'un coup, un seul rafraîchissement.
  Future<void> applySync({
    required Map<String, Map<String, dynamic>> progress,
    required Set<String> favorites,
    required Map<String, int> tastes,
    required List<UserList> lists,
    required List<int> recent,
  }) async {
    final before = jsonEncode([this.progress, this.favorites.toList(), this.tastes, this.lists.map((l) => l.toJson()).toList(), recentChannels]);
    this.progress = progress;
    this.favorites = favorites;
    this.tastes = tastes;
    this.lists = lists;
    recentChannels = recent;
    if (jsonEncode([progress, favorites.toList(), tastes, lists.map((l) => l.toJson()).toList(), recent]) == before) return;
    await _prefs.setString('progress|$_scope', jsonEncode(progress));
    await _prefs.setStringList('fav|$_scope', favorites.toList());
    await _prefs.setString('taste|$_scope', jsonEncode(tastes));
    await _prefs.setString('lists|$_scope', jsonEncode([for (final l in lists) l.toJson()]));
    await _prefs.setStringList('recent|$_scope', [for (final c in recent) '$c']);
    notifyListeners();
  }

  // ---------------- J'aime / pas pour moi ----------------
  Map<String, int> tastes = {}; // « movie:12 » -> 1 ou -1

  int taste(String key) => tastes[key] ?? 0;

  Future<void> setTaste(String key, int v) async {
    v == 0 ? tastes.remove(key) : tastes[key] = v;
    await _prefs.setString('taste|$_scope', jsonEncode(tastes));
    notifyListeners();
  }

  // ---------------- Listes à soi ----------------
  List<UserList> lists = [];

  Future<void> _saveLists() async {
    await _prefs.setString('lists|$_scope', jsonEncode([for (final l in lists) l.toJson()]));
    notifyListeners();
  }

  Future<UserList> addList(String name) async {
    final l = UserList('l${DateTime.now().microsecondsSinceEpoch}', name.trim().isEmpty ? 'Ma liste ${lists.length + 2}' : name.trim(), []);
    lists.add(l);
    await _saveLists();
    return l;
  }

  Future<void> renameList(UserList l, String name) async {
    if (name.trim().isEmpty) return;
    l.name = name.trim();
    await _saveLists();
  }

  Future<void> removeList(UserList l) async {
    lists.removeWhere((x) => x.id == l.id);
    await _saveLists();
  }

  Future<void> toggleInList(UserList l, String key) async {
    if (!l.keys.remove(key)) l.keys.insert(0, key);
    await _saveLists();
  }

  // ---------------- Chaînes récentes ----------------
  Future<void> pushRecentChannel(int id) async {
    recentChannels.remove(id);
    recentChannels.insert(0, id);
    if (recentChannels.length > 20) recentChannels = recentChannels.sublist(0, 20);
    await _prefs.setStringList('recent|$_scope', recentChannels.map((e) => '$e').toList());
  }

  Future<void> removeRecentChannel(int id) async {
    recentChannels.remove(id);
    await _prefs.setStringList('recent|$_scope', recentChannels.map((e) => '$e').toList());
    notifyListeners();
  }

  Future<void> clearRecentChannels() async {
    recentChannels = [];
    await _prefs.remove('recent|$_scope');
    notifyListeners();
  }

  // ---------------- Images paysage des films ----------------
  // La liste des films ne donne que l'affiche (portrait). L'image paysage n'arrive qu'avec
  // la fiche du film : on la garde pour avoir des bannières nettes (pas une affiche agrandie).
  Map<int, String>? _art;
  String get _artKey => 'movieArt|${current?.id}';
  Timer? _artSave;
  Map<int, String> get movieArt {
    if (_art != null) return _art!;
    try {
      final raw = _prefs.getString(_artKey) ?? (accounts.length <= 1 ? _prefs.getString('movieArt') : null);
      _art = raw == null
          ? {}
          : Map<String, dynamic>.from(jsonDecode(raw)).map((k, v) => MapEntry(int.parse(k), '$v'));
    } catch (_) {
      _art = {};
    }
    return _art!;
  }

  void rememberArt(int movieId, String url, {bool notify = false}) {
    if (url.isEmpty || movieArt[movieId] == url) return;
    movieArt[movieId] = url;
    if (movieArt.length > 1500) movieArt.remove(movieArt.keys.first);
    // Écrit une seule fois quand on arrête de parcourir (le fichier peut contenir 1500 images)
    _artSave?.cancel();
    _artSave = Timer(const Duration(seconds: 3), flushArt);
    if (notify) notifyListeners();
  }

  void flushArt() {
    if (_artSave == null) return;
    _artSave!.cancel();
    _artSave = null;
    _prefs.setString(_artKey, jsonEncode(movieArt.map((k, v) => MapEntry('$k', v))));
  }

  final Set<int> _artAsked = {};

  // Fiches de films déjà demandées (mémoire) : la fiche s'ouvre sans attendre si on vient
  // de s'arrêter sur le film à l'accueil, et on ne redemande jamais deux fois la même.
  final Map<int, MovieInfo> _infoCache = {};
  final Map<int, Future<MovieInfo?>> _infoReq = {};

  MovieInfo? cachedMovieInfo(int id) => _infoCache[id];

  Future<MovieInfo?> movieInfoCached(int id) {
    final hit = _infoCache[id];
    if (hit != null) return Future.value(hit);
    final a = api;
    if (a == null) return Future.value(null);
    return _infoReq[id] ??= () async {
      try {
        final i = await a.movieInfo(id);
        if (api != a) return i;
        _infoCache[id] = i;
        if (_infoCache.length > 200) _infoCache.remove(_infoCache.keys.first);
        rememberArt(id, i.backdrop);
        return i;
      } catch (_) {
        return null;
      } finally {
        _infoReq.remove(id);
      }
    }();
  }

  /// Va chercher en fond l'image paysage des films en cours (« Continuer à regarder »).
  Future<void> prefetchArt(Iterable<int> movieIds) async {
    final a = api;
    if (a == null) return;
    final todo = movieIds.where((id) => !movieArt.containsKey(id) && _artAsked.add(id)).take(12).toList();
    if (todo.isEmpty) return;
    var got = false;
    for (final id in todo) {
      try {
        final info = await a.movieInfo(id);
        if (api != a) return;
        if (info.backdrop.isNotEmpty) {
          rememberArt(id, info.backdrop);
          got = true;
        }
      } catch (_) {}
    }
    if (got) notifyListeners();
  }

  // ---------------- Reprise de lecture ----------------
  Map<String, dynamic>? progressFor(String key) => progress[key];

  bool isWatched(String key) => progress[key]?['done'] == true;

  Future<void> _saveProgressMap({bool notify = true}) async {
    if (progress.length > 400) {
      final sorted = progress.entries.toList()..sort((a, b) => asInt(a.value['at']).compareTo(asInt(b.value['at'])));
      for (final e in sorted.take(progress.length - 400)) {
        progress.remove(e.key);
      }
    }
    await _prefs.setString('progress|$_scope', jsonEncode(progress));
    if (notify) notifyListeners();
  }

  /// Durée sous laquelle un épisode est un court-métrage (« Je s'appelle Groot » : 4 minutes).
  static const shortEpisode = Duration(minutes: 10);

  /// Regardé jusqu'au bout, générique exclu : il prend bien plus de place dans un épisode très court.
  static bool isFinished(Duration pos, Duration dur, {required bool episode}) =>
      pos.inMilliseconds / dur.inMilliseconds > (episode && dur < shortEpisode ? 0.8 : 0.94);

  /// [notify] = false pendant la lecture (évite de reconstruire les écrans
  /// cachés derrière le lecteur toutes les 10 s).
  Future<void> saveProgress(String key, Duration pos, Duration dur, Map<String, dynamic> meta,
      {bool notify = true, bool ended = false}) async {
    if (dur.inSeconds < 60) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (ended || isFinished(pos, dur, episode: meta['type'] == 'episode')) {
      if (progress[key]?['done'] != true) unawaited(WatchLog.I.finished(key, meta));
      progress[key] = {...meta, 'pos': 0, 'dur': dur.inSeconds, 'done': true, 'at': now};
    } else if (pos.inSeconds > 20) {
      progress[key] = {...meta, 'pos': pos.inSeconds, 'dur': dur.inSeconds, 'done': false, 'at': now};
    } else {
      return;
    }
    await _saveProgressMap(notify: notify);
  }

  /// Épisode terminé : le suivant prend sa place dans « Continuer à regarder » (comme Netflix).
  Future<void> setUpNext(String key, Map<String, dynamic> meta, int durSecs) async {
    final old = progress[key];
    if (old?['done'] == true) return;
    progress[key] = {
      ...meta,
      'pos': math.max(1, asInt(old?['pos'])),
      'dur': old != null ? asInt(old['dur']) : (durSecs > 60 ? durSecs : 2700),
      'done': false,
      'at': DateTime.now().millisecondsSinceEpoch + 1,
    };
    await _saveProgressMap(notify: false);
  }

  Future<void> markWatched(String key, Map<String, dynamic> meta, bool watched) async {
    if (watched) {
      final old = progress[key] ?? {};
      progress[key] = {...old, ...meta, 'pos': 0, 'done': true, 'at': DateTime.now().millisecondsSinceEpoch};
    } else {
      progress.remove(key);
    }
    await _saveProgressMap();
  }

  Future<void> moveProgress(String from, String to, Map<String, dynamic> meta) async {
    final old = progress.remove(from);
    if (old != null) progress[to] = {...old, ...meta};
    await _saveProgressMap(notify: false);
  }

  Future<void> removeProgress(String key) async {
    progress.remove(key);
    await _saveProgressMap();
  }

  /// Retire une entrée de « Continuer à regarder » (pour une série : tous ses épisodes en cours).
  Future<void> removeFromContinue(String key, Map<String, dynamic> meta) async {
    final seriesId = meta['seriesId'];
    if (seriesId != null) {
      progress.removeWhere((k, v) => v['seriesId'] == seriesId && v['done'] != true);
    } else {
      progress.remove(key);
    }
    await _saveProgressMap();
  }

  List<MapEntry<String, Map<String, dynamic>>> get continueWatching {
    final list = progress.entries.where((e) => e.value['done'] != true && asInt(e.value['pos']) > 0).toList()
      ..sort((a, b) => asInt(b.value['at']).compareTo(asInt(a.value['at'])));
    // Une seule entrée par série (le dernier épisode vu)
    final seen = <String>{};
    final out = <MapEntry<String, Map<String, dynamic>>>[];
    for (final e in list) {
      final group = e.value['seriesId'] != null ? 'series:${e.value['seriesId']}' : e.key;
      if (seen.add(group)) out.add(e);
    }
    return out.take(20).toList();
  }
}
