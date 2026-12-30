import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/app_state.dart';
import '../core/downloads.dart';
import '../core/fluidity.dart';
import '../core/launcher.dart';
import '../core/models.dart';
import '../core/shelves.dart';
import '../core/spare.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/panels.dart';
import 'player_screen.dart';

/// Deux chaînes côte à côte ; le son suit la sélection.
class DualScreen extends StatefulWidget {
  final LiveChannel left, right;
  const DualScreen({super.key, required this.left, required this.right});

  /// Choix de la deuxième chaîne. Prévient si l'abonnement n'accepte qu'un appareil à la fois.
  static Future<void> start(BuildContext context, LiveChannel first) async {
    final s = AppState.I, nav = Navigator.of(context);
    final max = s.status?.maxConnections ?? 0;
    if (max == 1) {
      await showPanel(context, title: 'Impossible avec cet abonnement', subtitle: 'Il n’autorise qu’une connexion à la fois. Deux chaînes en même temps couperaient la première.', sections: [
        PanelSection('', [PanelOption(label: 'D’accord', icon: Icons.check_rounded, onTap: () {})]),
      ]);
      return;
    }
    final near = <int, LiveChannel>{
      for (final id in s.recentChannels) if (s.channelById[id] != null) id: s.channelById[id]!,
      for (final c in s.channels) if (s.isFav('live:${c.id}')) c.id: c,
      for (final c in s.channels.where((c) => c.categoryId == first.categoryId)) c.id: c,
      for (final c in s.channels) c.id: c,
    }..remove(first.id);
    final pick = await pickFromList(context, title: 'Deuxième chaîne', items: [for (final c in near.values) MapEntry('${c.id}', LiveShelves.cleanName(c.name))], selected: '');
    final second = s.channelById[int.tryParse(pick ?? '')];
    if (second == null || !nav.mounted) return;
    await nav.pushReplacement(PageRouteBuilder(pageBuilder: (_, __, ___) => DualScreen(left: first, right: second), transitionDuration: const Duration(milliseconds: 200)));
  }

  @override
  State<DualScreen> createState() => _DualScreenState();
}

class _Side {
  LiveChannel channel;
  final Player player = Player(configuration: PlayerConfiguration(title: 'UTOPIA', bufferSize: 12 << 20));
  VideoController? video;
  String error = '';
  int tries = 0;
  bool opening = false;
  DateTime moved = DateTime.now();
  Duration last = Duration.zero;
  _Side(this.channel);
}

class _DualScreenState extends State<DualScreen> {
  late final sides = [_Side(widget.left), _Side(widget.right)];
  final _keys = FocusNode(debugLabel: 'deux chaînes');
  int on = 0;
  bool _names = true;
  Timer? _hide, _watch;

  @override
  void initState() {
    super.initState();
    Downloads.I.hold();
    Fluidity.busy++;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    for (final s in sides) {
      if (!PlayerScreen.headless) s.video = VideoController(s.player, configuration: VideoControllerConfiguration(enableHardwareAcceleration: AppState.I.hwDecode));
      _open(s);
    }
    _sound();
    _show();
    _watch = Timer.periodic(const Duration(seconds: 2), (_) => sides.forEach(_check));
  }

