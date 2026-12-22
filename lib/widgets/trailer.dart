import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../core/app_state.dart';
import '../core/native.dart';
import '../core/tmdb.dart';
import '../core/models.dart';
import 'trailer_native.dart';

final _ytId = RegExp(r'(?:v=|youtu\.be/|embed/|shorts/)([A-Za-z0-9_-]{11})');

/// Identifiant YouTube à partir de ce que donne le serveur (identifiant seul ou lien complet).
String? youtubeId(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(s)) return s;
  return _ytId.firstMatch(s)?.group(1);
}

/// Bande-annonce d'un film : celle du serveur, sinon celle de TMDB.
/// TMDB d'abord (bande-annonce officielle choisie avec soin), celle du serveur en secours
/// (souvent une vidéo quelconque, en basse qualité).
Future<String?> movieTrailer(Movie m, MovieInfo? info) async {
  if (Tmdb.available) {
    try {
      final date = info?.releaseDate ?? '';
      final id =
          (info?.tmdb ?? 0) > 0 ? info!.tmdb : await Tmdb.findMovie(m.name, date.length >= 4 ? date.substring(0, 4) : '');
      final t = id == null ? null : await Tmdb.trailer('movie', id);
      if (t != null) return t;
    } catch (_) {}
  }
  return youtubeId(info?.trailer ?? '');
}

Future<String?> seriesTrailer(int tmdb, String serverTrailer) async {
  if (Tmdb.available && tmdb > 0) {
    try {
      final t = await Tmdb.trailer('tv', tmdb);
      if (t != null) return t;
    } catch (_) {}
  }
  return youtubeId(serverTrailer);
}

/// Faut-il lancer les bandes-annonces automatiquement ?
bool get trailersWanted => AppState.I.trailers && !AppState.I.lite && (Platform.isAndroid || Platform.isIOS);

/// Page web du lecteur YouTube : démarre sans qu'on touche l'écran, et prévient via `onMessage`.
WebViewController _webPlayer(String html, void Function(String) onMessage) {
  PlatformWebViewControllerCreationParams params = const PlatformWebViewControllerCreationParams();
  if (WebViewPlatform.instance is WebKitWebViewPlatform) {
    params = WebKitWebViewControllerCreationParams(
      allowsInlineMediaPlayback: true,
      mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
    );
  }
  final c = WebViewController.fromPlatformCreationParams(params)
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setBackgroundColor(Colors.black)
    ..addJavaScriptChannel('Bridge', onMessageReceived: (m) => onMessage(m.message));
  if (c.platform is AndroidWebViewController) {
    (c.platform as AndroidWebViewController).setMediaPlaybackRequiresUserGesture(false);
  }
  c.loadHtmlString(html, baseUrl: 'https://dreguel.github.io/');
  return c;
}

/// Lecteur YouTube muet, sans commandes, posé à la place de l'image.
/// Il n'apparaît qu'une fois la vidéo réellement lancée, et disparaît dès qu'on quitte la page
/// (lecture d'un film, retour) ou que l'appli passe en arrière-plan.
class TrailerBackdrop extends StatefulWidget {
  final String videoId;
  final bool sound;
  const TrailerBackdrop({super.key, required this.videoId, required this.sound});

  @override
  State<TrailerBackdrop> createState() => _TrailerBackdropState();
}

