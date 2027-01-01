import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/secrets.dart';
import '../core/app_state.dart';
import '../core/epg_cache.dart';
import '../core/errors.dart';
import '../core/fluidity.dart';
import '../core/kid_time.dart';
import '../core/launcher.dart';
import '../core/shelves.dart';
import '../core/segments.dart';
import '../core/spare.dart';
import '../core/subs_online.dart';
import '../core/tmdb.dart' show Tmdb, cleanTitle;
import '../core/cast.dart';
import '../core/cast_proxy.dart';
import '../core/downloads.dart';
import '../core/native.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../core/tv_link.dart';
import '../core/watch_log.dart';
import '../widgets/common.dart';
import '../widgets/snow.dart';
import '../widgets/panels.dart';
import '../widgets/pin_pad.dart';
import 'audio_out.dart';
import 'bedtime.dart';
import 'dual_screen.dart';
import 'relay.dart';
import 'smooth.dart';
import 'thumbs.dart';
import 'voice.dart';
import 'tracks.dart';

extension on PlayItem {
  /// Nom à l'écran, sans les étiquettes du serveur (« (MULTI) FHD »).
  String get shown => shortTitle(title);
}

class PlayerScreen extends StatefulWidget {
  final List<PlayItem> playlist;
  final int index;

  const PlayerScreen({super.key, required this.playlist, this.index = 0});

  /// Tests : vrai lecteur, sans affichage de l'image.
  static bool headless = false;

  /// Commandes et état donnés au téléphone (voir TvLink) tant que le lecteur est ouvert.
  static void Function(String what, double v)? remote;
  static TvState Function()? remoteState;

  /// Titre affiché sur la télécommande du téléphone.
  static String remoteTitle = '';

  static Route<void>? _route;
  static final _since = Stopwatch();

  static Future<void> open(BuildContext context, List<PlayItem> playlist, int index) {
    // Plusieurs OK pendant que le film s'ouvre (démarrage à froid) : un seul lecteur, pas deux l'un sur l'autre
    final now = _route;
    if (now != null && now.isActive && ModalRoute.of(context) != now && (now.isCurrent || _since.elapsed < const Duration(seconds: 4))) return now.popped;
    _since.reset();
    _since.start();
    final route = PageRouteBuilder<void>(
      pageBuilder: (_, __, ___) => PlayerScreen(playlist: playlist, index: index),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      transitionDuration: const Duration(milliseconds: 250),
    );
    _route = route;
    return Navigator.of(context).push(route);
  }

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _FitMode {
  final String name;
  final String hint;
  final IconData icon;
  const _FitMode(this.name, this.hint, this.icon);
}

const _fitModes = [
  _FitMode('Original', "Image entière, bandes noires si besoin", Icons.fit_screen_rounded),
  _FitMode('Remplir l\'écran', 'Zoome pour supprimer les bandes noires (coupe un peu les bords)', Icons.zoom_out_map_rounded),
  _FitMode('Étirer', "Déforme l'image pour remplir tout l'écran", Icons.open_in_full_rounded),
  _FitMode('Forcer 16:9', 'Pour les chaînes affichées trop étroites', Icons.crop_16_9_rounded),
  _FitMode('Forcer 4:3', 'Pour les vieux programmes', Icons.crop_din_rounded),
];

/// Icônes du lecteur natif : prises dans la même police que l'appli.
Map<String, IconData> _nativeIcons(IconData back, IconData forward) => {
      'back': back,
      'forward': forward,
      'play': Icons.play_arrow_rounded,
      'pause': Icons.pause_rounded,
      'subs': Icons.subtitles_outlined,
      'fit': Icons.aspect_ratio_rounded,
      'speed': Icons.speed_rounded,
      'next': Icons.skip_next_rounded,
      'check': Icons.check_rounded,
    };

enum _Ask { sleep, still, kids }

class _PlayerScreenState extends State<PlayerScreen> {
  late final Player player;
  VideoController? controller; // absent dans les tests
  late Future<void> _configured;
  final _subs = <StreamSubscription>[];

  late int index;
  PlayItem get item => _spare ?? widget.playlist[index];

  /// Autre version de la chaîne quand celle demandée ne répond pas.
  PlayItem? _spare;
  final _spareTried = <int>{};
  bool get isLive => item.kind == MediaKind.live;
  bool get hasNext => !isLive && index < widget.playlist.length - 1;

  // Robustesse
  int urlIndex = 0;
  int retries = 0;
  bool _retrying = false;
  bool reconnecting = false;
  String? fatalError;
  DateTime _lastProgressAt = DateTime.now();
  Duration _lastBuffer = Duration.zero;
  DateTime _openedAt = DateTime.now();
  Duration _lastPos = Duration.zero;
  Duration? _pendingSeek;
  /// Position voulue (reprise ou saut) tant qu'elle n'est pas vraiment atteinte : une relance y
  /// retourne au lieu de repartir du début.
  Duration? _wanted;
  DateTime _wantedAt = DateTime(2000);
  Duration? _reached; // position atteinte près de la cible : confirmée quand la lecture y avance vraiment
  /// Position sauvegardée à l'ouverture : jamais remplacée par le début du film tant qu'on ne l'a pas rejointe.
  Duration? _protect;
  int _wantedFails = 0;
  int _resumeLoop = 0;
  bool _loaded = false; // la vidéo affichée est bien celle de [item] (faux pendant un changement)
  Relay? _relay;
  int _gen = 0; // change à chaque nouveau contenu : annule les reconnexions en cours
  ScrollController? _channelScroll;
  Timer? _watchdog;
  Timer? _saveTimer;

  // UI
  bool controlsVisible = true;
  Timer? _hideTimer;
  int fitIndex = AppState.I.fitMode.clamp(0, 4);
  bool casting = false;
  bool showChannels = false;
  bool _nearEnd = false;
  bool _nextDismissed = false;
  bool _tracksApplied = false;
  List<EpgEntry> epg = [];
  String? _toast;
  Timer? _toastTimer;
  int _tapSide = 0; // -1 gauche, 1 droite (double tap)
  Timer? _tapTimer;
  double _tapDownX = 0;
  Duration? _seekTarget;
  Timer? _seekTimer;

  // Passer l'intro / le récap / le générique
  List<Segment> _segs = [];
  bool _segsLoading = false;
  Segment? _activeSeg;
  final Set<String> _autoSkipped = {};
  // Apprentissage : sauts faits à la main au début d'un épisode
  DateTime _ignoreJumpUntil = DateTime(2000);
  Duration? _jumpFrom, _jumpEnd;
  DateTime _jumpLast = DateTime(2000);
  // Épisode suivant : compte à rebours pendant le générique
  int? _countdown;
  Timer? _countTimer;
  bool _creditsShown = false;
  // Zapping : la chaîne visée s'affiche dans un bandeau, elle se lance quand on s'arrête
  int? _zapIndex;
  Timer? _zapTimer;
  Duration? _castFrom, _castLength;

  // Hors du parcours : il couvre tout l'écran, et son centre passait pour le bouton le plus proche
  // (→ depuis « Audio & sous-titres » sur TV : la sélection s'y perdait sans pouvoir revenir)
  final rootFocus = FocusNode(debugLabel: 'player-root', skipTraversal: true);
  final playFocus = FocusNode(debugLabel: 'player-play');
  final seekFocus = FocusNode(debugLabel: 'player-seek');
  final actionFocus = FocusNode(debugLabel: 'player-action');

  /// Action du moment (Passer l'intro / Épisode suivant), mise en avant partout.
  bool get _nextOffered => (_nearEnd || _countdown != null || _creditsShown) && !_nextDismissed && hasNext;
  bool get _hasAction => !isLive && !casting && (_activeSeg != null || _nextOffered);
  String get _actionLabel => _activeSeg != null ? _activeSeg!.label : 'Épisode suivant';
  void _doAction() {
    if (_activeSeg != null) {
      _skip(_activeSeg!);
    } else if (_nextOffered) {
      _playNext();
    }
  }
  // Télécommande : les contrôles sont rangés en lignes (haut, centre, barre, options).
  // ↑/↓ passe d'une ligne à l'autre (en revenant sur le dernier bouton utilisé), ←/→ reste dans la ligne.
  final _rowTop = FocusNode(debugLabel: 'ligne-haut', canRequestFocus: false, skipTraversal: true);
  final _rowCenter = FocusNode(debugLabel: 'ligne-centre', canRequestFocus: false, skipTraversal: true);
  final _rowSeek = FocusNode(debugLabel: 'ligne-barre', canRequestFocus: false, skipTraversal: true);
  final _rowChips = FocusNode(debugLabel: 'ligne-options', canRequestFocus: false, skipTraversal: true);
  final _lastInRow = <FocusNode, FocusNode>{};

  // Sur TV, pas de bouton Retour dans le parcours (touche Retour de la télécommande) :
  // plus de sortie du film par erreur en appuyant sur ↑ puis OK.
  List<FocusNode> get _rows => [if (!Native.isTv) _rowTop, _rowCenter, if (!isLive) _rowSeek, _rowChips];

  void _focusRow(FocusNode row) {
    final last = _lastInRow[row];
    // (toujours dans la ligne : un bouton redessiné entre-temps ne peut plus être sélectionné)
    if (last != null && row.traversalDescendants.contains(last)) {
      last.requestFocus();
      return;
    }
    if (row == _rowCenter) {
      playFocus.requestFocus();
      return;
    }
    if (row == _rowChips && _hasAction && actionFocus.context != null) {
      actionFocus.requestFocus();
      return;
    }
    final first = row.traversalDescendants.where((n) => n.canRequestFocus && n.context != null).firstOrNull;
    first?.requestFocus();
  }

  KeyEventResult _rowKey(FocusNode row, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k != LogicalKeyboardKey.arrowUp && k != LogicalKeyboardKey.arrowDown) return KeyEventResult.ignored;
    _scheduleHide();
    final cur = FocusManager.instance.primaryFocus;
    if (cur != null) _lastInRow[row] = cur;
    final rows = _rows;
    final i = rows.indexOf(row);
    final j = i + (k == LogicalKeyboardKey.arrowDown ? 1 : -1);
    if (i < 0 || j < 0 || j >= rows.length) return KeyEventResult.handled; // bord : on reste
    _focusRow(rows[j]);
    return KeyEventResult.handled;
  }

  Widget _row(FocusNode node, Widget child) => Focus(
        focusNode: node,
        onKeyEvent: (_, e) => _rowKey(node, e),
        child: FocusTraversalGroup(child: child),
      );

