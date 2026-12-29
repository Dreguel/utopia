import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' hide Video;

import '../core/app_state.dart';
import '../core/errors.dart';
import '../core/native.dart';
import '../player/audio_out.dart';
import 'trailer.dart';

/// Flux vidéo d'une bande-annonce, lu par le vrai lecteur de l'appli (décodage matériel) :
/// bien plus fluide que la page YouTube, qui saccade sur les petites box.
class TrailerSource {
  final String video;
  final String? audio; // piste audio séparée (YouTube sépare image et son en HD)
  final String? userAgent;
  final String label; // ex. « 720p · HLS », affiché pour savoir ce qui est lu
  const TrailerSource(this.video, {this.audio, this.userAgent, this.label = ''});
}

const _iosUa = 'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)';

final _resolved = <String, Future<TrailerSource?>>{};
final _when = <String, DateTime>{};

/// Résolution gardée en mémoire : lancée dès qu'on se place sur « Bande-annonce »,
/// elle est en général déjà prête quand on appuie sur OK.
Future<TrailerSource?> resolveTrailer(String id) {
  final key = '$id@${AppState.I.trailerMaxHeight}';
  // Les adresses vidéo de YouTube expirent au bout de quelques heures
  if (DateTime.now().difference(_when[key] ?? DateTime(2000)).inHours >= 3) {
    _resolved.remove(key);
    _when.remove(key);
  }
  final f = _resolved[key] ??= _resolve(id);
  _when.putIfAbsent(key, DateTime.now);
  f.then((r) {
    if (r == null) _resolved.remove(key); // on pourra réessayer
  });
  return f;
}

Future<TrailerSource?> _resolve(String id) async {
  final maxH = AppState.I.trailerMaxHeight;
  // Plus fluide : pas plus de 30 images/s (le 60 i/s fait souffrir les petites box), puis la meilleure taille
  int byQuality(VideoStreamInfo a, VideoStreamInfo b) {
    final fa = a.framerate.framesPerSecond > 31 ? 1 : 0, fb = b.framerate.framesPerSecond > 31 ? 1 : 0;
    if (fa != fb) return fa.compareTo(fb);
    return b.videoResolution.height.compareTo(a.videoResolution.height);
  }

  // 1. HLS (client iOS) : petits morceaux muxés image + son, démarrage rapide, jamais bridé
  final yt = YoutubeExplode();
  try {
    final m = await yt.videos.streams
        .getManifest(id, ytClients: [YoutubeApiClient.ios])
        .timeout(const Duration(seconds: 8));
    final hls = m.hls
        .whereType<HlsMuxedStreamInfo>()
        .where((s) => s.videoResolution.height <= maxH && s.videoCodec.startsWith('avc'))
        .toList()
      ..sort(byQuality);
    if (hls.isNotEmpty) {
      final h = hls.first;
      return TrailerSource(h.url.toString(), userAgent: _iosUa, label: '${h.videoResolution.height}p · ${h.framerate.framesPerSecond.round()} i/s');
    }
    ErrorLog.add('Bande-annonce : pas de flux HLS pour $id', null, where: 'trailer');
  } catch (e) {
    ErrorLog.add('Bande-annonce (HLS) : $e', null, where: 'trailer');
  } finally {
    yt.close();
  }
  // 2. Image et son séparés (client Android VR)
  final yt2 = YoutubeExplode();
  try {
    final m = await yt2.videos.streams
        .getManifest(id, ytClients: [YoutubeApiClient.androidVr])
        .timeout(const Duration(seconds: 8));
    final vids = m.videoOnly
        .where((s) =>
            s.container == StreamContainer.mp4 && s.videoCodec.startsWith('avc') && s.videoResolution.height <= maxH)
        .toList()
      ..sort(byQuality);
    final auds = m.audioOnly.where((s) => s.container == StreamContainer.mp4).toList()
      ..sort((a, b) => b.bitrate.compareTo(a.bitrate));
    if (vids.isNotEmpty && auds.isNotEmpty) {
      final v = vids.first;
      return TrailerSource(v.url.toString(), audio: auds.first.url.toString(), label: '${v.videoResolution.height}p · ${v.framerate.framesPerSecond.round()} i/s');
    }
    final mux = m.muxed.toList()..sort((a, b) => b.videoResolution.height.compareTo(a.videoResolution.height));
    if (mux.isNotEmpty) return TrailerSource(mux.first.url.toString(), label: '${mux.first.videoResolution.height}p');
  } catch (e) {
    ErrorLog.add('Bande-annonce (Android) : $e', null, where: 'trailer');
  } finally {
    yt2.close();
  }
  return null;
}

class TrailerPlayerScreen extends StatefulWidget {
  final String videoId;
  final String title;
  const TrailerPlayerScreen({super.key, required this.videoId, required this.title});

  @override
  State<TrailerPlayerScreen> createState() => _TrailerPlayerScreenState();
}

class _TrailerPlayerScreenState extends State<TrailerPlayerScreen> {
  Player? player;
  VideoController? controller;
  final _focus = FocusNode(debugLabel: 'bande-annonce');
  final _subs = <StreamSubscription>[];
  bool playing = false, paused = false, showInfo = true, _fallen = false;
  String _src = '';
  Duration pos = Duration.zero, dur = Duration.zero;
  Timer? _infoTimer;