class _TrailerBackdropState extends State<TrailerBackdrop> with WidgetsBindingObserver {
  WebViewController? _c;
  bool playing = false;
  bool stopped = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _create();
  }

  String _html(String id) => '''
<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;padding:0;background:#000;overflow:hidden;height:100%}#p{position:absolute;top:0;left:0;width:100%;height:100%}</style>
</head><body><div id="p"></div>
<script src="https://www.youtube.com/iframe_api"></script>
<script>
var player;
function onYouTubeIframeAPIReady(){
  player=new YT.Player('p',{videoId:'$id',host:'https://www.youtube-nocookie.com',
    playerVars:{autoplay:1,mute:1,controls:0,disablekb:1,fs:0,iv_load_policy:3,modestbranding:1,playsinline:1,rel:0,cc_load_policy:0,origin:'https://dreguel.github.io'},
    events:{
      onReady:function(e){e.target.mute();e.target.playVideo();},
      onStateChange:function(e){if(e.data==1){try{document.activeElement&&document.activeElement.blur();}catch(x){}Bridge.postMessage('playing');}if(e.data==0)Bridge.postMessage('ended');},
      onError:function(e){Bridge.postMessage('error');}
    }});
}
function setMuted(m){if(!player||!player.mute)return;if(m){player.mute();}else{player.unMute();player.setVolume(80);}}
function stopVideo(){if(player&&player.stopVideo)player.stopVideo();}
</script></body></html>''';

  void _create() {
    _c = _webPlayer(_html(widget.videoId), (m) {
        if (!mounted) return;
        if (m == 'playing') {
          setState(() => playing = true);
          if (widget.sound) _c?.runJavaScript('setMuted(false)');
        } else {
          setState(() => stopped = true); // fin ou erreur : on revient à l'image
        }
      });
  }

  @override
  void didUpdateWidget(TrailerBackdrop old) {
    super.didUpdateWidget(old);
    if (old.sound != widget.sound && playing) _c?.runJavaScript('setMuted(${!widget.sound})');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed && !stopped) {
      _c?.runJavaScript('stopVideo()');
      setState(() => stopped = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.runJavaScript('stopVideo()');
    _c?.loadRequest(Uri.parse('about:blank'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Une autre page passe par-dessus (lecteur…) : on arrête pour de bon
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (!current && !stopped) {
      stopped = true;
      _c?.runJavaScript('stopVideo()');
    }
    if (stopped || _c == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeFocus(
        child: AnimatedOpacity(
          opacity: playing ? 1 : 0,
          duration: const Duration(milliseconds: 700),
          child: ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: 1280,
                height: 720,
                // Léger zoom : cache les bords et le titre YouTube
                child: Transform.scale(scale: 1.12, child: WebViewWidget(controller: _c!)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bandes-annonces possibles ici (lecteur YouTube intégré : Android et iPhone/iPad).
bool get trailersSupported => Platform.isAndroid || Platform.isIOS;

final _ids = <String, Future<String?>>{};

/// Identifiant YouTube d'un titre, cherché une seule fois.
Future<String?> _trailerId(String key, Future<String?> Function() find) {
  final f = _ids[key] ??= find().catchError((_) => null);
  f.then((id) {
    if (id == null) _ids.remove(key);
  });
  return f;
}

/// À appeler quand le bouton « Bande-annonce » prend le focus : tout est préparé en fond
/// (recherche + flux vidéo), pour que la lecture démarre presque tout de suite au clic.
void prefetchTrailer(String key, Future<String?> Function() find) {
  _trailerId(key, find).then((id) {
    if (id != null) resolveTrailer(id);
  });
}

/// Ouvre la bande-annonce en plein écran avec le son. Rien n'est chargé tant qu'on ne va pas
/// sur le bouton : aucune lenteur ajoutée à la fiche.
Future<void> openTrailer(BuildContext context, String key, String title, Future<String?> Function() find,
    void Function(String) toast) async {
  var done = false;
  // Petit message seulement si la recherche (TMDB) prend un moment
  Future.delayed(const Duration(milliseconds: 400), () {
    if (!done && context.mounted) toast('Recherche de la bande-annonce…');
  });
  final id = await _trailerId(key, find);
  done = true;
  if (!context.mounted) return;
  if (id == null) {
    toast('Pas de bande-annonce trouvée pour ce titre');
    return;
  }
  await Navigator.of(context).push(PageRouteBuilder(
    opaque: true,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    // Lecteur de l'appli (fluide) ; la page YouTube ne sert que de secours
    pageBuilder: (_, __, ___) => TrailerPlayerScreen(videoId: id, title: title),
  ));
}

class TrailerScreen extends StatefulWidget {
  final String videoId;
  final String title;
  const TrailerScreen({super.key, required this.videoId, required this.title});

  @override
  State<TrailerScreen> createState() => _TrailerScreenState();
}

class _TrailerScreenState extends State<TrailerScreen> {
  WebViewController? _c;
  final _focus = FocusNode(debugLabel: 'bande-annonce');
  bool playing = false, paused = false, failed = false, showInfo = true;
  Timer? _infoTimer;

  String _html(String id) => '''
<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;padding:0;background:#000;overflow:hidden;height:100%}#p{position:absolute;left:0;width:100%;top:-16vh;height:132vh}</style>
</head><body><div id="p"></div>
<script src="https://www.youtube.com/iframe_api"></script>
<script>
var player;
function onYouTubeIframeAPIReady(){
  player=new YT.Player('p',{videoId:'$id',host:'https://www.youtube-nocookie.com',
    playerVars:{autoplay:1,controls:0,disablekb:1,fs:0,iv_load_policy:3,modestbranding:1,playsinline:1,rel:0,cc_load_policy:0,hl:'fr',vq:'hd1080',origin:'https://dreguel.github.io'},
    events:{
      onReady:function(e){try{e.target.setPlaybackQuality('hd1080');}catch(x){}e.target.unMute();e.target.setVolume(90);e.target.playVideo();},
      onStateChange:function(e){
        if(e.data==1){try{document.activeElement&&document.activeElement.blur();}catch(x){}Bridge.postMessage('playing');}
        if(e.data==2)Bridge.postMessage('paused');
        if(e.data==0)Bridge.postMessage('ended');},
      onError:function(e){Bridge.postMessage('error');}
    }});
}
function toggle(){if(!player)return;if(player.getPlayerState()==1){player.pauseVideo();}else{player.playVideo();}}
function seek(d){if(!player||!player.getCurrentTime)return;player.seekTo(Math.max(0,player.getCurrentTime()+d),true);}
function stopVideo(){if(player&&player.stopVideo)player.stopVideo();}
</script></body></html>''';

  @override
  void initState() {
    super.initState();
    _c = _webPlayer(_html(widget.videoId), (m) {
        if (!mounted) return;
        switch (m) {
          case 'playing':
            setState(() {
              playing = true;
              paused = false;
            });
            _hideInfoSoon();
          case 'paused':
            setState(() {
              paused = true;
              showInfo = true;
            });
          case 'ended':
            Navigator.of(context).maybePop();
          default:
            setState(() => failed = true);
        }
      });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  void _hideInfoSoon() {
    _infoTimer?.cancel();
    _infoTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && !paused) setState(() => showInfo = false);
    });
  }

  @override
  void dispose() {
    _infoTimer?.cancel();
    _c?.runJavaScript('stopVideo()');
    _c?.loadRequest(Uri.parse('about:blank'));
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
      if (e is KeyDownEvent) _c?.runJavaScript('toggle()');
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.mediaRewind) {
      _c?.runJavaScript('seek(-10)');
      setState(() => showInfo = true);
      _hideInfoSoon();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.mediaFastForward) {
      _c?.runJavaScript('seek(10)');
      setState(() => showInfo = true);
      _hideInfoSoon();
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
    final c = _c;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _c?.runJavaScript('toggle()');
            setState(() => showInfo = true);
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              // La page YouTube ne prend jamais le focus : la télécommande reste à l'appli
              if (c != null && !failed)
                IgnorePointer(child: ExcludeFocus(child: WebViewWidget(controller: c))),
              if (!playing && !failed) const Center(child: CircularProgressIndicator()),
              if (failed)
                const Center(
                  child: Text('Bande-annonce indisponible', style: TextStyle(fontSize: 18, color: Colors.white70)),
                ),
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: showInfo ? 1 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SafeArea(
                      child: Container(
                        margin: const EdgeInsets.all(24),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(color: const Color(0xB3000000), borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('BANDE-ANNONCE',
                                style: TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.5, color: Colors.white.withValues(alpha: 0.7))),
                            const SizedBox(height: 2),
                            Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 4),
                            Text(paused ? 'En pause · OK pour reprendre' : 'OK : pause   ←/→ : 10 s   Retour : quitter',
                                style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
                            const Text('Lecteur YouTube (secours)', style: TextStyle(fontSize: 11.5, color: Colors.white54)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (!isTouchless(context))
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

bool isTouchless(BuildContext context) => Native.isTv;