  @override
  void initState() {
    super.initState();
    Snow.melt(); // un film se lance : la neige du fond de Noël repart de zéro
    Fluidity.busy++;
    index = widget.index;
    PlayerScreen.remote = _remote;
    PlayerScreen.remoteState = _remoteState;
    Native.pipReady(true);
    Native.pip.addListener(_pipChanged);
    player = Player(
      configuration: PlayerConfiguration(
        title: 'UTOPIA',
        bufferSize: AppState.I.bufferMb * 1024 * 1024,
        logLevel: MPVLogLevel.warn, // les refus du serveur n'arrivent qu'à ce niveau
      ),
    );
    if (!PlayerScreen.headless) {
      controller = VideoController(
        player,
        configuration: VideoControllerConfiguration(enableHardwareAcceleration: AppState.I.hwDecode, hwdec: _decoder == 1 ? _decoders[1].key : null),
      );
    }
    _configured = _configureNative();

    _subs.add(player.stream.position.listen(_onPosition));
    _subs.add(player.stream.duration.listen((d) {
      _loaded = d > Duration.zero;
      _wantedAt = DateTime.now();
      if (_pendingSeek != null && d > Duration.zero) {
        final target = _pendingSeek!;
        _pendingSeek = null;
        if (target < d - const Duration(seconds: 10)) {
          _ensureResumed(target, _gen);
        } else {
          _wanted = null;
        }
      }
      if (d > Duration.zero && !_segsLoading && _segs.isEmpty) _loadSegments(d);
      if (d > Duration.zero) Timer(const Duration(milliseconds: 400), _matchScreen);
    }));
    _subs.add(player.stream.playing.listen((p) {
      if (!mounted) return;
      if (p) {
        // Temps d'écran déjà fini pendant l'ouverture : le film ne démarre pas derrière le message
        if (_ask == _Ask.kids) return unawaited(player.pause());
        _lastProgressAt = DateTime.now();
        _scheduleHide();
      } else {
        _hideTimer?.cancel();
        _saveProgress(); // pause, ou appli mise de côté : rien n'est perdu si elle est fermée
      }
      setState(() {});
    }));
    _subs.add(player.stream.tracks.listen(_applyPreferredTracks));
    // Le cache qui se remplit = la connexion vit : pas de reconnexion pendant un chargement
    // lent (partage de connexion, 4G), sinon chaque relance repart de zéro et rien ne démarre.
    _subs.add(player.stream.buffer.listen((b) {
      if (b > _lastBuffer) _lastProgressAt = DateTime.now();
      _lastBuffer = b;
    }));
    _subs.add(player.stream.error.listen((e) {
      debugPrint('[UTOPIA] erreur lecteur: ${sansSecrets(e)}');
      // Échec d'ouverture = on relance tout de suite ; sinon seulement si rien n'avance
      // (sauf si le film avance : c'est alors un fichier annexe, comme des sous-titres introuvables)
      final openFailed = (e.toLowerCase().contains('failed to open') || e.toLowerCase().contains('http error')) &&
          !(_loaded && _lastPos > Duration.zero && DateTime.now().difference(_lastProgressAt) < const Duration(seconds: 4));
      // Films / séries : un message d'erreur pendant le chargement n'est pas une panne
      final quiet = isLive ? const Duration(seconds: 3) : const Duration(seconds: 12);
      if (openFailed || DateTime.now().difference(_lastProgressAt) > quiet) {
        _recover(e);
      }
    }));
    // Saut refusé par le serveur (une seule connexion autorisée) : on passe par le relais
    _subs.add(player.stream.log.listen((l) {
      if (isLive || _wanted == null || _useRelay || !_refused.hasMatch(l.text)) return;
      _recover('Saut refusé par le serveur');
    }));
    _subs.add(player.stream.completed.listen((done) {
      if (!done || _retrying || casting || _inNative) return;
      // Fin de l'épisode précédent annoncée en retard : le nouveau vient d'être ouvert
      if (!_loaded && DateTime.now().difference(_openedAt) < const Duration(seconds: 3)) return;
      if (isLive) {
        _recover('Le flux s\'est arrêté');
        return;
      }
      final dur = player.state.duration;
      final pos = player.state.position;
      // (les replays n'annoncent pas toujours leur durée : la fin du fichier est alors la vraie fin)
      final reallyEnded = dur > Duration.zero
          ? pos >= dur - const Duration(seconds: 15)
          : item.meta['type'] == 'replay' && pos > const Duration(minutes: 1);
      if (!reallyEnded) {
        _recover('Lecture interrompue');
      } else if (Bedtime.afterThis) {
        _saveProgress(notify: true);
        _sleepNow();
      } else if (hasNext && AppState.I.autoNext) {
        _autoNext();
      } else {
        _saveProgress(notify: true);
        if (mounted && _loaded) Navigator.of(context).maybePop();
      }
    }));

    _watchdog = Timer.periodic(const Duration(seconds: 2), (_) {
      _checkBedtime();
      _checkStall();
    });
    _thumbTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _fillThumbs();
      _matchScreen();
      _checkSmooth();
    });
    _saveTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      casting ? _saveCast() : _saveProgress();
      if (casting ? CastController.I.isPlaying : player.state.playing && _loadedOrLive && !player.state.buffering) {
        unawaited(WatchLog.I.watched(item.key, item.title, item.image, item.meta, 10));
      }
      _refreshEpg();
      _checkKids();
    });
    _checkKids();

    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);

    _openCurrent();
    _scheduleHide();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) playFocus.requestFocus();
    });
  }

  /// Style des sous-titres (réglable depuis le lecteur, appliqué tout de suite).
  double _subDelay = 0;
  Map<String, String> _subProps() {
    final s = AppState.I;
    return {
      'sub-scale': (s.subSize / 100).toStringAsFixed(2),
      'sub-border-style': s.subBackground ? 'opaque-box' : 'outline-and-shadow',
      'sub-back-color': s.subBackground ? '#B3000000' : '#00000000',
      'sub-color': s.subColor == 1 ? '#FFE14D' : '#FFFFFF',
      'sub-pos': '${s.subPos}',
      'sub-delay': _subDelay.toStringAsFixed(2),
      // Sous-titres stylés (ASS) : la taille suit toujours, la couleur / le fond seulement si on les a changés
      'sub-ass-override': s.subColor == 1 || s.subBackground ? 'force' : 'scale',
    };
  }

  Future<void> _applySubStyle() async {
    for (final e in _subProps().entries) {
      try {
        await (player.platform as dynamic).setProperty(e.key, e.value);
      } catch (_) {}
    }
  }

  Future<void> _openSubStyle() async {
    _hideTimer?.cancel();
    final s = AppState.I;
    var again = true;
    while (again && mounted) {
      again = false;
      void set(Future<void> Function() f) {
        again = true;
        f().then((_) => _applySubStyle());
      }

      String delay(double d) => d == 0 ? 'Aucun' : '${d > 0 ? '+' : ''}${d.toStringAsFixed(1).replaceAll('.', ',')} s';
      await showPanel(
        context,
        title: 'Style des sous-titres',
        subtitle: 'Appliqué tout de suite, gardé pour les prochaines vidéos',
        columns: true,
        sections: [
          PanelSection('Taille', [
            for (final e in AppState.subSizes)
              PanelOption(label: e.value, selected: s.subSize == e.key, onTap: () => set(() => s.setOpt('subSize', e.key))),
          ]),
          PanelSection('Couleur et fond', [
            PanelOption(label: 'Blanc', selected: s.subColor == 0, onTap: () => set(() => s.setOpt('subColor', 0))),
            PanelOption(label: 'Jaune', selected: s.subColor == 1, onTap: () => set(() => s.setOpt('subColor', 1))),
            PanelOption(
                label: 'Fond noir',
                sublabel: s.subBackground ? 'Activé' : 'Désactivé',
                selected: s.subBackground,
                onTap: () => set(() => s.setOpt('subBackground', !s.subBackground))),
          ]),
          PanelSection('Position', [
            for (final e in const [MapEntry(100, 'Tout en bas'), MapEntry(92, 'Un peu plus haut'), MapEntry(82, 'Plus haut')])
              PanelOption(label: e.value, selected: s.subPos == e.key, onTap: () => set(() => s.setOpt('subPos', e.key))),
          ]),
          PanelSection('Décalage (${delay(_subDelay)})', [
            PanelOption(label: 'En avance de 0,5 s', sublabel: 'Les sous-titres arrivent trop tard', selected: false,
                onTap: () => set(() async => _subDelay -= 0.5)),
            PanelOption(label: 'En retard de 0,5 s', sublabel: 'Les sous-titres arrivent trop tôt', selected: false,
                onTap: () => set(() async => _subDelay += 0.5)),
            PanelOption(label: 'Remettre à zéro', selected: _subDelay == 0, onTap: () => set(() async => _subDelay = 0)),
          ]),
        ],
      );
    }
    if (mounted) _showControls();
  }

  Future<void> _configureNative() async {
    final props = <String, String>{
      'user-agent': AppState.I.userAgent,
      'network-timeout': '20',
      // Reconnexion automatique côté réseau (coupures, serveurs Xtream instables)
      'stream-lavf-o': 'reconnect=1,reconnect_streamed=1,reconnect_delay_max=4',
      'cache': 'yes',
      'demuxer-readahead-secs': '30',
      // Démarrage plus rapide des chaînes
      'demuxer-lavf-analyzeduration': '2',
      'cache-pause-initial': 'no',
      'cache-pause-wait': '1.5',
      'demuxer-max-back-bytes': '${32 * 1024 * 1024}',
      ..._subProps(),
      // Image dessinée au plus simple pour les puces graphiques des TV, et rien d'écrit sur leur mémoire (lente)
      if (Platform.isAndroid) ...{
        ..._ahead(_decoder == 1),
        'cscale': 'bilinear', 'dither-depth': 'no', 'deband': 'no', 'cache-on-disk': 'no', //
      },
      if (PlayerScreen.headless) ...{'vid': 'auto', 'ao': 'null'},
    };
    for (final e in props.entries) {
      try {
        await (player.platform as dynamic).setProperty(e.key, e.value);
      } catch (err) {
        debugPrint('[UTOPIA] propriété ${e.key} ignorée: $err');
      }
    }
    await Voice.apply(player);
  }

  /// Vérifie que la lecture a vraiment repris au bon endroit, une fois lancée (jamais pendant le
  /// chargement : chaque saut relancerait le téléchargement sur une connexion lente).
  Future<void> _ensureResumed(Duration target, int gen) async {
    final loop = ++_resumeLoop;
    final deadline = DateTime.now().add(const Duration(seconds: 90));
    var tries = 0, bounced = 0;
    DateTime? arrived;
    while (DateTime.now().isBefore(deadline)) {
      _ignoreJumpUntil = DateTime.now().add(const Duration(seconds: 10));
      await Future.delayed(const Duration(milliseconds: 300));
      if (!mounted || gen != _gen || casting || loop != _resumeLoop) return;
      final st = player.state;
      if (_wanted == null) {
        // Arrivé, mais le moteur peut encore retomber à 0 juste après : on surveille 15 s de plus
        // (un saut demandé à la main arrête cette boucle)
        final since = arrived ??= DateTime.now();
        if (DateTime.now().difference(since) < const Duration(seconds: 15)) {
          if (bounced < 5 && target > _near * 2 && st.playing && st.position < _near) {
            bounced++;
            arrived = null;
            _want(target);
            _protect = target;
            await player.seek(target);
            await Future.delayed(const Duration(seconds: 1));
          }
          continue;
        }
        final how = [if (bounced > 0) 'retour à 0 corrigé $bounced fois', if (_useRelay) 'par le relais'].join(', ');
        return _logResume('OK à ${fmtDuration(st.position)}${how.isEmpty ? '' : ' ($how)'}');
      }
      if (st.position >= target - _near) continue; // au bon endroit, pas encore confirmé
      if (_reached != null && bounced < 5) {
        // On y était, et le lecteur est reparti au début tout seul : on y retourne aussitôt
        bounced++;
        _reached = null;
        await player.seek(target);
        await Future.delayed(const Duration(seconds: 1));
        continue;
      }
      if (st.buffering || !st.playing || st.position <= Duration.zero) continue;
      if (tries++ >= 2) {
        if (_local == null && !_useRelay) {
          _recover('Reprise impossible');
          return;
        }
        // Même le relais n'y arrive pas : on laisse la lecture, sans perdre la position sauvegardée
        Relay.hosts.remove(Uri.tryParse(_url)?.host);
        _wanted = null;
        _protect ??= target;
        _logResume('ÉCHEC, le serveur refuse ${fmtDuration(target)}');
        _flash('Le serveur refuse de reprendre à ${fmtDuration(target)}');
        return;
      }
      await player.seek(target);
      await Future.delayed(const Duration(seconds: 3));
    }
  }

  void _logResume(String m) => ErrorLog.add('ℹ︎ Reprise « ${item.title} » : $m', null, where: 'lecteur');

  static const _near = Duration(seconds: 15);
  static final _refused = RegExp(r'http error [45]\d\d|seek failed|failed to seek', caseSensitive: false);

  String? _local; // le film est sur le téléphone : pas besoin du serveur
  bool _held = false;

  /// Lecture en ligne : les téléchargements laissent la connexion. Depuis le téléphone : ils continuent.
  Future<void> _takeLine() async {
    if (_local != null) {
      if (_held) Downloads.I.release();
      _held = false;
    } else if (!_held) {
      _held = true;
      if (Downloads.I.hold()) await Future<void>.delayed(const Duration(milliseconds: 1200));
    }
  }

  String get _url => _local ?? item.urls[urlIndex % item.urls.length];
  bool get _useRelay => !isLive && _local == null && Relay.hosts.contains(Uri.tryParse(_url)?.host);

  void _want(Duration? target) {
    _wanted = target;
    _wantedAt = DateTime.now();
    _reached = null;
    _wantedFails = 0;
  }

  /// Saut demandé par l'utilisateur (télécommande, barre, intro…).
  void _seekTo(Duration target) {
    _seekTimer?.cancel();
    _seekTarget = null;
    _resumeLoop++;
    _protect = null;
    _want(target);
    _thumbs?.done();
    player.seek(target);
  }

  /// Ouvre le flux, en démarrant directement à la position voulue si besoin.
  Future<void> _openMedia() async {
    final gen = _gen;
    await _takeLine();
    if (!mounted || gen != _gen) return;
    var url = _url;
    _dropThumbs();
    _smooth.reset();
    _relay?.close();
    _relay = null;
    if (!isLive && _local == null && Thumbs.single) Relay.hosts.add(Uri.tryParse(_url)?.host ?? '');
    if (_useRelay) {
      try {
        final r = await Relay.start(url, AppState.I.userAgent);
        if (!mounted || gen != _gen) return r.close();
        url = (_relay = r).url;
      } catch (e) {
        _logResume('relais indisponible ($e)');
      }
    }
    final at = _pendingSeek;
    await player.open(Media(
      url,
      httpHeaders: {'User-Agent': AppState.I.userAgent},
      start: !isLive && at != null && at > const Duration(seconds: 5) ? at : null,
    ));
  }

  // ---------- Aperçus en image
  Thumbs? _thumbs;
  Timer? _thumbTimer;

  Thumbs? get _seekThumbs {
    if (isLive || casting || !AppState.I.seekThumbs || !(_loaded || _inNative) || _useRelay && _relay == null) return null;
    return _thumbs ??= Thumbs(_url, _relay);
  }

  void _dropThumbs() {
    final t = _thumbs;
    _thumbs = null;
    if (t == null) return;
    // La barre lâche l'image avant qu'elle soit libérée
    t.done();
    if (mounted) setState(() {});
    Timer(const Duration(milliseconds: 300), t.dispose);
  }

  /// Film bien lancé, avec de l'avance : on prépare les aperçus sans que ça se sente.
  void _fillThumbs() {
    if (casting || _inNative || !_loaded || seekPreview.value != null || player.state.buffering) return;
    // Chaque aperçu fait décoder des images par le processeur : sur une TV, ou si le film perd déjà des
    // images, on ne les prépare qu'en pause (en avançant, ils arrivent toujours à la demande)
    if (player.state.playing ? Native.isTv || AppState.I.lite || AppState.I.opt('thumbsHeavy', false) : !Native.isTv) return;
    if (player.state.position < const Duration(seconds: 5) || DateTime.now().difference(_openedAt) < const Duration(seconds: 10)) return;
    if (player.state.buffer - player.state.position < const Duration(seconds: 12)) return;
    _seekThumbs?.fill(player.state.position, player.state.duration);
  }

  // ---------- Fluidité de l'image
  final _smooth = Smooth();
  bool _smoothing = false;
  double? _lostBefore; // avant d'avoir changé de décodage

  Future<double> _fps() async {
    for (final k in const ['container-fps', 'estimated-vf-fps']) {
      final v = double.tryParse(await _prop(k)) ?? 0;
      if (v > 1 && v < 130) return v;
    }
    return 0;
  }

  // Fréquence de la TV calée sur la vidéo
  double _matched = 0; // images/s pour lesquelles l'écran est déjà réglé
  bool _matching = false, _screenChanged = false;
  double _screenHz = 0;

  Future<void> _matchScreen() async {
    if (!mounted || !Native.isTv || _matching || casting || _inNative || !AppState.I.opt('matchScreen', true)) return;
    _matching = true;
    try {
      final fps = await _fps();
      if (!mounted || fps <= 0 || (fps - _matched).abs() < .02) return;
      final m = await Native.screenModes();
      if (!mounted || m == null) return;
      _matched = fps;
      final to = bestScreen(fps, m.$1, m.$2);
      _screenHz = m.$2[to ?? m.$1] ?? 0;
      if (to == null) return;
      _screenChanged = true;
      await Native.screenMode(to);
      _smooth.reset(); // le temps du changement ne compte pas
    } finally {
      _matching = false;
    }
  }

  /// Compte les images perdues ; si ça saccade, on allège d'abord ce qui tourne à côté, puis on essaie
  /// l'autre façon de décoder et on garde la meilleure.
  Future<void> _checkSmooth() async {
    if (_smoothing || casting || _inNative || !player.state.playing || player.state.buffering || _seekTarget != null) return;
    _smoothing = true;
    try {
      final gen = _gen, vo = int.tryParse(await _prop('frame-drop-count')) ?? 0, dec = int.tryParse(await _prop('decoder-frame-drop-count')) ?? 0;
      final fps = await _fps();
      if (!mounted || gen != _gen) return;
      final before = _lostBefore, bad = _smooth.add(vo + dec, player.state.position, fps);
      if (!bad) return;
      final lost = _smooth.lost, how = await _smoothInfo();
      if (!mounted || gen != _gen) return;
      _logPicture('saccades : $how (${await _videoInfo()})');
      if (!Native.isTv && !AppState.I.opt('thumbsHeavy', false)) {
        unawaited(AppState.I.setOpt('thumbsHeavy', true));
        return _dropThumbs();
      }
      if (!Platform.isAndroid || !AppState.I.hwDecode || _decoder > 1) return;
      if (before == null && lost > .08 && !AppState.I.opt('decoderTried', false)) {
        _lostBefore = lost;
        unawaited(AppState.I.setOpt('decoderTried', true)); // une fois par appareil
        _smooth.reset();
        await _setDecoder(1 - _decoder);
        unawaited(AppState.I.setOpt('smoothDecoder', _decoder == 1));
      } else if (before != null && before > 0 && lost > before * .8) {
        _lostBefore = 0; // pas mieux : on revient, et on n'y touche plus
        _smooth.reset();
        await _setDecoder(1 - _decoder);
        unawaited(AppState.I.setOpt('smoothDecoder', _decoder == 1));
      }
    } finally {
      _smoothing = false;
    }
  }

  Future<String> _smoothInfo() async {
    final fps = await _fps(), hw = await _prop('hwdec-current');
    return [
      if (fps > 0) '${fps.toStringAsFixed(fps == fps.roundToDouble() ? 0 : 2).replaceAll('.', ',')} images/s',
      if (_screenHz > 0) 'écran ${_screenHz.round()} Hz',
      '${(_smooth.lost * 100).round()} % perdues (pire ${(_smooth.worst * 100).round()} %)',
      hw.isEmpty || hw == 'no' ? 'sans la puce vidéo' : hw == 'mediacodec-copy' ? 'puce vidéo, compatible' : 'puce vidéo',
    ].join(' · ');
  }

  /// [force] : lecteur UTOPIA, sans rien proposer.
  Future<void> _openCurrent({bool force = false, PlayItem? instead}) async {
    await _configured;
    if (!mounted) return;
    _spare = instead;
    _onlineSub = '';
    if (instead == null) _spareTried.clear();
    _gen++;
    _local = isLive ? null : Downloads.I.local(item.key);
    _retrying = false;
    urlIndex = 0;
    retries = 0;
    _tracksApplied = false;
    _nextDismissed = false;
    _nearEnd = false;
    _segs = [];
    _segsLoading = false;
    _activeSeg = null;
    _autoSkipped.clear();
    _jumpFrom = null;
    _countTimer?.cancel();
    // Avance rapide encore en attente : elle visait l'épisode d'avant
    _seekTimer?.cancel();
    _seekTarget = null;
    seekPreview.value = null;
    _countdown = null;
    _creditsShown = false;
    fatalError = null;
    reconnecting = false;
    epg = [];
    _pendingSeek = _protect = null;
    _loaded = false;
    _want(null);
    _resumeLoop++;
    if (!isLive) {
      final p = AppState.I.progressFor(item.key);
      if (p != null && p['done'] != true && asInt(p['pos']) > 20) {
        final at = _pendingSeek = _protect = Duration(seconds: asInt(p['pos']));
        _want(at);
        _flash('Reprise à ${fmtDuration(at)}');
      }
    }
    _lastPos = Duration.zero;
    _lastBuffer = Duration.zero;
    _lastProgressAt = DateTime.now();
    _openedAt = DateTime.now();
    _blind = 0;
    _pictureChecked = false;
    setState(() {});
    if (_forNative && !force) return _openNative();
    await _openMedia();
    if (isLive && item.streamId != null) {
      AppState.I.pushRecentChannel(item.streamId!);
      _loadEpg();
    }
  }

  /// Chaîne regardée longtemps : le programme affiché suit l'heure, et la suite est redemandée à temps.
  DateTime _epgAt = DateTime(2000);
  void _refreshEpg() {
    if (!isLive || casting) return;
    if (controlsVisible) setState(() {});
    if (epg.where((e) => e.end.isAfter(DateTime.now())).length > 1) return;
    if (DateTime.now().difference(_epgAt) < const Duration(minutes: 10)) return;
    _loadEpg();
  }

  Future<void> _loadEpg() async {
    _epgAt = DateTime.now();
    final id = item.streamId;
    final api = AppState.I.api;
    if (id == null || api == null) return;
    final list = await api.shortEpg(id);
    if (mounted && item.streamId == id && (list.isNotEmpty || epg.isEmpty)) setState(() => epg = list);
  }

  bool get _isEpisode => item.meta['type'] == 'episode';

  Future<void> _loadSegments(Duration dur) async {
    // Chargé même si « passer l'intro » est désactivé : le générique sert à l'épisode suivant
    if (!_isEpisode) return;
    final x = Launcher.findSeries(asInt(item.meta['seriesId']));
    if (x == null) return;
    _segsLoading = true;
    final key = item.key;
    try {
      final list = await Segments.forEpisode(
        series: x,
        season: asInt(item.meta['season']),
        episode: asInt(item.meta['ep']),
        duration: dur,
      );
      if (mounted && item.key == key) setState(() => _segs = list);
    } catch (_) {}
  }

  void _trackSegments(Duration pos) {
    final dur = player.state.duration;
    if (_segs.isEmpty || dur <= Duration.zero) return;
    Segment? active;
    for (final g in _segs) {
      // Intro apprise : elle peut commencer un peu plus tôt ou plus tard selon l'épisode
      final inside = g.learned
          ? pos >= g.start - const Duration(seconds: 20) && pos < (g.end ?? dur) - const Duration(seconds: 3)
          : g.contains(pos, dur);
      if (inside) active = g;
    }
    // « Passer l'intro » désactivé : on ne garde que le générique (épisode suivant)
    if (AppState.I.skipMode == 2 && active?.kind != 'credits') active = null;
    // Retour en arrière avant le générique : plus de compte à rebours
    if (_creditsShown && active?.kind != 'credits') {
      _countTimer?.cancel();
      if (mounted) {
        setState(() {
          _creditsShown = false;
          _countdown = null;
        });
      }
    }
    // Générique de fin : on propose l'épisode suivant
    if (active?.kind == 'credits') {
      if (!_creditsShown && hasNext && !_nextDismissed) {
        _creditsShown = true;
        _startCountdown();
      }
      active = null;
    }
    if (active != null && AppState.I.skipMode == 1 && !_autoSkipped.contains(active.kind)) {
      _autoSkipped.add(active.kind);
      _skip(active);
      return;
    }
    if (active?.kind != _activeSeg?.kind || active?.start != _activeSeg?.start) {
      if (mounted) setState(() => _activeSeg = active);
    }
  }

  void _skip(Segment g) {
    if (!mounted) return;
    final end = g.end ?? player.state.duration;
    _ignoreJumpUntil = DateTime.now().add(const Duration(seconds: 4));
    _seekTo(end);
    _autoSkipped.add(g.kind);
    setState(() => _activeSeg = null);
    _flash(g.kind == 'recap' ? 'Récap passé' : 'Intro passée');
  }

  /// Si tu sautes l'intro toi-même, on retient où elle finit pour les autres épisodes.
  void _learnJump(Duration pos, Duration delta) {
    if (!_isEpisode || player.state.duration < AppState.shortEpisode || AppState.I.skipMode == 2 || _segs.any((g) => g.kind == 'intro' && !g.learned)) return;
    final now = DateTime.now();
    if (now.isBefore(_ignoreJumpUntil) || now.difference(_openedAt) < const Duration(seconds: 5)) return;
    if (delta > const Duration(seconds: 3)) {
      if (_jumpFrom == null || now.difference(_jumpLast) > const Duration(seconds: 2)) _jumpFrom = pos - delta;
      _jumpEnd = pos;
      _jumpLast = now;
    } else if (delta < const Duration(seconds: -3)) {
      _jumpFrom = null;
    } else if (_jumpFrom != null && _jumpEnd != null && pos - _jumpEnd! > const Duration(seconds: 20)) {
      final from = _jumpFrom!, to = _jumpEnd!;
      _jumpFrom = null;
      final len = to - from;
      if (from < const Duration(minutes: 10) && len >= const Duration(seconds: 20) && len <= const Duration(minutes: 4)) {
        Segments.learn(asInt(item.meta['seriesId']), from, to);
      }
    }
  }

  void _startCountdown() {
    _countTimer?.cancel();
    if (!AppState.I.autoNext) {
      setState(() => _countdown = null);
      return;
    }
    setState(() => _countdown = AppState.I.autoNextDelay);
    _countTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (!player.state.playing) return; // en pause : on attend
      final c = (_countdown ?? 0) - 1;
      if (c <= 0) {
        t.cancel();
        if (_loaded) Bedtime.afterThis ? _sleepNow() : _autoNext();
      } else {
        setState(() => _countdown = c);
      }
    });
  }

  void _onPosition(Duration pos) {
    if (!isLive) _trackWanted(pos);
    if (!isLive && pos != _lastPos) {
      _learnJump(pos, pos - _lastPos);
      _trackSegments(pos);
    }
    if (pos != _lastPos) {
      _lastPos = pos;
      _lastProgressAt = DateTime.now();
      if (reconnecting && mounted) setState(() => reconnecting = false);
      if (retries > 0 && DateTime.now().difference(_openedAt) > const Duration(seconds: 25)) retries = 0;
    }
    if (!isLive) {
      final dur = player.state.duration;
      final near = hasNext && dur > const Duration(minutes: 2) && dur - pos <= const Duration(seconds: 35);
      if (near != _nearEnd && mounted) setState(() => _nearEnd = near);
    }
  }

  /// Position voulue atteinte pour de bon (le film a avancé de 2 s sur place) : on peut l'oublier.
  /// Une position simplement affichée ne suffit pas : sur Android, le moteur vidéo peut encore
  /// revenir à 0 pendant l'écran noir du départ.
  void _trackWanted(Duration pos) {
    if (!player.state.playing || player.state.buffering) return;
    final now = DateTime.now(), w = _wanted, p = _protect;
    if (w != null) {
      if (pos < w - _near || p == null && pos > w + const Duration(minutes: 1)) {
        // Saut abandonné par le lecteur sans erreur : on n'y retourne plus
        if (p == null && now.difference(_wantedAt) > const Duration(seconds: 20)) _wanted = null;
      } else if (pos - (_reached ??= pos) >= const Duration(seconds: 2)) {
        _wanted = _protect = null;
      }
    } else if (p != null && pos >= p) {
      _protect = null;
    }
  }

  // ---------- Son sans image ----------
  /// Façons de décoder l'image, essayées l'une après l'autre quand rien ne s'affiche.
  static const _decoders = [
    MapEntry('auto-safe', 'Automatique'),
    MapEntry('mediacodec-copy', 'Compatible'),
    MapEntry('no', 'Sans la puce vidéo'),
  ];
  /// « Compatible » d'office si c'est ce qui a rendu les films fluides sur cet appareil.
  int _decoder = !Platform.isAndroid || !AppState.I.hwDecode ? 0 : AppState.I.opt('smoothDecoder', false) ? 1 : 0;
  int _blind = 0; // contrôles de suite où le son avance sans aucune image
  Duration _blindPos = Duration.zero;
  bool _pictureChecked = false;

  Future<String> _prop(String name) async {
    try {
      return '${await (player.platform as dynamic).getProperty(name) ?? ''}';
    } catch (_) {
      return '';
    }
  }

  /// « HEVC · 3840×2160 · 10 bits », tel que le fichier l'annonce.
  Future<String> _videoInfo() async {
    final codec = await _prop('video-format'), w = await _prop('video-params/w'), h = await _prop('video-params/h');
    final deep = RegExp('10|p010').hasMatch(await _prop('video-params/pixelformat'));
    return [
      if (codec.isNotEmpty) codec.toUpperCase(),
      if (w.isNotEmpty && w != '0') '$w×$h',
      if (deep) '10 bits',
    ].join(' · ');
  }

  // ---------- Lecteur natif d'Android ----------
  /// Seulement pour Groot (« Je s'appelle Groot ») : du son sans image, et la télé se fige avec le
  /// lecteur UTOPIA. Demandé par André : tout le reste garde le lecteur UTOPIA, sans exception.
  static final _groot = RegExp(r'\bgroot\b', caseSensitive: false);
  bool _inNative = false;
  final _nativeSince = Stopwatch();
  bool get _isGroot => _groot.hasMatch('${item.title} ${item.subtitle} ${item.meta['title'] ?? ''}');
  /// Sur TV seulement : sur téléphone, Groot marche très bien avec le lecteur UTOPIA.
  bool get _forNative => Native.hasPlayer && Native.isTv && !isLive && !casting && _isGroot;


  Future<void> _openNative() async {
    if (_inNative) return;
    _inNative = true;
    _gen++;
    _hideTimer?.cancel();
    final at = _wanted ?? _pendingSeek ?? Duration.zero;
    setState(() {});
    try {
      await player.stop().timeout(const Duration(seconds: 5)); // libère la puce vidéo et la connexion
    } catch (_) {}
    if (!mounted) return;
    _dropThumbs();
    _relay?.close();
    _relay = null;
    var url = _url;
    await _takeLine();
    if (!mounted) return;
    if (_local == null && (Thumbs.single || _useRelay)) {
      Relay.hosts.add(Uri.tryParse(url)?.host ?? '');
      try {
        url = (_relay = await Relay.start(url, AppState.I.userAgent)).url;
      } catch (_) {}
    }
    Native.onThumb = (ms) {
      if (ms < 0) return _thumbs?.done();
      final t = _seekThumbs;
      t?.onShot = (s) => Native.sendThumb(s.width, s.height, s.pixels);
      t?.want(Duration(milliseconds: ms));
    };
    final since = _nativeSince
      ..reset()
      ..start();
    final r = await Native.play(url,
        title: item.shown,
        start: at,
        userAgent: AppState.I.userAgent,
        look: {
          'subtitle': item.subtitle,
          'accent': C.accent.toARGB32(),
          'sheet': C.sheet.toARGB32(),
          'step': AppState.I.seekStep,
          'hasNext': hasNext,
          'audio': AppState.I.audioLang,
          'subs': AppState.I.subtitleLang,
          for (final e in _nativeIcons(_stepIcon(back: true), _stepIcon(back: false)).entries) 'i_${e.key}': e.value.codePoint,
        });
    _inNative = false;
    Native.onThumb = null;
    _dropThumbs();
    if (r != null && r.seen) {
      unawaited(WatchLog.I.watched(item.key, item.title, item.image, item.meta, math.min(since.elapsed.inSeconds, math.max(r.dur.inSeconds, 1))));
    }
    if (r != null && r.seen) _store(r.pos, r.dur, notify: true, ended: r.ended);
    if (!mounted) return;
    if (r == null || r.error != null) {
      _logPicture('lecteur natif : ${r?.error ?? 'absent'}');
      setState(() => fatalError = 'Cet appareil n\'arrive pas à lire cet épisode (${r?.error ?? 'lecteur absent'})');
      return _focusError();
    }
    if (r.next && hasNext) return _playNext();
    if (r.ended && Bedtime.afterThis || Bedtime.due()) {
      Bedtime.off();
      Navigator.of(context).maybePop();
      return;
    }
    if (r.ended && hasNext && AppState.I.autoNext) return _autoNext();
    Navigator.of(context).maybePop();
  }

  /// Choix fait à la main : gardé pour les prochaines vidéos de cet appareil.
  Future<void> chooseDecoder(int i) async {
    await AppState.I.setOpt('smoothDecoder', i == 1);
    await AppState.I.setOpt('decoderTried', true);
    _lostBefore = 0; // on ne change plus rien dans son dos
    _smooth.reset();
    await _setDecoder(i);
  }

  /// Quelques images décodées d'avance, pour absorber un ralentissement de la puce. Seulement en
  /// « Compatible » : dans l'autre mode, la puce attend qu'on lui rende chaque image.
  static Map<String, String> _ahead(bool on) => {'vd-queue-enable': on ? 'yes' : 'no', 'vd-queue-max-samples': '6', 'vd-queue-max-bytes': '${48 * 1024 * 1024}'};

  Future<void> _setDecoder(int i) async {
    _decoder = i;
    _blind = 0;
    _pictureChecked = false;
    final at = player.state.position, p = player.platform as dynamic;
    try {
      await p.setProperty('hwdec', _decoders[i].key);
      if (Platform.isAndroid) {
        for (final e in _ahead(i == 1).entries) {
          await p.setProperty(e.key, e.value);
        }
      }
      // Sans la puce, on simplifie le calcul pour garder un maximum de fluidité
      await p.setProperty('vd-lavc-fast', i == 2 ? 'yes' : 'no');
      await p.setProperty('vd-lavc-skiploopfilter', i == 2 ? 'nonref' : 'default');
      // Le décodeur n'est recréé pour de bon qu'en resélectionnant l'image
      await p.setProperty('vid', 'no');
      await p.setProperty('vid', 'auto');
    } catch (_) {}
    if (!isLive && mounted && at > Duration.zero) await player.seek(at);
  }

  /// Le son avance mais aucune image n'a été décodée : la puce vidéo ne sait pas lire ce format.
  Future<void> _checkPicture() async {
    if (_pictureChecked) return;
    final st = player.state, gen = _gen;
    if (!st.playing || st.buffering || !_loaded && !isLive || st.position == _blindPos) return;
    _blindPos = st.position;
    final seen = (await _prop('video-params/pixelformat')).isNotEmpty;
    if (!mounted || gen != _gen) return;
    if (seen) {
      _pictureChecked = true;
      if (_decoder > 0 && _blind > 0) _logPicture('image retrouvée, décodage « ${_decoders[_decoder].value} » (${await _videoInfo()})');
      return;
    }
    if (++_blind < 4) return;
    final none = realVideo(st.tracks).isEmpty;
    if (isLive && none) {
      _pictureChecked = true; // radio
      return;
    }
    final info = await _videoInfo();
    if (!mounted || gen != _gen) return;
    // Plus grand que la Full HD : décoder sans la puce figerait l'appareil
    final last = (int.tryParse(await _prop('track-list/0/demux-w')) ?? 0) > 1920 ? 1 : 2;
    if (!mounted || gen != _gen) return;
    if (!none && AppState.I.hwDecode && _decoder < last) {
      _logPicture('aucune image ($info), on essaie « ${_decoders[_decoder + 1].value} »');
      _flash("Pas d'image, j'essaie autrement…", secs: 4);
      return _setDecoder(_decoder + 1);
    }
    _pictureChecked = true;
    _logPicture(none ? 'le fichier du serveur ne contient pas de vidéo' : 'illisible ici ($info)');
    _flash(none ? "Ce fichier ne contient que du son : l'erreur vient du serveur" : 'Image illisible sur cet appareil ($info)', secs: 10);
  }

  void _logPicture(String m) => ErrorLog.add('ℹ︎ Image « ${item.title} ${item.subtitle} » : $m', null, where: 'lecteur');

  void _checkStall() {
    if (!mounted || fatalError != null || _retrying || casting || _inNative) return;
    if (!player.state.playing) return;
    _checkPicture();
    // Premier chargement d'un film plus long sur une connexion lente
    final starting = player.state.position <= const Duration(seconds: 1);
    final limit = isLive ? const Duration(seconds: 12) : Duration(seconds: starting ? 45 : 30);
    if (DateTime.now().difference(_lastProgressAt) > limit) {
      _recover('Le flux ne répond plus');
    }
  }

  /// Deux autres versions au plus : si elles échouent aussi, c'est le serveur ou internet.
  Future<bool> _useSpare() async {
    if (!AppState.I.spareChannel || _spareTried.length > 2) return false;
    final now = AppState.I.channelById[item.streamId];
    if (now == null) return false;
    _spareTried.add(now.id);
    final next = Spare.of(now).where((c) => !_spareTried.contains(c.id)).firstOrNull;
    if (next == null || _spareTried.length > 2) return false;
    // Tout le serveur est tombé : changer de chaîne n'y ferait rien
    final gen = _gen;
    try {
      await AppState.I.api!.authenticate().timeout(const Duration(seconds: 6));
    } catch (_) {
      _spareTried.remove(now.id);
      return false;
    }
    if (!mounted || gen != _gen) return true;
    ErrorLog.add('« ${now.name} » ne répond pas, « ${next.name} » prend le relais', null, where: 'lecteur');
    _openCurrent(instead: Launcher.liveItem(next));
    _flash('${now.name} ne répond pas : voici ${next.name}', secs: 5);
    return true;
  }

  /// Reconnexion automatique : on relance, puis on alterne les formats (TS / HLS).
  Future<void> _recover(String reason) async {
    if (!mounted || _retrying || fatalError != null || casting || _inNative) return;
    final gen = _gen;
    _retrying = true;
    retries++;
    debugPrint('[UTOPIA] reconnexion #$retries : ${sansSecrets(reason)}');
    if (!isLive) ErrorLog.add('Lecture « ${item.title} » : reconnexion n°$retries ($reason)', null, where: 'lecteur');
    if (isLive && retries > 3 && await _useSpare()) return;
    if (!mounted || gen != _gen) return;
    if (retries > 6) {
      setState(() {
        fatalError = sansSecrets(reason);
        reconnecting = false;
      });
      _focusError();
      _retrying = false;
      return;
    }
    if (_local != null && retries > 2) _local = null; // fichier abîmé : on repasse par le serveur
    if (item.urls.length > 1 && retries.isEven) urlIndex++;
    var resumeAt = isLive ? null : (player.state.position > Duration.zero ? player.state.position : _lastPos);
    final w = _wanted;
    if (w != null) resumeAt = w;
    if (!isLive && _local == null && !_useRelay && (w != null || retries > 1)) {
      Relay.hosts.add(Uri.tryParse(_url)?.host ?? '');
      _logResume('$reason, on passe par le relais');
    } else if (w != null && ++_wantedFails >= (_relay?.refused ?? false ? 3 : 6)) {
      // Refus du serveur (et pas une simple coupure du réseau) : on lit depuis le début, sans
      // écraser la position connue
      resumeAt = null;
      _wanted = null;
      _protect ??= w;
      _logResume('ÉCHEC après 3 relances ($reason)');
      _flash('Le serveur refuse de reprendre à ${fmtDuration(w)}');
    }
    // Coupure en pleine lecture : l'endroit où on en était devient la position voulue
    if (w == null && resumeAt != null && resumeAt > _near) _want(resumeAt);
    setState(() => reconnecting = true);
    try {
      await player.stop();
    } catch (_) {}
    await Future.delayed(Duration(milliseconds: 700 * math.min(retries, 4)));
    if (!mounted) return;
    if (gen != _gen) return; // l'utilisateur a changé de chaîne entre-temps
    _tracksApplied = false;
    _loaded = false;
    _resumeLoop++;
    _pendingSeek = resumeAt != null && resumeAt > Duration.zero ? resumeAt : null;
    _lastBuffer = Duration.zero;
    _lastProgressAt = DateTime.now();
    _openedAt = DateTime.now();
    try {
      await _openMedia();
    } catch (_) {}
    if (gen == _gen) _retrying = false;
  }

  final _retryFocus = FocusNode(debugLabel: 'réessayer');

  /// Lecture impossible : la télécommande va sur « Réessayer » (elle restait sur les commandes cachées dessous).
  void _focusError() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && fatalError != null) _retryFocus.requestFocus();
      });

  void _retryManually() {
    setState(() {
      fatalError = null;
      retries = 0;
    });
    _showControls(focus: playFocus);
    // Groot sur TV : jamais le lecteur UTOPIA, qui fige la télé
    if (_forNative) {
      _openCurrent();
      return;
    }
    _recover('Nouvel essai');
  }

  bool _subsOff = false; // coupés à la main : ils le restent d'un épisode à l'autre

  void _applyPreferredTracks(Tracks t) {
    if (_tracksApplied) return;
    final audios = realAudio(t);
    if (audios.isEmpty) return;
    _tracksApplied = true;
    _addExternalSubs();
    final s = AppState.I;
    AudioTrack? pick;
    bool sameLang(String? a, String b) {
      if (b.isEmpty || a == null || a.isEmpty) return false;
      if (a.toLowerCase() == b.toLowerCase()) return true;
      final na = langName(a), nb = langName(b);
      return na.isNotEmpty && na == nb;
    }

    if (s.audioTitle.isNotEmpty) {
      for (final a in audios) {
        if ((a.title ?? '') == s.audioTitle && sameLang(a.language, s.audioLang)) pick = a;
      }
      pick ??= audios.where((a) => (a.title ?? '') == s.audioTitle).firstOrNull;
    }
    if (pick == null && s.audioLang.isNotEmpty) {
      pick = audios.where((a) => sameLang(a.language, s.audioLang)).firstOrNull;
    }
    if (pick == null && s.audioLang.toLowerCase().startsWith('fr')) {
      pick = audios.where((a) => (a.language ?? '').toLowerCase().startsWith('fr')).firstOrNull;
    }
    // Même variante du français que la dernière fois (québécois / France), même si les titres diffèrent
    final variants = frenchVariants(audios);
    final want = frenchVariant(s.audioLang, s.audioTitle);
    if (want != null) {
      final i = variants.indexOf(want);
      if (i >= 0 && (pick == null || variants[audios.indexOf(pick)] != want)) pick = audios[i];
    }
    if (pick != null && pick.id != player.state.track.audio.id) player.setAudioTrack(pick);
    // Deux versions françaises (ou piste québécoise) : on dit laquelle est jouée
    final shown = pick ?? audios.where((a) => a.id == player.state.track.audio.id).firstOrNull ?? audios.first;
    final sv = variants[audios.indexOf(shown)];
    final frenchCount = audios.where((a) => frenchVariant(a.language, a.title) != null || (a.language ?? '').toLowerCase().startsWith('fr')).length;
    if (sv == 'qc' || (sv != null && frenchCount > 1)) {
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (mounted) _flash('Audio : ${sv == 'qc' ? 'Français (Québec)' : 'Français (France)'}');
      });
    }
    if (_subsOff || s.subtitleLang.isEmpty && (sv != null || langName(shown.language) == 'Français')) {
      // « Désactivés » : on garde seulement les sous-titres forcés (passages en langue étrangère)
      final forced = _subsOff
          ? null
          : realSubs(t).where((x) => RegExp('forc', caseSensitive: false).hasMatch(x.title ?? '') && sameLang(x.language, 'fr')).firstOrNull;
      player.setSubtitleTrack(forced ?? SubtitleTrack.no());
    }
    if (s.subtitleLang.isNotEmpty) {
      final sub = realSubs(t).where((x) => sameLang(x.language, s.subtitleLang)).firstOrNull;
      if (sub != null) player.setSubtitleTrack(sub);
    }
  }

  /// Fichiers de sous-titres à part (Mes vidéos : .srt à côté du film dans Drive).
  /// Ajoutés à la liste « Audio & sous-titres » ; celui de ta langue préférée est activé.
  Future<void> _addExternalSubs() async {
    final raw = item.meta['subs'];
    if (raw is! List || raw.isEmpty) return;
    final pref = AppState.I.subtitleLang.toLowerCase();
    final gen = _gen;
    var selected = false;
    for (final e in raw) {
      if (e is! Map || !mounted || gen != _gen) return;
      final url = '${e['url']}', lang = '${e['lang'] ?? ''}';
      final title = '${e['title'] ?? 'Sous-titres'}';
      final want = !selected && lang.isNotEmpty && pref.isNotEmpty && pref.startsWith(lang);
      try {
        await (player.platform as dynamic).command(['sub-add', url, want ? 'select' : 'auto', title, lang]);
        if (want) selected = true;
      } catch (_) {
        // Ancienne version du lecteur : on ne peut en charger qu'un, on prend le premier
        try {
          await player.setSubtitleTrack(SubtitleTrack.uri(url, title: title, language: lang));
        } catch (_) {}
        return;
      }
    }
  }

  /// [ended] : épisode terminé, même si son générique n'est pas allé au bout.
  void _saveProgress({bool notify = false, bool ended = false}) {
    if (isLive || item.meta['type'] == 'replay') return;
    final dur = player.state.duration;
    final pos = player.state.position;
    if (dur <= Duration.zero || pos <= Duration.zero) return;
    final p = _protect;
    if (!_loaded || _inNative || p != null && pos < p) return;
    _store(pos, dur, notify: notify, ended: ended);
  }

  void _store(Duration pos, Duration dur, {bool notify = false, bool ended = false}) {
    final key = item.key, meta = item.meta;
    final next = _isEpisode && hasNext && (ended || AppState.isFinished(pos, dur, episode: true)) ? widget.playlist[index + 1] : null;
    // Différé : on ne doit pas rafraîchir d'autres écrans pendant la fermeture du lecteur
    Future.microtask(() async {
      await AppState.I.saveProgress(key, pos, dur, meta, notify: next == null && notify, ended: ended);
      // Épisode fini : le suivant apparaît dans « Continuer à regarder »
      if (next != null) {
        await AppState.I.setUpNext(next.key, next.meta, dur.inSeconds);
        if (notify) AppState.I.touch();
      }
    });
  }

  // ---------- Navigation dans la playlist ----------
  void _playNext() {
    if (!hasNext) return;
    _countTimer?.cancel();
    _saveProgress(ended: _nearEnd || _creditsShown);
    setState(() => index++);
    _openCurrent();
    _showControls();
  }

  void _zap(int delta) {
    if (!isLive || widget.playlist.length < 2) return;
    final n = widget.playlist.length;
    _zapTimer?.cancel();
    _zapIndex = null;
    setState(() => index = (index + delta) % n);
    _openCurrent();
    _showControls();
  }

  /// Haut / bas pendant une chaîne : bandeau avec la chaîne visée, lancée quand on s'arrête.
  void _zapPreview(int delta) {
    if (!isLive || widget.playlist.length < 2) return;
    final n = widget.playlist.length;
    if (AppState.I.zapInvert) delta = -delta;
    setState(() => _zapIndex = ((_zapIndex ?? index) + delta) % n);
    _zapTimer?.cancel();
    _zapTimer = Timer(const Duration(milliseconds: 750), _zapCommit);
  }

  void _zapCommit() {
    _zapTimer?.cancel();
    final target = _zapIndex;
    if (target == null || !mounted) return;
    if (target != index) {
      setState(() => index = target);
      _openCurrent();
    }
    // Le bandeau reste un instant sur la nouvelle chaîne
    _zapTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _zapIndex = null);
    });
  }

  /// Dans la mini-fenêtre : l'image seule.
  void _pipChanged() {
    if (!mounted) return;
    if (Native.pip.value) {
      Navigator.of(context).popUntil((r) => r is! PopupRoute);
      setState(() {
        controlsVisible = false;
        showChannels = false;
      });
    } else {
      _showControls();
    }
  }

  Future<void> _openDual() async {
    _hideTimer?.cancel();
    final c = AppState.I.channelById[item.streamId];
    if (c != null) await DualScreen.start(context, c);
    if (mounted) _showControls();
  }

  void _openChannels() {
    _channelScroll?.dispose();
    _channelScroll = ScrollController(initialScrollOffset: math.max(0.0, (index - 3) * 64.0));
    setState(() => showChannels = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && showChannels) _channelFocus.requestFocus();
    });
  }

  final _channelFocus = FocusNode(debugLabel: 'chaîne en cours');

  void _jumpTo(int i) {
    if (i == index) {
      setState(() => showChannels = false);
      _showControls();
      return;
    }
    _saveProgress();
    setState(() {
      index = i;
      showChannels = false;
    });
    _openCurrent();
    _showControls();
  }

  bool get _loadedOrLive => isLive ? player.state.position > Duration.zero : _loaded;

  // ---------- Minuterie et « tu regardes toujours ? » ----------
  _Ask? _ask;
  int _askLeft = 0;
  Timer? _askTimer;
  int _autoRow = 0; // épisodes enchaînés sans toucher à rien
  DateTime _lastTouch = DateTime.now();

  void _touched() {
    _autoRow = 0;
    _lastTouch = DateTime.now();
  }

  /// Suivant tout seul. Séries seulement : au bout de 8 épisodes et 5 h sans un geste, on demande d'abord.
  void _autoNext() {
    if (AppState.I.stillThere && _isEpisode && ++_autoRow > 8 && DateTime.now().difference(_lastTouch) > const Duration(hours: 5)) {
      _saveProgress(ended: true);
      player.pause();
      return _askUser(_Ask.still, 600);
    }
    _playNext();
  }

  bool _kidsWarned = false;

  /// Profil enfant : le temps du jour est écoulé, ou c'est l'heure d'aller au lit.
  Future<void> _checkKids() async {
    if (!KidTime.on || _ask == _Ask.kids) return;
    final left = await KidTime.left(extra: _inNative ? _nativeSince.elapsed.inSeconds : 0);
    if (!mounted || left == null || _ask == _Ask.kids) return;
    if (left > Duration.zero) {
      if (left <= const Duration(minutes: 5) && !_kidsWarned && !_inNative) {
        _kidsWarned = true;
        _flash('Encore ${math.max(1, (left.inSeconds / 60).round())} min de télé aujourd’hui', secs: 5);
      }
      return;
    }
    if (_inNative) {
      await Native.remote('stop', 0); // la question s'affiche au retour
      return;
    }
    _saveProgress(notify: true);
    casting ? CastController.I.stop() : player.pause();
    _askUser(_Ask.kids, 120);
  }

  Future<void> _moreForKids() async {
    _askTimer?.cancel();
    final ok = await checkPin(context, reason: 'Pour 15 minutes de plus');
    if (!mounted) return;
    if (!ok) return _askUser(_Ask.kids, 60);
    await KidTime.extend(15);
    _kidsWarned = false;
    _askTimer?.cancel();
    setState(() => _ask = null);
    player.play();
    _showControls(focus: playFocus);
  }

  void _checkBedtime() {
    if (!Bedtime.on || _ask != null || _inNative) return;
    if (controlsVisible) setState(() {}); // « Arrêt dans 12 min » reste juste
    final left = Bedtime.left();
    if (left != null && left <= const Duration(seconds: 60)) _askUser(_Ask.sleep, math.max(left.inSeconds, 5));
  }

  void _askUser(_Ask what, int seconds) {
    _askTimer?.cancel();
    setState(() {
      _ask = what;
      _askLeft = seconds;
      showChannels = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _ask != null) _askFocus.requestFocus();
    });
    _askTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (--_askLeft <= 0) {
        t.cancel();
        return _sleepNow();
      }
      setState(() {});
    });
  }

  /// Une réponse : on continue. La minuterie repart pour une demi-heure.
  void _stay() {
    final was = _ask;
    _askTimer?.cancel();
    _touched();
    setState(() => _ask = null);
    if (was == _Ask.sleep) {
      Bedtime.minutes(30);
      _flash('Minuterie repoussée de 30 min', secs: 2.4);
    }
    _showControls(focus: playFocus);
    if (was == _Ask.still && hasNext) _playNext();
  }

  void _sleepNow() {
    _askTimer?.cancel();
    Bedtime.off();
    if (!mounted) return;
    if (!casting) player.pause();
    _saveProgress(notify: true);
    Navigator.of(context).popUntil((r) => r is! PopupRoute);
    if (casting) CastController.I.stop();
    Navigator.of(context).pop();
  }

  final _askFocus = FocusNode(debugLabel: 'je regarde');

  Future<void> _openBedtime() async {
    _hideTimer?.cancel();
    PanelOption opt(String label, IconData icon, bool sel, VoidCallback f) => PanelOption(label: label, icon: icon, selected: sel, onTap: f);
    await showPanel(context, title: "Minuterie d'arrêt", subtitle: 'La lecture se coupe toute seule', sections: [
      PanelSection('', [
        opt('Désactivée', Icons.timer_off_outlined, !Bedtime.on, Bedtime.off),
        for (final m in const [15, 30, 45, 60, 90, 120])
          opt(m < 60 ? 'Dans $m minutes' : m == 60 ? 'Dans 1 heure' : m == 90 ? 'Dans 1 h 30' : 'Dans 2 heures', Icons.bedtime_outlined, false, () {
            Bedtime.minutes(m);
            _flash('Arrêt à ${fmtHour(Bedtime.at!)}', secs: 2.4);
          }),
        if (!isLive) opt(_isEpisode ? "À la fin de l'épisode" : 'À la fin du film', Icons.last_page_rounded, Bedtime.afterThis, Bedtime.afterCurrent),
      ]),
    ]);
    if (mounted) _showControls();
  }

  Widget _buildKids() => Positioned.fill(
        child: ColoredBox(
          color: const Color(0xF20A0A14),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.nightlight_round, size: 60, color: Color(0xFFFFD36B)),
                  const SizedBox(height: 18),
                  const Text('C’est fini pour aujourd’hui', textAlign: TextAlign.center, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  Text('Ta place est gardée. Tu pourras continuer demain.', textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: 16)),
                  const SizedBox(height: 28),
                  Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
                    PillButton(label: 'D’accord', icon: Icons.check_rounded, primary: true, focusNode: _askFocus, onTap: _sleepNow),
                    if (AppState.I.pin.isNotEmpty) PillButton(label: '15 min de plus (adulte)', icon: Icons.lock_open_rounded, onTap: _moreForKids),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _buildAsk() {
    final still = _ask == _Ask.still;
    if (_ask == _Ask.kids) return _buildKids();
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0xE6000000),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(still ? Icons.weekend_rounded : Icons.bedtime_rounded, size: 52, color: C.accent),
                  const SizedBox(height: 16),
                  Text(still ? 'Tu regardes toujours ?' : 'Bonne nuit dans $_askLeft s',
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  Text(still ? item.shown : 'La lecture va se couper, ta place est gardée.',
                      textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted, fontSize: 15)),
                  const SizedBox(height: 26),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.center,
                    children: [
                      PillButton(label: still ? 'Oui, épisode suivant' : 'Encore 30 minutes', icon: Icons.play_arrow_rounded, primary: true, focusNode: _askFocus, onTap: _stay),
                      PillButton(label: 'Arrêter', icon: Icons.stop_rounded, onTap: _sleepNow),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------- Contrôles ----------
  void _scheduleHide() {
    _hideTimer?.cancel();
    // TV : plus long, le temps d'aller jusqu'au bouton voulu à la télécommande
    _hideTimer = Timer(Duration(seconds: Native.isTv ? 6 : 4), () {
      if (!mounted || !player.state.playing || showChannels || _ask != null) return;
      _hideControls();
    });
  }

  void _showControls({FocusNode? focus}) {
    if (!controlsVisible) setState(() => controlsVisible = true);
    _scheduleHide();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_onTop) return;
      if (_ask != null) return _askFocus.requestFocus();
      if (fatalError != null) return _retryFocus.requestFocus();
      final target = focus ?? (_hasAction ? actionFocus : playFocus);
      if (!(FocusManager.instance.primaryFocus?.ancestors.contains(rootFocus) ?? false) ||
          FocusManager.instance.primaryFocus == rootFocus ||
          focus != null) {
        target.requestFocus();
      }
    });
  }

  /// Aucun panneau ouvert par-dessus (sinon on lui volerait la sélection de la télécommande).
  bool get _onTop => mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  void _hideControls() {
    if (!_onTop || fatalError != null) return; // « Réessayer » garde la sélection
    setState(() => controlsVisible = false);
    rootFocus.requestFocus();
  }

  void _tapped() {
    _touched();
    _toggleControls();
  }

  void _toggleControls() => controlsVisible ? _hideControls() : _showControls();

  void _flash(String text, {double secs = 1.4}) {
    _toastTimer?.cancel();
    setState(() => _toast = text);
    _toastTimer = Timer(Duration(milliseconds: (secs * 1000).round()), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  void _seekBy(Duration delta) {
    if (isLive || !_loaded) return; // pendant le chargement, on perdrait l'endroit de la reprise
    final dur = player.state.duration;
    var target = (_seekTarget ?? _wanted ?? player.state.position) + delta;
    if (target < Duration.zero) target = Duration.zero;
    if (dur > Duration.zero && target > dur - const Duration(seconds: 2)) target = dur - const Duration(seconds: 2);
    _seekTarget = target;
    seekPreview.value = target;
    // On cumule les appuis et on ne demande la nouvelle position au serveur qu'une fois
    // qu'on a fini d'appuyer : une seule recherche au lieu de dix (chaque recherche IPTV
    // recharge le flux, c'était ça les à-coups et les latences).
    final thumbs = _seekThumbs?..want(target);
    // Un petit saut part vite ; quand on cherche un endroit, on laisse le temps de voir l'image
    final browsing = ++_seekPresses > 2;
    final pressed = Stopwatch()..start();
    _seekTimer?.cancel();
    void go() {
      if (!mounted) return;
      // L'image n'est pas encore là : le film l'attend un peu (5 s au plus, OK pour y aller tout de suite)
      if (browsing && thumbs != null && !thumbs.dead && !thumbs.ready.value && pressed.elapsed < const Duration(seconds: 5)) {
        _seekTimer = Timer(const Duration(milliseconds: 150), go);
        return;
      }
      _seekPresses = 0;
      _seekTo(target);
      // L'aperçu reste affiché jusqu'à ce que la vidéo soit vraiment repartie de là
      _previewTimer?.cancel();
      _previewTimer = Timer(const Duration(seconds: 3), () => seekPreview.value = null);
    }

    _seekTimer = Timer(Duration(milliseconds: browsing ? 1500 : 500), go);
  }

  int _seekPresses = 0;

  /// OK pendant qu'on cherche un endroit : on y va tout de suite.
  bool _seekNow() {
    final t = _seekTarget;
    if (t == null) return false;
    _seekPresses = 0;
    _seekTo(t);
    _previewTimer?.cancel();
    _previewTimer = Timer(const Duration(seconds: 3), () => seekPreview.value = null);
    return true;
  }

  final seekPreview = ValueNotifier<Duration?>(null);
  Timer? _previewTimer;

  void _togglePlay() {
    player.playOrPause();
    _showControls();
  }

  void _setFit(int i) {
    setState(() => fitIndex = i);
    AppState.I.setFitMode(i);
    _flash(_fitModes[i].name);
  }

  /// Les qualités proposées pour cette chaîne, la Full HD d'abord.
  List<LiveChannel> get _versions {
    final c = AppState.I.channelById[item.streamId];
    return c == null ? const [] : LiveShelves.groupOf(c).all;
  }

  String get _versionName => LiveShelves.shortQualities(_versions)[math.max(0, _versions.indexWhere((c) => c.id == item.streamId))];

  Future<void> _openQuality() async {
    _hideTimer?.cancel();
    final l = _versions, names = LiveShelves.shortQualities(l);
    await showPanel(context, title: 'Qualité', subtitle: 'Pour cette fois : la chaîne se relance en Full HD ensuite', sections: [
      PanelSection('', [
        for (final (i, c) in l.indexed)
          PanelOption(
            label: names[i],
            sublabel: LiveShelves.qualityOf(c.name),
            selected: c.id == item.streamId,
            onTap: () {
              if (c.id == item.streamId) return;
              _spareTried.clear();
              _openCurrent(instead: Launcher.liveItem(c));
            },
          ),
      ]),
    ]);
    _scheduleHide();
  }

  Future<void> _openFit() async {
    _hideTimer?.cancel();
    final info = '${await _videoInfo()}\n${await _smoothInfo()}';
    if (!mounted) return;
    await showPanel(context, title: "Format de l'image", subtitle: info, sections: [
      PanelSection('', [
        for (var i = 0; i < _fitModes.length; i++)
          PanelOption(
            label: _fitModes[i].name,
            sublabel: _fitModes[i].hint,
            icon: _fitModes[i].icon,
            selected: i == fitIndex,
            onTap: () => _setFit(i),
          ),
      ]),
      if (AppState.I.hwDecode)
        PanelSection("Pas d'image, image verte ou saccadée ?", [
          for (var i = 0; i < _decoders.length; i++)
            PanelOption(
              label: _decoders[i].value,
              sublabel: const ['La puce vidéo fait tout', 'La puce vidéo, autrement', 'Lit presque tout, mais saccade en 4K'][i],
              icon: Icons.developer_board_rounded,
              selected: i == _decoder,
              onTap: () => chooseDecoder(i),
            ),
        ]),
    ]);
    if (mounted) _showControls();
  }

  void _cycleFit() {
    _setFit(fitIndex == 0 ? 1 : 0);
    _scheduleHide();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (_ask != null) return KeyEventResult.ignored; // la question d'abord
    _touched();
    final k = e.logicalKey;
    final isOk = k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.gameButtonA;
    // Touche maintenue : lecture / pause ne doit pas clignoter
    if (e is KeyRepeatEvent && (isOk || k == LogicalKeyboardKey.mediaPlayPause || k == LogicalKeyboardKey.space)) {
      return KeyEventResult.handled;
    }

    // Touches média : toujours actives
    if (k == LogicalKeyboardKey.mediaPlayPause || k == LogicalKeyboardKey.space) {
      _togglePlay();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaPlay) {
      player.play();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaPause) {
      player.pause();
      _showControls();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaFastForward) {
      _seekBy(const Duration(seconds: 30));
      _showControls(focus: seekFocus);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaRewind) {
      _seekBy(const Duration(seconds: -30));
      _showControls(focus: seekFocus);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.channelUp || k == LogicalKeyboardKey.pageUp) {
      _zapPreview(AppState.I.zapInvert ? 1 : -1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.channelDown || k == LogicalKeyboardKey.pageDown) {
      _zapPreview(AppState.I.zapInvert ? -1 : 1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaTrackNext && hasNext) {
      _playNext();
      return KeyEventResult.handled;
    }

    if (showChannels || casting || fatalError != null) return KeyEventResult.ignored;

    if (!controlsVisible) {
      if (isOk && _zapIndex != null && _zapTimer?.isActive == true && _zapIndex != index) {
        _zapCommit();
        return KeyEventResult.handled;
      }
      if (isOk && _activeSeg != null) {
        _skip(_activeSeg!);
        return KeyEventResult.handled;
      }
      if (isOk) {
        if (_nextOffered) {
          _playNext();
        } else if (isLive) {
          _showControls();
        } else {
          _togglePlay();
        }
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowLeft) {
        if (isLive) {
          _openChannels();
        } else {
          _seekBy(Duration(seconds: -AppState.I.seekStep));
          _showControls(focus: seekFocus);
        }
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowRight) {
        if (isLive) {
          _showControls();
        } else {
          _seekBy(Duration(seconds: AppState.I.seekStep));
          _showControls(focus: seekFocus);
        }
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowUp) {
        isLive && AppState.I.zapping ? _zapPreview(-1) : _showControls();
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowDown) {
        isLive && AppState.I.zapping ? _zapPreview(1) : _showControls();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // Contrôles visibles : la navigation se fait entre les boutons
    _scheduleHide();
    // Sélection restée sur le fond : la première flèche la ramène toujours sur un bouton
    if (rootFocus.hasPrimaryFocus &&
        (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown || isOk)) {
      k == LogicalKeyboardKey.arrowDown ? _focusRow(_rowChips) : playFocus.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onBack() {
    if (showChannels) {
      setState(() => showChannels = false);
      _showControls();
      return;
    }
    if (controlsVisible && isWide(context) && player.state.playing) {
      _hideControls();
      return;
    }
    Navigator.of(context).pop();
  }

  // ---------- Feuilles (pistes, vitesse) ----------
  Future<void> _openTracks() async {
    _hideTimer?.cancel();
    final t = player.state.tracks;
    final cur = player.state.track;
    final audios = realAudio(t);
    final variants = frenchVariants(audios);
    final subs = realSubs(t);
    Future<void> Function()? next;
    await showPanel(
      context,
      title: 'Audio et sous-titres',
      subtitle: item.subtitle.isNotEmpty ? '${item.shown} · ${item.subtitle}' : item.shown,
      columns: true,
      sections: [
        PanelSection('Audio', [
          if (audios.isEmpty) PanelOption(label: 'Piste unique', selected: true, onTap: () {}),
          for (var i = 0; i < audios.length; i++)
            PanelOption(
              label: audioLabel(audios[i], i, variant: variants[i]),
              sublabel: _trackDetailsOf(audios[i]),
              selected: audios[i].id == cur.audio.id,
              onTap: () {
                player.setAudioTrack(audios[i]);
                final v = variants[i];
                AppState.I.setAudioPref(v == 'qc' ? 'fr-CA' : (v == 'fr' ? 'fr-FR' : audios[i].language ?? ''), audios[i].title ?? '');
              },
            ),
          PanelOption(
            label: 'Voix et bruitages…',
            sublabel: AppState.voiceModes.firstWhere((m) => m.key == AppState.I.voiceMode).value,
            icon: Icons.record_voice_over_rounded,
            onTap: () => next = _openVoice,
          ),
        ]),
        PanelSection('Sous-titres', [
          PanelOption(
            label: 'Désactivés',
            selected: cur.subtitle.id == 'no' || cur.subtitle.id == 'auto' && subs.every((x) => x.id != cur.subtitle.id),
            onTap: () {
              _subsOff = true;
              player.setSubtitleTrack(SubtitleTrack.no());
              AppState.I.setSubtitlePref('');
            },
          ),
          for (var i = 0; i < subs.length; i++)
            PanelOption(
              label: subtitleLabel(subs[i], i),
              selected: subs[i].id == cur.subtitle.id,
              onTap: () {
                _subsOff = false;
                player.setSubtitleTrack(subs[i]);
                AppState.I.setSubtitlePref(subs[i].language ?? '');
              },
            ),
          if (item.meta['type'] == 'movie' || _isEpisode)
            PanelOption(
              label: 'Chercher en ligne…',
              sublabel: _onlineSub.isEmpty ? 'Français, anglais, portugais…' : _onlineSub,
              icon: Icons.cloud_download_outlined,
              onTap: () => next = _searchSubs,
            ),
          PanelOption(
            label: 'Style des sous-titres…',
            sublabel: 'Taille, couleur, fond, position, décalage',
            icon: Icons.tune_rounded,
            selected: false,
            onTap: () => next = _openSubStyle,
          ),
        ]),
      ],
    );
    if (next != null && mounted) return next!();
    if (mounted) _showControls();
  }

  String _onlineSub = '';

  /// Sous-titres trouvés sur internet pour ce film ou cet épisode.
  Future<void> _searchSubs() async {
    if (SubsOnline.key.isEmpty) {
      await showPanel(context, title: 'Sous-titres en ligne', subtitle: 'Il faut une clé gratuite d’opensubtitles.com. Colle-la dans Réglages > Lecture > Sous-titres en ligne.', sections: [
        PanelSection('', [PanelOption(label: 'D’accord', icon: Icons.check_rounded, onTap: () {})]),
      ]);
      if (mounted) _showControls();
      return;
    }
    final it = item, m = it.meta, s = AppState.I;
    _flash('Je cherche des sous-titres…', secs: 12);
    try {
      var id = 0;
      if (_isEpisode) {
        final x = s.seriesById[asInt(m['seriesId'])];
        if (x != null) id = await Segments.tmdbFor(x) ?? 0;
      } else {
        id = (await s.movieInfoCached(asInt(m['id'])))?.tmdb ?? 0;
        if (id == 0 && Tmdb.available) id = await Tmdb.findMovie(it.title, yearOf(it.title)) ?? 0;
      }
      final l = await SubsOnline.search(tmdb: id, query: cleanTitle(it.title), season: _isEpisode ? asInt(m['season']) : null, episode: _isEpisode ? asInt(m['ep']) : null);
      if (!mounted || item.key != it.key) return;
      setState(() => _toast = null);
      if (l.isEmpty) return _flash('Aucun sous-titre trouvé', secs: 3);
      await showPanel(context, title: 'Sous-titres en ligne', subtitle: 'Si le texte est décalé : Style des sous-titres > Décalage', sections: [
        PanelSection('', [
          for (final x in l.take(30))
            PanelOption(
              label: '${SubsOnline.names[x.lang] ?? x.lang}${x.hearing ? ' (sourds et malentendants)' : ''}${x.auto ? ' (traduction automatique)' : ''}',
              sublabel: x.name,
              icon: Icons.subtitles_outlined,
              onTap: () => _useSub(x, it.key),
            ),
        ]),
      ]);
      if (mounted) _showControls();
    } catch (e) {
      if (mounted) _flash('Sous-titres : ${e is HttpException ? e.message : 'pas de réponse'}', secs: 4);
    }
  }

  Future<void> _useSub(OnlineSub x, String key) async {
    try {
      final t = await SubsOnline.download(x);
      if (!mounted || item.key != key) return;
      _subsOff = false;
      await player.setSubtitleTrack(SubtitleTrack.data(t, title: 'En ligne', language: x.lang));
      _onlineSub = SubsOnline.names[x.lang] ?? x.lang;
      _flash('Sous-titres ajoutés', secs: 2);
    } catch (e) {
      if (mounted) _flash('Sous-titres : ${e is HttpException ? e.message : 'pas de réponse'}', secs: 4);
    }
  }

  Future<void> _openVoice() async {
    const details = {3: 'Un petit coup de pouce aux voix', 1: 'Voix plus fortes, explosions retenues', 2: 'Tout au même niveau, pour ne réveiller personne', 0: 'Comme au cinéma, sans retouche'};
    await showPanel(context, title: 'Voix et bruitages', sections: [
      PanelSection('', [
        for (final m in AppState.voiceModes)
          PanelOption(
            label: m.value,
            sublabel: details[m.key]!,
            selected: m.key == AppState.I.voiceMode,
            onTap: () async {
              await AppState.I.setOpt('voice', m.key);
              if (mounted) await Voice.apply(player, playing: true);
            },
          ),
      ]),
    ]);
    if (mounted) _showControls();
  }

  /// Codec / canaux si le lecteur les fournit (selon la version de media_kit).
  String _trackDetailsOf(Object t) {
    String? codec, ch;
    try {
      codec = (t as dynamic).codec?.toString();
    } catch (_) {}
    try {
      ch = (t as dynamic).channels?.toString();
    } catch (_) {}
    if (ch == null) {
      try {
        ch = (t as dynamic).channelscount?.toString();
      } catch (_) {}
    }
    return _trackDetails(codec, ch);
  }

  String _trackDetails(String? codec, String? channels) {
    final parts = <String>[];
    final c = (codec ?? '').toLowerCase();
    if (c.contains('eac3')) {
      parts.add('Dolby Digital Plus');
    } else if (c.contains('ac3')) {
      parts.add('Dolby Digital');
    } else if (c.contains('dts')) {
      parts.add('DTS');
    } else if (c.contains('aac')) {
      parts.add('AAC');
    } else if (c.isNotEmpty) {
      parts.add(c.toUpperCase());
    }
    final ch = (channels ?? '').toLowerCase();
    if (ch.contains('5.1') || ch.contains('6')) {
      parts.add('5.1');
    } else if (ch.contains('7.1') || ch.contains('8')) {
      parts.add('7.1');
    } else if (ch.contains('stereo') || ch == '2') {
      parts.add('Stéréo');
    }
    return parts.join(' · ');
  }

  Future<void> _openSpeed() async {
    _hideTimer?.cancel();
    const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
    final cur = player.state.rate;
    await showPanel(context, title: 'Vitesse de lecture', sections: [
      PanelSection('', [
        for (final sp in speeds)
          PanelOption(
            label: sp == 1.0 ? 'Normale (1x)' : '${sp}x',
            icon: sp < 1 ? Icons.slow_motion_video_rounded : (sp > 1 ? Icons.fast_forward_rounded : Icons.play_arrow_rounded),
            selected: (sp - cur).abs() < 0.01,
            onTap: () => player.setRate(sp),
          ),
      ]),
    ]);
    if (mounted) _showControls();
  }

  @override
  void dispose() {
    Fluidity.busy--;
    if (PlayerScreen.remote == _remote) PlayerScreen.remote = PlayerScreen.remoteState = null;
    if (casting) {
      _saveCast();
      CastController.I.stop(leave: true);
    }
    _saveProgress(notify: true);
    _channelScroll?.dispose();
    for (final s in _subs) {
      s.cancel();
    }
    _watchdog?.cancel();
    _saveTimer?.cancel();
    _hideTimer?.cancel();
    _toastTimer?.cancel();
    _tapTimer?.cancel();
    _seekTimer?.cancel();
    _previewTimer?.cancel();
    seekPreview.dispose();
    _countTimer?.cancel();
    _zapTimer?.cancel();
    _thumbTimer?.cancel();
    if (_screenChanged) unawaited(Native.screenMode(0));
    _thumbs?.dispose();
    unawaited(AudioOut.close(player));
    if (_held) Downloads.I.release();
    _relay?.close();
    rootFocus.dispose();
    playFocus.dispose();
    seekFocus.dispose();
    _rowTop.dispose();
    _rowCenter.dispose();
    _rowSeek.dispose();
    _rowChips.dispose();
    actionFocus.dispose();
    Native.pipReady(false);
    Native.pip.removeListener(_pipChanged);
    _askTimer?.cancel();
    _askFocus.dispose();
    unawaited(WatchLog.I.flush());
    _retryFocus.dispose();
    _channelFocus.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  // ---------- Construction de l'écran ----------
  @override
  Widget build(BuildContext context) {
    final nowEpg = epg.where((e) => e.isNow).firstOrNull;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: rootFocus,
          onKeyEvent: _onKey,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildVideo(),
              // Gestes tactiles : tap = contrôles, double-tap = ±10 s, pincer = zoom
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _tapped,
                onDoubleTapDown: (d) => _tapDownX = d.localPosition.dx,
                onDoubleTap: _onDoubleTap,
                onScaleUpdate: (d) {
                  if (d.pointerCount < 2) return;
                  if (d.scale > 1.15 && fitIndex != 1) {
                    _setFit(1);
                  } else if (d.scale < 0.87 && fitIndex != 0) {
                    _setFit(0);
                  }
                },
              ),
              if (_tapSide != 0) _DoubleTapRipple(side: _tapSide),
              // Chargement / reconnexion
              StreamBuilder<bool>(
                stream: player.stream.buffering,
                initialData: player.state.buffering,
                builder: (_, snap) {
                  final show = fatalError == null && ((snap.data ?? false) || reconnecting);
                  if (!show) return const SizedBox.shrink();
                  return IgnorePointer(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 56,
                            height: 56,
                            child: CircularProgressIndicator(strokeWidth: 3.5, color: Colors.white),
                          ),
                          if (reconnecting) ...[
                            const SizedBox(height: 14),
                            Text('Reconnexion… ($retries)', style: const TextStyle(color: Colors.white70)),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
              // Contrôles
              IgnorePointer(
                ignoring: !controlsVisible || showChannels || fatalError != null || _ask != null,
                child: ExcludeFocus(
                  excluding: !controlsVisible || showChannels || fatalError != null || _ask != null,
                  child: AnimatedOpacity(
                    opacity: controlsVisible && !showChannels && fatalError == null ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    // Mini-fenêtre : l'image seule, même avant qu'Android ait prévenu
                    child: MediaQuery.sizeOf(context).width < 300 ? const SizedBox.expand() : _buildControls(nowEpg),
                  ),
                ),
              ),
              if ((_nearEnd || _creditsShown) && !_nextDismissed && hasNext && !showChannels && _activeSeg == null &&
                  !(Native.isTv && controlsVisible))
                _buildNextCard(),
              if (_activeSeg != null && !showChannels && !casting && !(Native.isTv && controlsVisible))
                _buildSkipButton(_activeSeg!),
              if (_zapIndex != null && !showChannels) _buildZapBanner(widget.playlist[_zapIndex!]),
              if (showChannels) _buildChannelPanel(),
              if (_toast != null)
                IgnorePointer(
                  child: Align(
                    alignment: const Alignment(0, -0.55),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(24)),
                      child: Text(_toast!, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              if (fatalError != null) _buildError(),
              if (casting) _buildCastOverlay(),
              if (_ask != null) _buildAsk(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVideo() {
    final mode = fitIndex;
    final c = controller;
    if (c == null) return const ColoredBox(color: Colors.black);
    final video = Video(
      controller: c,
      controls: NoVideoControls,
      fit: mode == 0 ? BoxFit.contain : (mode == 1 ? BoxFit.cover : BoxFit.fill),
      fill: Colors.black,
    );
    if (mode < 3) return video;
    return ColoredBox(
      color: Colors.black,
      child: Center(child: AspectRatio(aspectRatio: mode == 3 ? 16 / 9 : 4 / 3, child: video)),
    );
  }

  /// URL la plus compatible : HLS pour Chromecast / AirPlay, MPEG-TS pour les TV DLNA.
  String _shareUrl({bool dlna = false}) {
    if (isLive) {
      final ext = dlna ? '.ts' : '.m3u8';
      return item.urls.firstWhere((u) => u.endsWith(ext), orElse: () => item.urls.first);
    }
    return item.urls[urlIndex % item.urls.length];
  }

  TvState _remoteState() {
    PlayerScreen.remoteTitle = [item.shown, item.subtitle].where((e) => e.isNotEmpty).join(' · ');
    return (
        open: true,
        playing: player.state.playing,
        loading: !_loaded || player.state.buffering,
        pos: player.state.position.inMilliseconds / 1000,
        dur: isLive ? 0.0 : player.state.duration.inMilliseconds / 1000,
        error: fatalError ?? '',
      );
  }

  void _remote(String what, double v) {
    if (!mounted) return;
    switch (what) {
      case 'toggle':
        _togglePlay();
      case 'seek':
        if (!isLive && _loaded) _seekTo(Duration(milliseconds: (v * 1000).round()));
        _showControls();
      case 'stop':
        Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  Future<void> _openCast() async {
    _hideTimer?.cancel();
    final device = await showModalBottomSheet<CastTarget>(
      context: context,
      backgroundColor: C.surface,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => const _CastPicker(),
    );
    if (device == null || !mounted) {
      if (mounted) _showControls();
      return;
    }
    final startAt = isLive ? 0.0 : player.state.position.inMilliseconds / 1000;
    _saveProgress();
    _castFrom = player.state.position;
    _castLength = player.state.duration;
    // On ferme le flux du téléphone (pas juste pause) : beaucoup d'abonnements n'autorisent
    // qu'un écran à la fois, sinon le serveur refuse la TV
    casting = true; // avant l'arrêt : aucune « reconnexion » automatique ne doit se lancer
    _gen++;
    _seekTimer?.cancel();
    _seekTarget = seekPreview.value = null;
    _countTimer?.cancel();
    _dropThumbs(); // les aperçus gardaient une connexion ouverte : la TV pouvait être refusée
    _relay?.close();
    _relay = null;
    await player.stop();
    if (!mounted) return;
    setState(() {
      casting = true;
      controlsVisible = false;
    });
    await CastController.I.start(
      device,
      url: _shareUrl(dlna: device.kind == TargetKind.dlna),
      title: item.shown,
      subtitle: item.subtitle,
      image: item.image,
      live: isLive,
      startAt: startAt,
      key: item.key,
      meta: item.meta,
      channel: item.streamId,
      length: _castLength!.inSeconds.toDouble(),
    );
  }

  /// Film regardé sur la TV depuis le téléphone : on retient aussi où il en est.
  void _saveCast() {
    final at = CastController.I.position, known = CastController.I.duration;
    final dur = known > 0 ? Duration(seconds: known.round()) : (_castLength ?? Duration.zero);
    if (isLive || item.meta['type'] == 'replay' || at < 1 || dur <= Duration.zero) return;
    final key = item.key, meta = item.meta;
    Future.microtask(() => AppState.I.saveProgress(key, Duration(seconds: at.round()), dur, meta));
  }

  Future<void> _stopCast() async {
    _saveCast();
    final pos = await CastController.I.stop();
    if (!mounted) return;
    setState(() => casting = false);
    // On rouvre le flux là où la TV s'est arrêtée
    if (!isLive) {
      _pendingSeek = _protect = pos > 1 ? Duration(milliseconds: (pos * 1000).round()) : _castFrom;
      _want(_pendingSeek);
    }
    _retrying = _loaded = _tracksApplied = _pictureChecked = false;
    _blind = 0;
    _lastProgressAt = DateTime.now();
    _openedAt = DateTime.now();
    await _openMedia();
    _showControls();
  }

  Future<void> _airPlay({bool pip = false}) async {
    _hideTimer?.cancel();
    final pos = player.state.position;
    // Le lecteur d'Apple ne connaît que le MP4 et le HLS : pour le reste, on cherche une version HLS
    final url = await _appleUrl();
    if (!mounted) return;
    if (url == null) {
      _showControls();
      return pip ? _flash('L’iPhone ne sait pas mettre ce fichier en mini-fenêtre', secs: 3) : _explainAirPlay();
    }
    // On ferme vraiment le flux : avec un abonnement à une connexion, le serveur refuserait l'autre lecteur
    casting = true;
    _gen++;
    _dropThumbs();
    await player.stop();
    var at = pos;
    // AirPlay : l'Apple TV va chercher la vidéo elle-même, sans dire qui elle est ; le serveur la refusait.
    // Elle la demande donc au téléphone, qui la demande au serveur.
    final relay = pip || (await TvLink.myAddresses()).isEmpty ? null : await CastProxy.start('', AppState.I.userAgent);
    try {
      final t = await Native.playNative(
        relay?.urlFor(url) ?? url,
        userAgent: relay == null ? AppState.I.userAgent : '',
        start: isLive ? 0 : pos.inMilliseconds / 1000,
        pip: pip,
      );
      if (!isLive && t > 1) at = Duration(milliseconds: (t * 1000).round());
    } catch (e) {
      ErrorLog.add('AirPlay : $e', null, where: 'info');
      if (mounted) _explainAirPlay();
    }
    relay?.close();
    if (!mounted) return;
    setState(() => casting = false);
    if (!isLive) {
      _pendingSeek = _protect = at;
      _want(at);
    }
    _retrying = _loaded = _tracksApplied = _pictureChecked = false;
    _lastProgressAt = _openedAt = DateTime.now();
    await _openMedia();
    _showControls();
  }

  Future<String?> _appleUrl() async {
    final u = _shareUrl();
    if (isLive || RegExp(r'\.(mp4|m4v|mov|m3u8)$', caseSensitive: false).hasMatch(u)) return u;
    // Certains serveurs donnent aussi les films en HLS
    final hls = u.replaceFirst(RegExp(r'\.\w+$'), '.m3u8');
    final c = HttpClient()
      ..userAgent = AppState.I.userAgent
      ..connectionTimeout = const Duration(seconds: 4);
    try {
      final r = await (await c.getUrl(Uri.parse(hls))).close().timeout(const Duration(seconds: 5));
      final head = await r.first.timeout(const Duration(seconds: 5));
      return r.statusCode == 200 && String.fromCharCodes(head.take(7)) == '#EXTM3U' ? hls : null;
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }

  void _explainAirPlay() => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('AirPlay ne sait pas lire ce fichier'),
          content: const Text('Apple ne lit que le MP4, et ce titre est dans un autre format.\n\n'
              '• TV avec UTOPIA : ouvre-la sur la TV, puis touche « Diffuser » ici.\n'
              '• Apple TV ou TV compatible AirPlay : centre de contrôle de l\'iPhone, « Recopie de l\'écran ».'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer')),
            TextButton(
                onPressed: () {
                  Navigator.pop(c);
                  _openCast();
                },
                child: const Text('Diffuser')),
          ],
        ),
      );

  Widget _buildCastOverlay() {
    return ListenableBuilder(
      listenable: CastController.I,
      builder: (context, _) {
        final c = CastController.I;
        final connecting = c.status == CastStatus.connecting || (c.status == CastStatus.playing && c.playerState.isEmpty);
        return Container(
          color: C.bg.withAlpha(0xF2),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cast_connected_rounded, size: 56, color: C.accent),
                const SizedBox(height: 12),
                Text('Lecture sur ${c.deviceName}',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(item.subtitle.isNotEmpty ? '${item.shown} · ${item.subtitle}' : item.shown,
                    textAlign: TextAlign.center, style: TextStyle(color: C.muted)),
                const SizedBox(height: 18),
                if (c.status == CastStatus.error)
                  Text(c.error ?? 'Erreur de diffusion',
                      textAlign: TextAlign.center, style: TextStyle(color: C.danger))
                else if (connecting)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      SizedBox(width: 10),
                      Text('Connexion…', style: TextStyle(color: C.muted)),
                    ],
                  )
                else ...[
                  if (!isLive && c.duration > 0)
                    StreamBuilder(
                      stream: Stream.periodic(const Duration(seconds: 1)),
                      builder: (_, __) => Text(
                        '${fmtDuration(Duration(seconds: c.position.round()))} / ${fmtDuration(Duration(seconds: c.duration.round()))}',
                        style: TextStyle(color: C.muted, fontFeatures: [FontFeature.tabularFigures()]),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isLive)
                        _CtrlButton(icon: Icons.replay_30_rounded, size: 36, tooltip: '-30 s', onTap: () => c.seekBy(-30)),
                      const SizedBox(width: 18),
                      _CtrlButton(
                        icon: c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        size: 52,
                        big: true,
                        tooltip: 'Lecture / pause',
                        onTap: c.playPause,
                      ),
                      const SizedBox(width: 18),
                      if (!isLive)
                        _CtrlButton(icon: Icons.forward_30_rounded, size: 36, tooltip: '+30 s', onTap: () => c.seekBy(30)),
                    ],
                  ),
                ],
                const SizedBox(height: 22),
                PillButton(
                  label: 'Arrêter la diffusion',
                  icon: Icons.cast_rounded,
                  autofocus: true,
                  onTap: _stopCast,
                ),
                const SizedBox(height: 10),
                Text(
                  c.target?.kind == TargetKind.utopia
                      ? 'Lu par UTOPIA sur ta TV : tu peux quitter cette page, ça continue.'
                      : "Garde UTOPIA ouverte ici. Tous les films ne passent pas en Chromecast ; avec UTOPIA ouverte sur la TV, si.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: C.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _onDoubleTap() {
    final w = MediaQuery.sizeOf(context).width;
    if (isLive) {
      _cycleFit();
      return;
    }
    if (_tapDownX < w * 0.38) {
      _seekBy(Duration(seconds: -AppState.I.seekStep));
      _setTapSide(-1);
    } else if (_tapDownX > w * 0.62) {
      _seekBy(Duration(seconds: AppState.I.seekStep));
      _setTapSide(1);
    } else {
      player.playOrPause();
    }
  }

  void _setTapSide(int side) {
    _tapTimer?.cancel();
    setState(() => _tapSide = side);
    _tapTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _tapSide = 0);
    });
  }

  IconData _stepIcon({required bool back}) => switch (AppState.I.seekStep) {
        5 => back ? Icons.replay_5_rounded : Icons.forward_5_rounded,
        10 => back ? Icons.replay_10_rounded : Icons.forward_10_rounded,
        30 => back ? Icons.replay_30_rounded : Icons.forward_30_rounded,
        _ => back ? Icons.fast_rewind_rounded : Icons.fast_forward_rounded,
      };

  Widget _buildControls(EpgEntry? nowEpg) {
    final wide = isWide(context);
    final subtitle = isLive
        ? (nowEpg != null ? '${fmtHour(nowEpg.start)} – ${fmtHour(nowEpg.end)}  ·  ${nowEpg.title}' : item.subtitle)
        : item.subtitle;
    final nextEpg = isLive ? epg.where((e) => e.start.isAfter(DateTime.now())).firstOrNull : null;

    return Stack(
      fit: StackFit.expand,
      children: [
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xCC000000), Color(0x00000000), Color(0x00000000), Color(0xE6000000)],
                stops: [0, 0.28, 0.55, 1],
              ),
            ),
          ),
        ),
        if (!isLive && !casting) _buildPauseInfo(wide),
        // Haut : retour + titre
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(wide ? 32 : 8, 8, wide ? 32 : 16, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (Native.isTv)
                    const SizedBox(width: 4)
                  else
                    _row(
                      _rowTop,
                      _CtrlButton(icon: Icons.arrow_back_rounded, tooltip: 'Retour', onTap: () => Navigator.of(context).pop()),
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (isLive) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(color: C.danger, borderRadius: BorderRadius.circular(4)),
                                  child: const Text('DIRECT',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Flexible(
                                child: Text(
                                  item.shown,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: wide ? 24 : 18, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                          if (subtitle.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white70, fontSize: 14)),
                            ),
                          if (nextEpg != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text('Ensuite ${fmtHour(nextEpg.start)}  ·  ${nextEpg.title}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white54, fontSize: 13)),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (item.image.isNotEmpty && isLive)
                    SizedBox(width: 64, height: 40, child: NetImage(item.image, fit: BoxFit.contain, label: item.title)),
                ],
              ),
            ),
          ),
        ),
        // Centre : lecture / pause (+ ±10 s)
        Center(
          child: _row(
            _rowCenter,
            Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isLive && widget.playlist.length > 1)
                _CtrlButton(icon: Icons.keyboard_arrow_up_rounded, size: 40, tooltip: 'Chaîne précédente', onTap: () => _zap(-1)),
              if (!isLive)
                _CtrlButton(
                  icon: _stepIcon(back: true),
                  size: 40,
                  tooltip: '-10 s',
                  onTap: () {
                    _seekBy(Duration(seconds: -AppState.I.seekStep));
                    _scheduleHide();
                  },
                ),
              SizedBox(width: wide ? 40 : 28),
              StreamBuilder<bool>(
                stream: player.stream.playing,
                initialData: player.state.playing,
                builder: (_, snap) => _CtrlButton(
                  focusNode: playFocus,
                  icon: (snap.data ?? false) ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 64,
                  big: true,
                  tooltip: 'Lecture / pause',
                  onTap: _togglePlay,
                ),
              ),
              SizedBox(width: wide ? 40 : 28),
              if (!isLive)
                _CtrlButton(
                  icon: _stepIcon(back: false),
                  size: 40,
                  tooltip: '+10 s',
                  onTap: () {
                    _seekBy(Duration(seconds: AppState.I.seekStep));
                    _scheduleHide();
                  },
                ),
              if (isLive && widget.playlist.length > 1)
                _CtrlButton(icon: Icons.keyboard_arrow_down_rounded, size: 40, tooltip: 'Chaîne suivante', onTap: () => _zap(1)),
            ],
          ),
          ),
        ),
        // Bas : barre de progression + options
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(wide ? 40 : 16, 0, wide ? 40 : 16, wide ? 24 : 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isLive)
                    _row(_rowSeek, _SeekBar(player: player, preview: seekPreview, focusNode: seekFocus, onSeek: _seekBy, onSeekTo: _seekTo, thumbs: () => _seekThumbs, seekNow: _seekNow, onInteract: _scheduleHide)),
                  if (isLive && nowEpg != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: nowEpg.progress,
                          minHeight: 3,
                          color: C.danger,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  _row(
                    _rowChips,
                    Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (_hasAction)
                        _CtrlChip(
                          focusNode: actionFocus,
                          highlight: true,
                          icon: _activeSeg != null ? Icons.fast_forward_rounded : Icons.skip_next_rounded,
                          label: _actionLabel,
                          onTap: _doAction,
                        ),
                      if (isLive && widget.playlist.length > 1)
                        _CtrlChip(
                          icon: Icons.list_rounded,
                          label: 'Chaînes',
                          onTap: () => _openChannels(),
                        ),
                      if (isLive && _versions.length > 1)
                        _CtrlChip(icon: Icons.high_quality_outlined, label: _versionName, onTap: _openQuality),
                      if (isLive && item.streamId != null)
                        _CtrlChip(icon: Icons.view_column_rounded, label: '2 chaînes', onTap: _openDual),
                      if (isLive)
                        _CtrlChip(
                          icon: AppState.I.isFav(item.key) ? Icons.star_rounded : Icons.star_outline_rounded,
                          label: AppState.I.isFav(item.key) ? 'Dans mes favoris' : 'Favori',
                          onTap: () async {
                            await AppState.I.toggleFav(item.key);
                            if (mounted) setState(() {});
                            _scheduleHide();
                          },
                        ),
                      _CtrlChip(icon: Icons.subtitles_outlined, label: 'Audio & sous-titres', onTap: _openTracks),
                      _CtrlChip(icon: Icons.aspect_ratio_rounded, label: _fitModes[fitIndex].name, onTap: _openFit),
                      if (!Native.isTv) _CtrlChip(icon: Icons.cast_rounded, label: 'Caster', onTap: _openCast),
                      if (Native.airPlaySupported)
                        _CtrlChip(icon: Icons.airplay_rounded, label: 'AirPlay', onTap: _airPlay),
                      if (Native.canPip || Native.airPlaySupported)
                        _CtrlChip(icon: Icons.picture_in_picture_alt_rounded, label: 'Mini-fenêtre', onTap: () => Native.canPip ? Native.pipNow() : _airPlay(pip: true)),
                      if (!isLive) _CtrlChip(icon: Icons.speed_rounded, label: 'Vitesse', onTap: _openSpeed),
                      _CtrlChip(icon: Bedtime.on ? Icons.bedtime_rounded : Icons.bedtime_outlined, label: Bedtime.label, onTap: _openBedtime),
                      if (hasNext && !(_hasAction && _activeSeg == null))
                        _CtrlChip(icon: Icons.skip_next_rounded, label: 'Épisode suivant', onTap: _playNext),
                    ],
                  ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------- Infos en pause ----------
  String _about = '', _with = '', _extra = '';
  String? _aboutKey;

  /// Résumé, acteurs et note : demandés à la première pause seulement.
  Future<void> _loadAbout() async {
    final key = item.key, meta = item.meta, s = AppState.I;
    if (_aboutKey == key) return;
    _aboutKey = key;
    _about = _with = _extra = '';
    if (meta['type'] == 'movie') {
      final i = await s.movieInfoCached(asInt(meta['id']));
      if (!mounted || i == null || item.key != key) return;
      setState(() {
        _about = i.plot;
        _with = i.cast;
        _extra = [yearOf(i.releaseDate), if (i.rating > 0) '★ ${i.rating.toStringAsFixed(1)}', i.genre].where((e) => e.isNotEmpty).join('  ·  ');
      });
    } else if (meta['type'] == 'episode') {
      final x = s.seriesById[asInt(meta['seriesId'])];
      if (x == null) return;
      setState(() {
        _about = item.plot.isNotEmpty ? item.plot : x.plot;
        _extra = [yearOf(x.year), if (x.rating > 0) '★ ${x.rating.toStringAsFixed(1)}', x.genre].where((e) => e.isNotEmpty).join('  ·  ');
      });
    }
  }

  Widget _buildPauseInfo(bool wide) => StreamBuilder<bool>(
        stream: player.stream.playing,
        initialData: player.state.playing,
        builder: (context, snap) {
          final dur = player.state.duration;
          if ((snap.data ?? true) || !_loaded || dur <= Duration.zero || seekPreview.value != null) return const SizedBox.shrink();
          if (_aboutKey != item.key) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _loadAbout() : null);
          final end = DateTime.now().add((dur - player.state.position) * (1 / player.state.rate));
          final h = MediaQuery.sizeOf(context).height;
          final w = math.min(420.0, MediaQuery.sizeOf(context).width * .30);
          return Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: w * 1.7 + 90,
            child: IgnorePointer(
              child: Container(
                // Le texte reste lisible sur une image claire
                decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xF2000000), Color(0xEB000000), Color(0xB8000000), Color(0x00000000)], stops: [0, .5, .72, 1])),
                padding: EdgeInsets.only(left: wide ? 44 : 60, top: h * (h < 460 ? .20 : .17)),
                alignment: Alignment.topLeft,
                child: SizedBox(width: w, child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Fin à ${fmtHour(end)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  if (_extra.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(_extra, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                  if (_about.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(_about, maxLines: h < 460 ? 4 : 7, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.4)),
                  ],
                  if (_with.isNotEmpty && h >= 460) ...[
                    const SizedBox(height: 8),
                    Text('Avec $_with', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                  ],
                ],
              )),
              ),
            ),
          );
        },
      );

  Widget _buildNextCard() {
    final next = widget.playlist[index + 1];
    return Positioned(
      right: 32,
      bottom: controlsVisible ? 150 : 40,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 300,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xEE15151C),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_countdown != null)
                Text('Épisode suivant dans $_countdown s', style: TextStyle(color: C.muted, fontSize: 12))
              else if (_creditsShown)
                Text('Épisode suivant', style: TextStyle(color: C.muted, fontSize: 12))
              else
                StreamBuilder<Duration>(
                  stream: player.stream.position,
                  initialData: player.state.position,
                  builder: (_, snap) {
                    final left = player.state.duration - (snap.data ?? Duration.zero);
                    return Text(
                        AppState.I.autoNext ? 'Épisode suivant dans ${math.max(0, left.inSeconds)} s' : 'Épisode suivant',
                        style: TextStyle(color: C.muted, fontSize: 12));
                  },
                ),
              if (_countdown != null) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(_countdown),
                    tween: Tween(
                      begin: 1 - _countdown! / AppState.I.autoNextDelay,
                      end: 1 - (_countdown! - 1) / AppState.I.autoNextDelay,
                    ),
                    duration: const Duration(seconds: 1),
                    builder: (_, v, __) => LinearProgressIndicator(
                      value: v.clamp(0.0, 1.0),
                      minHeight: 3,
                      backgroundColor: Colors.white12,
                      color: C.progress,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(next.subtitle.isNotEmpty ? next.subtitle : next.title,
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Row(
                children: [
                  PillButton(label: 'Lire', icon: Icons.play_arrow_rounded, primary: true, onTap: _playNext),
                  if (Native.isTv) ...[const SizedBox(width: 8), const _OkHint()],
                  const SizedBox(width: 8),
                  PillButton(
                      label: 'Masquer',
                      onTap: () {
                        _countTimer?.cancel();
                        setState(() {
                          _nextDismissed = true;
                          _countdown = null;
                        });
                      }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Bouton « Passer l'intro » (OK à la télécommande quand les commandes sont cachées).
  Widget _buildSkipButton(Segment g) {
    // Toujours affiché « sélectionné » : OK à la télécommande le déclenche directement.
    return Positioned(
      right: 32,
      bottom: controlsVisible ? 150 : 48,
      child: Focusable(
        onTap: () => _skip(g),
        radius: 12,
        focusScale: 1.05,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 18)],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.fast_forward_rounded, color: Colors.black, size: 26),
              const SizedBox(width: 10),
              Text(g.label, style: const TextStyle(color: Colors.black, shadows: [], fontWeight: FontWeight.w800, fontSize: 18)),
              if (Native.isTv) ...[const SizedBox(width: 12), const _OkHint(dark: true)],
            ],
          ),
        ),
      ),
    );
  }

  /// Bandeau de zapping : numéro, logo, nom et programme en cours de la chaîne visée.
  Widget _buildZapBanner(PlayItem it) {
    final id = it.streamId;
    final ch = id == null ? null : AppState.I.channelById[id];
    final pending = _zapIndex != index;
    return Positioned(
      left: 32,
      right: 32,
      bottom: 32,
      child: IgnorePointer(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xF0101016),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: pending ? C.accent : Colors.white12, width: 1.5),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 56,
                    child: Text(
                      ch != null && ch.num > 0 ? '${ch.num}' : '',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ),
                  Container(
                    width: 92,
                    height: 52,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(8)),
                    child: NetImage(it.image, label: it.title, fit: BoxFit.contain, cacheWidth: 200),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(it.title,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        if (id != null)
                          ValueListenableBuilder<List<EpgEntry>?>(
                            valueListenable: EpgCache.I.listen(id),
                            builder: (_, list, __) {
                              final now = list?.where((e) => e.isNow).firstOrNull;
                              if (now == null) {
                                return Text(list == null ? '…' : 'Pas de programme',
                                    style: TextStyle(color: C.muted, fontSize: 13));
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${fmtHour(now.start)} – ${fmtHour(now.end)}  ${now.title}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                                  const SizedBox(height: 5),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(2),
                                    child: LinearProgressIndicator(
                                      value: now.progress,
                                      minHeight: 3,
                                      backgroundColor: Colors.white12,
                                      color: C.progress,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                  if (pending) ...[
                    const SizedBox(width: 12),
                    Text('OK', style: TextStyle(color: C.muted, fontSize: 12, fontWeight: FontWeight.w700)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChannelPanel() {
    const itemH = 64.0;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => setState(() => showChannels = false),
            child: Container(color: Colors.black38),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: math.min(400, MediaQuery.sizeOf(context).width * 0.8),
          child: Material(
            color: const Color(0xF20A0A0E),
            child: SafeArea(
              right: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Text('Chaînes', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: _channelScroll,
                      itemExtent: itemH,
                      itemCount: widget.playlist.length,
                      itemBuilder: (_, i) {
                        final ch = widget.playlist[i];
                        final sel = i == index;
                        return ListTile(
                          focusNode: sel ? _channelFocus : null,
                          selected: sel,
                          selectedTileColor: Colors.white10,
                          leading: SizedBox(
                            width: 56,
                            height: 36,
                            child: NetImage(ch.image, fit: BoxFit.contain, label: ch.title, cacheWidth: 120),
                          ),
                          title: Text(ch.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: sel ? Icon(Icons.graphic_eq_rounded, color: C.accent) : null,
                          onTap: () => _jumpTo(i),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildError() {
    return Container(
      color: Colors.black87,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: SingleChildScrollView(
          child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.wifi_off_rounded, size: 52, color: C.muted),
          const SizedBox(height: 14),
          const Text('Lecture impossible', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            '$fatalError\n\nLe serveur ne répond pas ou refuse la connexion. '
            'Si ça arrive souvent, essaie un autre format live ou un autre User-Agent dans les Réglages.',
            textAlign: TextAlign.center,
            style: TextStyle(color: C.muted),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PillButton(label: 'Réessayer', icon: Icons.refresh_rounded, primary: true, focusNode: _retryFocus, onTap: _retryManually),
              const SizedBox(width: 10),
              PillButton(label: 'Retour', onTap: () => Navigator.of(context).pop()),
            ],
          ),
        ],
      )),
    );
  }
}

// ---------- Petits widgets du lecteur ----------

class _SheetTitle extends StatelessWidget {
  final String text;
  const _SheetTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
        child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted, letterSpacing: 1)),
      );
}

class _CtrlButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final bool big;
  final String tooltip;
  final FocusNode? focusNode;

  const _CtrlButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.size = 28,
    this.big = false,
    this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      focusNode: focusNode,
      onTap: onTap,
      builder: (focused) => Semantics(
        button: true,
        label: tooltip,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: EdgeInsets.all(big ? 14 : 10),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: focused ? Colors.white : (big ? Colors.white.withValues(alpha: 0.16) : Colors.transparent),
            ),
            child: Icon(icon, size: size, color: focused ? Colors.black : Colors.white),
          ),
      ),
    );
  }
}

class _CtrlChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final FocusNode? focusNode;
  final bool highlight;
  const _CtrlChip({required this.icon, required this.label, required this.onTap, this.focusNode, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      focusNode: focusNode,
      onTap: onTap,
      builder: (focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: focused ? Colors.white : (highlight ? C.accent.withValues(alpha: 0.35) : Colors.white.withValues(alpha: 0.08)),
            borderRadius: BorderRadius.circular(20),
            border: highlight && !focused ? Border.all(color: C.accent, width: 1.5) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: focused ? Colors.black : Colors.white),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                    color: focused ? Colors.black : Colors.white,
                    shadows: focused ? const [] : null,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  )),
            ],
          ),
        ),
    );
  }
}