  @override
  void initState() {
    super.initState();
    _start();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  Future<void> _start() async {
    final src = await resolveTrailer(widget.videoId);
    if (!mounted) return;
    if (src == null) return _fallback();
    _src = src.label;
    final p = Player(configuration: const PlayerConfiguration(title: 'UTOPIA', bufferSize: 32 * 1024 * 1024));
    final c = VideoController(p, configuration: VideoControllerConfiguration(enableHardwareAcceleration: AppState.I.hwDecode));
    setState(() {
      player = p;
      controller = c;
    });
    _subs.add(p.stream.playing.listen((v) {
      if (!mounted) return;
      setState(() {
        if (v) playing = true;
        paused = !v && playing;
        if (paused) showInfo = true;
      });
      if (v) _hideInfoSoon();
    }));
    _subs.add(p.stream.position.listen((v) {
      if (mounted && v.inSeconds != pos.inSeconds) setState(() => pos = v);
    }));
    _subs.add(p.stream.duration.listen((v) {
      if (mounted) setState(() => dur = v);
    }));
    _subs.add(p.stream.completed.listen((done) {
      if (done && mounted) Navigator.of(context).maybePop();
    }));
    _subs.add(p.stream.error.listen((e) {
      // (mpv signale aussi de simples avertissements : on note, sans abandonner)
      ErrorLog.add('Bande-annonce (lecture) : $e', null, where: 'trailer');
    }));
    // Quelques secondes d'avance avant de démarrer : lecture sans à-coups ensuite
    final props = {
      ...AudioOut.of(p),
      if (src.userAgent != null) 'user-agent': src.userAgent!,
      'cache': 'yes',
      'demuxer-readahead-secs': '30',
      'cache-pause-initial': 'yes',
      'cache-pause-wait': '2',
      'demuxer-lavf-analyzeduration': '1',
    };
    for (final e in props.entries) {
      if (!mounted) return; // page quittée pendant la préparation : le lecteur est déjà fermé
      try {
        await (p.platform as dynamic).setProperty(e.key, e.value);
      } catch (_) {}
    }
    if (!mounted) return;
    await p.open(Media(src.video), play: src.audio == null);
    if (!mounted) return;
    if (src.audio != null) {
      await p.setAudioTrack(AudioTrack.uri(src.audio!));
      await p.play();
    }
    // Rien au bout de 15 s : on passe au lecteur YouTube
    Timer(const Duration(seconds: 15), () {
      if (mounted && !playing) {
        ErrorLog.add('Bande-annonce : rien après 15 s, passage à YouTube', null, where: 'trailer');
        _fallback();
      }
    });
  }

  /// Flux introuvable (YouTube a changé quelque chose…) : la page YouTube prend le relais.
  void _fallback() {
    if (_fallen || !mounted) return;
    _fallen = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, __, ___) => TrailerScreen(videoId: widget.videoId, title: widget.title),
    ));
  }

  void _hideInfoSoon() {
    _infoTimer?.cancel();
    _infoTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && !paused) setState(() => showInfo = false);
    });
  }

  void _seek(int s) {
    final p = player;
    if (p == null) return;
    var t = p.state.position + Duration(seconds: s);
    if (t < Duration.zero) t = Duration.zero;
    p.seek(t);
    setState(() => showInfo = true);
    _hideInfoSoon();
  }

  @override
  void dispose() {
    _infoTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    if (player != null) unawaited(AudioOut.close(player!));
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.gameButtonA) {
      if (e is KeyDownEvent) player?.playOrPause();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.mediaRewind) {
      _seek(-10);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.mediaFastForward) {
      _seek(10);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      setState(() => showInfo = true);
      _hideInfoSoon();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final frac = dur.inMilliseconds > 0 ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0) : 0.0;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            player?.playOrPause();
            setState(() => showInfo = true);
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (c != null) Video(controller: c, controls: NoVideoControls, fill: Colors.black),
              if (!playing) const Center(child: CircularProgressIndicator()),
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: showInfo ? 1 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: Stack(
                    children: [
                      Align(
                        alignment: Alignment.topLeft,
                        child: SafeArea(
                          child: Container(
                            margin: const EdgeInsets.all(24),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            decoration:
                                BoxDecoration(color: const Color(0xB3000000), borderRadius: BorderRadius.circular(12)),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('BANDE-ANNONCE',
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.5,
                                        color: Colors.white.withValues(alpha: 0.7))),
                                const SizedBox(height: 2),
                                Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                                const SizedBox(height: 4),
                                Text(paused ? 'En pause · OK pour reprendre' : 'OK : pause   ←/→ : 10 s   Retour : quitter',
                                    style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
                                if (_src.isNotEmpty)
                                  Text('Lecteur UTOPIA · $_src',
                                      style: const TextStyle(fontSize: 11.5, color: Colors.white54)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (playing)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: SafeArea(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(40, 0, 40, 28),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                    value: frac, minHeight: 4, backgroundColor: Colors.white24, color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (!Native.isTv)
                SafeArea(
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close_rounded, size: 28),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