  @override
  void dispose() {
    Downloads.I.release();
    Fluidity.busy--;
    _hide?.cancel();
    _watch?.cancel();
    _keys.dispose();
    for (final s in sides) {
      s.player.dispose();
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  Future<void> _open(_Side s) async {
    s.opening = true;
    s.moved = DateTime.now();
    s.last = Duration.zero;
    final c = s.channel, urls = Launcher.liveItem(c).urls, url = urls[s.tries % urls.length];
    for (final e in {'user-agent': AppState.I.userAgent, 'network-timeout': '15', 'demuxer-readahead-secs': '10', 'cache-pause-wait': '1.5'}.entries) {
      try {
        await (s.player.platform as dynamic).setProperty(e.key, e.value);
      } catch (_) {}
    }
    if (!mounted || s.channel != c) return;
    await s.player.open(Media(url, httpHeaders: {'User-Agent': AppState.I.userAgent}));
    s.opening = false;
  }

  /// Plus rien n'avance : on relance, puis une autre version de la même chaîne, puis on le dit.
  void _check(_Side s) {
    if (!mounted || s.opening || s.error.isNotEmpty) return;
    final p = s.player.state.position;
    if (p != s.last) {
      s.last = p;
      s.moved = DateTime.now();
      if (p > const Duration(seconds: 20)) s.tries = 0;
      return;
    }
    if (DateTime.now().difference(s.moved) < const Duration(seconds: 13)) return;
    s.tries++;
    if (s.tries > 3) {
      setState(() => s.error = 'Cette chaîne ne répond pas.\nTon abonnement n’accepte peut-être pas deux flux à la fois.');
      s.player.stop();
      return;
    }
    final other = s.tries == 2 ? Spare.of(s.channel).firstOrNull : null;
    if (other != null) setState(() => s.channel = other);
    _open(s);
  }

  void _sound() {
    for (final (i, s) in sides.indexed) {
      s.player.setVolume(i == on ? 100 : 0);
    }
  }

  void _show() {
    _hide?.cancel();
    if (!_names) setState(() => _names = true);
    _hide = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _names = false);
    });
  }

  void _pick(int i) {
    setState(() => on = i);
    _sound();
    _show();
  }

  void _zap(int by) {
    final s = sides[on], all = AppState.I.channels.where((c) => c.categoryId == s.channel.categoryId).toList();
    final i = all.indexWhere((c) => c.id == s.channel.id);
    if (all.length < 2) return;
    setState(() {
      s.channel = all[(i + by) % all.length];
      s.error = '';
      s.tries = 0;
    });
    _show();
    _open(s);
  }

  void _full() {
    final s = sides[on];
    final list = AppState.I.channels.where((c) => c.categoryId == s.channel.categoryId).toList();
    final i = list.indexWhere((c) => c.id == s.channel.id);
    Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, __, ___) => PlayerScreen(playlist: [for (final c in i < 0 ? [s.channel] : list) Launcher.liveItem(c)], index: i < 0 ? 0 : i)));
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return e is KeyRepeatEvent ? KeyEventResult.handled : KeyEventResult.ignored;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _pick(0);
      case LogicalKeyboardKey.arrowRight:
        _pick(1);
      case LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.channelUp || LogicalKeyboardKey.pageUp:
        _zap(-1);
      case LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.channelDown || LogicalKeyboardKey.pageDown:
        _zap(1);
      case LogicalKeyboardKey.select || LogicalKeyboardKey.enter || LogicalKeyboardKey.gameButtonA:
        _full();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _view(int i) {
    final s = sides[i], me = i == on;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => me ? _show() : _pick(i),
        onDoubleTap: () {
          _pick(i);
          _full();
        },
        onVerticalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() < 200) return;
          _pick(i);
          _zap(v < 0 ? 1 : -1);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(border: Border.all(color: me ? Colors.white : Colors.transparent, width: 2.5), borderRadius: BorderRadius.circular(6)),
          child: Stack(fit: StackFit.expand, children: [
            if (s.video != null) Video(controller: s.video!, controls: NoVideoControls, fill: Colors.black),
            StreamBuilder<Duration>(
              stream: s.player.stream.position,
              builder: (_, p) => s.error.isEmpty && (p.data ?? Duration.zero) == Duration.zero ? const Center(child: CircularProgressIndicator()) : const SizedBox(),
            ),
            if (s.error.isNotEmpty) Center(child: Padding(padding: const EdgeInsets.all(20), child: Text(s.error, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)))),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: AnimatedOpacity(
                opacity: _names ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: Row(children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(8)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(me ? Icons.volume_up_rounded : Icons.volume_off_rounded, size: 17, color: me ? Colors.white : Colors.white54),
                        const SizedBox(width: 8),
                        Flexible(child: Text(LiveShelves.cleanName(s.channel.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: _keys,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Stack(children: [
            Row(children: [_view(0), _view(1)]),
            if (_names)
              Positioned(
                left: 0,
                right: 0,
                top: 14,
                child: Center(
                  child: Text(isWide(context) ? '← → choisir le son   ·   ↑ ↓ changer de chaîne   ·   OK plein écran' : 'Touche pour le son · deux fois pour le plein écran · glisse pour changer',
                      style: TextStyle(color: C.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              ),
          ]),
        ),
      );
}