/// Petite pastille « OK » : indique que la touche OK de la télécommande déclenche le bouton.
class _OkHint extends StatelessWidget {
  final bool dark;
  const _OkHint({this.dark = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          border: Border.all(color: dark ? Colors.black45 : Colors.white38),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text('OK', style: TextStyle(color: dark ? Colors.black54 : Colors.white60, fontSize: 12, fontWeight: FontWeight.w800)),
      );
}

class _DoubleTapRipple extends StatelessWidget {
  final int side;
  const _DoubleTapRipple({required this.side});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Align(
        alignment: side < 0 ? Alignment.centerLeft : Alignment.centerRight,
        child: FractionallySizedBox(
          widthFactor: 0.35,
          heightFactor: 1,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: side < 0
                  ? const BorderRadius.horizontal(right: Radius.circular(400))
                  : const BorderRadius.horizontal(left: Radius.circular(400)),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(side < 0 ? Icons.fast_rewind_rounded : Icons.fast_forward_rounded, size: 36),
                const SizedBox(height: 4),
                Text('${side < 0 ? '-' : '+'}${AppState.I.seekStep} s', style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Barre de progression : glisser au doigt, ou ←/→ à la télécommande.
class _SeekBar extends StatefulWidget {
  final Player player;
  final ValueNotifier<Duration?> preview; // position visée pendant qu'on appuie sur ←/→
  final FocusNode focusNode;
  final void Function(Duration) onSeek, onSeekTo;
  final Thumbs? Function() thumbs;
  final bool Function() seekNow;
  final VoidCallback onInteract;

  const _SeekBar(
      {required this.player, required this.preview, required this.focusNode, required this.onSeek, required this.onSeekTo, required this.thumbs, required this.seekNow, required this.onInteract});

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  final _subs = <StreamSubscription>[];
  Duration pos = Duration.zero, dur = Duration.zero, buf = Duration.zero;
  double? dragFraction;
  bool focused = false;
  int _repeat = 0;

  @override
  void initState() {
    super.initState();
    final p = widget.player;
    pos = p.state.position;
    dur = p.state.duration;
    buf = p.state.buffer;
    _subs.add(p.stream.position.listen((v) {
      if (!mounted || dragFraction != null) return;
      final want = widget.preview.value;
      // Vidéo repartie à la position visée : on lâche l'aperçu
      if (want != null && (v - want).abs() < const Duration(seconds: 4)) widget.preview.value = null;
      // mpv envoie la position à chaque image : inutile de redessiner la barre 25 fois par seconde
      if (v.inSeconds != pos.inSeconds) setState(() => pos = v);
    }));
    widget.preview.addListener(_onPreview);
    _subs.add(p.stream.duration.listen((v) {
      if (mounted) setState(() => dur = v);
    }));
    _subs.add(p.stream.buffer.listen((v) {
      if (mounted && (v - buf).inSeconds.abs() >= 1) setState(() => buf = v);
    }));
  }

  void _onPreview() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.preview.removeListener(_onPreview);
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  double get _fraction {
    if (dragFraction != null) return dragFraction!;
    final want = widget.preview.value;
    if (want != null && dur.inMilliseconds > 0) return (want.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0);
    if (dur.inMilliseconds <= 0) return 0;
    return (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0);
  }

  void _dragTo(double dx, double width) {
    setState(() => dragFraction = (dx / width).clamp(0.0, 1.0));
    if (dur > Duration.zero) widget.thumbs()?.want(dur * dragFraction!);
    widget.onInteract();
  }

  void _commit() {
    if (dragFraction != null && dur > Duration.zero) {
      final target = Duration(milliseconds: (dur.inMilliseconds * dragFraction!).round());
      widget.onSeekTo(target);
      pos = target;
    }
    setState(() => dragFraction = null);
  }

  void _drop() {
    if (!mounted || dragFraction == null) return;
    widget.thumbs()?.done();
    setState(() => dragFraction = null);
  }

  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (e is KeyUpEvent) {
      _repeat = 0;
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey;
    if (e is KeyDownEvent &&
        (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.gameButtonA)) {
      if (!widget.seekNow()) widget.player.playOrPause();
      widget.onInteract();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      _repeat = e is KeyRepeatEvent ? _repeat + 1 : 0;
      // Maintenir la touche accélère : le pas choisi dans les réglages, puis 30 s, puis 60 s
      final base = AppState.I.seekStep;
      final step = _repeat > 12 ? math.max(60, base) : (_repeat > 4 ? math.max(30, base) : base);
      widget.onSeek(Duration(seconds: k == LogicalKeyboardKey.arrowLeft ? -step : step));
      widget.onInteract();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Le petit rectangle au-dessus de la barre : l'image de l'endroit visé et son heure.
  Widget _thumb(double w, Duration at) {
    final t = widget.thumbs();
    final bw = isWide(context) ? 224.0 : 168.0;
    Widget box(ui.Image? img, bool ready, String why) => Container(
          width: bw,
          height: bw * 9 / 16,
          clipBehavior: Clip.antiAlias,
          foregroundDecoration: BoxDecoration(border: Border.all(color: Colors.white, width: 2), borderRadius: BorderRadius.circular(10)),
          decoration: BoxDecoration(color: const Color(0xFF15151C), borderRadius: BorderRadius.circular(10)),
          // Image d'à côté en attendant la bonne : assombrie
          alignment: Alignment.center,
          child: img == null
              ? why.isNotEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text('Aperçu indisponible\n$why', textAlign: TextAlign.center, maxLines: 4, style: const TextStyle(fontSize: 12, color: Colors.white70)))
                  : const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white70))
              : RawImage(width: bw, height: bw * 9 / 16, image: img, fit: BoxFit.cover, color: ready ? null : Colors.black45, colorBlendMode: BlendMode.srcATop),
        );
    return Positioned(
      left: (w * _fraction - bw / 2).clamp(0.0, math.max(0.0, w - bw)),
      bottom: 34,
      child: IgnorePointer(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (t != null)
              ListenableBuilder(listenable: Listenable.merge([t.image, t.ready]), builder: (_, __) => box(t.image.value, t.ready.value, t.dead ? t.why : '')),
            const SizedBox(height: 6),
            Text(fmtDuration(at),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, shadows: [Shadow(blurRadius: 6)], fontFeatures: [FontFeature.tabularFigures()])),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shownPos = dragFraction != null
        ? Duration(milliseconds: (dur.inMilliseconds * dragFraction!).round())
        : (widget.preview.value ?? pos);
    final bufFrac = dur.inMilliseconds > 0 ? (buf.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0) : 0.0;
    return Focus(
      focusNode: widget.focusNode,
      onKeyEvent: _onKey,
      onFocusChange: (f) => setState(() => focused = f),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(fmtDuration(shownPos), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              final w = c.maxWidth;
              final thumb = focused || dragFraction != null ? 18.0 : 12.0;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (d) => _dragTo(d.localPosition.dx, w),
                onHorizontalDragUpdate: (d) => _dragTo(d.localPosition.dx, w),
                onHorizontalDragEnd: (_) => _commit(),
                onHorizontalDragCancel: _drop,
                onTapCancel: _drop, // sinon la barre restait bloquée là où le doigt s'était posé
                onTapDown: (d) => _dragTo(d.localPosition.dx, w),
                onTapUp: (_) => _commit(),
                child: SizedBox(
                  height: 36,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        height: focused ? 6 : 4,
                        decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(3)),
                      ),
                      Container(
                        width: w * bufFrac,
                        height: focused ? 6 : 4,
                        decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(3)),
                      ),
                      Container(
                        width: w * _fraction,
                        height: focused ? 6 : 4,
                        decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(3)),
                      ),
                      Positioned(
                        left: (w * _fraction) - thumb / 2,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          width: thumb,
                          height: thumb,
                          decoration: BoxDecoration(
                            color: focused ? Colors.white : C.accent,
                            shape: BoxShape.circle,
                            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 6)],
                          ),
                        ),
                      ),
                      if (dur > Duration.zero && (dragFraction != null || widget.preview.value != null)) _thumb(w, shownPos),
                    ],
                  ),
                ),
              );
            }),
          ),
          SizedBox(
            width: 72,
            child: Text(
              dur > Duration.zero ? '-${fmtDuration(dur - shownPos)}' : '--:--',
              textAlign: TextAlign.right,
              style: const TextStyle(color: Colors.white70, fontFeatures: [FontFeature.tabularFigures()]),
            ),
          ),
        ],
      ),
    );
  }
}


/// Appareils trouvés sur le réseau (Chromecast + TV DLNA), affichés au fur et à mesure.
class _CastPicker extends StatefulWidget {
  const _CastPicker();

  @override
  State<_CastPicker> createState() => _CastPickerState();
}

class _CastPickerState extends State<_CastPicker> {
  List<CastTarget> devices = [];
  bool searching = true;
  StreamSubscription<List<CastTarget>>? _sub;

  @override
  void initState() {
    super.initState();
    _search();
  }

  void _search() {
    _sub?.cancel();
    setState(() {
      devices = [];
      searching = true;
    });
    _sub = CastDiscovery.search().listen(
      (list) {
        if (mounted) setState(() => devices = list);
      },
      onDone: () {
        if (mounted) setState(() => searching = false);
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            const _SheetTitle('Diffuser sur'),
            for (var i = 0; i < devices.length; i++)
              ListTile(
                autofocus: i == 0,
                leading: Icon(switch (devices[i].kind) {
                  TargetKind.utopia => Icons.connected_tv_rounded,
                  TargetKind.chromecast => Icons.cast_rounded,
                  TargetKind.dlna => Icons.tv_rounded,
                }),
                title: Text(devices[i].name),
                subtitle: Text(
                  switch (devices[i].kind) {
                    TargetKind.utopia => 'UTOPIA est ouverte dessus · tous les films passent',
                    TargetKind.chromecast => 'Chromecast · ${devices[i].model}',
                    TargetKind.dlna => 'TV (DLNA) · ${devices[i].model}',
                  },
                  style: TextStyle(color: C.muted, fontSize: 12),
                ),
                onTap: () => Navigator.pop(context, devices[i]),
              ),
            if (searching)
              ListTile(
                autofocus: true,
                onTap: () {}, // garde la sélection visible pendant la recherche
                leading: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                title: Text('Recherche sur le Wi-Fi…'),
                subtitle: Text('Le mieux : ouvre UTOPIA sur ta TV, elle apparaîtra ici', style: TextStyle(color: C.muted, fontSize: 12)),
              )
            else ...[
              if (CastDiscovery.blocked)
                ListTile(
                  leading: Icon(Icons.lock_outline_rounded, color: C.danger),
                  title: const Text("L'iPhone bloque la recherche"),
                  subtitle: const Text('Touche ici, puis active « Réseau local » et reviens chercher.'),
                  onTap: Native.openSettings,
                )
              else if (CastDiscovery.otherAccount && !devices.any((d) => d.kind == TargetKind.utopia))
                ListTile(
                  leading: Icon(Icons.info_outline_rounded, color: C.muted),
                  title: const Text('Une TV a UTOPIA, avec un autre abonnement'),
                  subtitle: const Text('Il faut le même abonnement sur la TV et sur ce téléphone.'),
                )
              else if (devices.isEmpty)
                ListTile(
                  leading: Icon(Icons.portable_wifi_off_rounded, color: C.muted),
                  title: const Text('Aucun appareil trouvé'),
                  subtitle: const Text('Allume la TV, ouvre UTOPIA dessus et vérifie que les deux sont sur le même Wi-Fi.'),
                ),
              ListTile(
                autofocus: devices.isEmpty,
                leading: const Icon(Icons.refresh_rounded),
                title: const Text('Chercher à nouveau'),
                onTap: _search,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
