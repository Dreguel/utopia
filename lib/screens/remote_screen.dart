import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../core/tv_link.dart';
import '../widgets/common.dart';
import '../widgets/panels.dart';

/// Le téléphone devient la télécommande (et le clavier) d'UTOPIA sur la TV.
class RemoteScreen extends StatefulWidget {
  const RemoteScreen({super.key});
  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  List<TvFound> tvs = [];
  TvFound? tv;
  bool searching = true;
  int _lost = 0;
  Map<String, dynamic> state = {};
  Timer? _poll;
  final _text = TextEditingController();
  bool _field = false; // la TV attend du texte

  @override
  void initState() {
    super.initState();
    _find();
    _poll = Timer.periodic(const Duration(milliseconds: 1500), (_) => _state());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    setState(() {
      searching = true;
      tvs = [];
      tv = null;
    });
    // La dernière TV utilisée répond en général tout de suite
    final before = TvLink.debugTv != null ? 'essai' : AppState.I.optStr('tvHost', '');
    if (before.isNotEmpty) {
      final t = await TvLink.hello(before);
      if (t != null && mounted) _use(t);
    }
    await for (final t in TvLink.find()) {
      if (!mounted) return;
      setState(() => tvs = [...tvs.where((x) => x.host != t.host), t]);
      if (tv == null) _use(t);
    }
    if (mounted) setState(() => searching = false);
  }

  void _use(TvFound t) {
    AppState.I.setOpt('tvHost', t.host);
    setState(() {
      tv = t;
      _lost = 0;
      if (!tvs.any((x) => x.host == t.host)) tvs = [...tvs, t];
    });
    _state();
  }

  Future<void> _state() async {
    final t = tv;
    if (t == null) return;
    final s = await TvLink.ask(t.host, '/etat', timeout: const Duration(seconds: 3));
    if (!mounted || tv != t) return;
    if (s == null) {
      if (++_lost == 4) setState(() => state = {});
      return;
    }
    final field = s['champ'] == true;
    setState(() {
      _lost = 0;
      state = s;
      if (field && !_field) _text.text = asStr(s['texte']);
      _field = field;
    });
  }

  void _key(String k) {
    final t = tv;
    if (t == null) return;
    HapticFeedback.selectionClick();
    TvLink.ask(t.host, '/touche', body: {'k': k}, timeout: const Duration(seconds: 3));
  }

  void _cmd(String c, [double v = 0]) {
    HapticFeedback.selectionClick();
    TvLink.ask(tv!.host, '/commande', body: {'c': c, 'v': v});
  }

  void _write(String s, {bool done = false}) => TvLink.ask(tv!.host, '/texte', body: {'t': s, 'fini': done}, timeout: const Duration(seconds: 3));

  void _choose() => showPanel(context, title: 'Quelle TV ?', sections: [
        PanelSection('', [
          for (final t in tvs) PanelOption(label: t.name, sublabel: t.host, icon: Icons.tv_rounded, selected: t.host == tv?.host, onTap: () => _use(t)),
          PanelOption(label: 'Chercher encore', icon: Icons.refresh_rounded, onTap: _find),
        ]),
      ]);

  @override
  Widget build(BuildContext context) {
    final t = tv, lost = _lost > 3;
    return Scaffold(
      backgroundColor: C.scaffold,
      appBar: AppBar(
        backgroundColor: C.scaffold,
        title: const Text('Télécommande'),
        actions: [
          if (t != null) TextButton.icon(onPressed: _choose, icon: const Icon(Icons.tv_rounded, size: 18), label: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 130), child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis))),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: t == null
            ? _Empty(searching: searching, onRetry: _find)
            : LayoutBuilder(
                builder: (_, box) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight - 30),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        if (lost)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text('La TV ne répond plus. UTOPIA est bien ouverte dessus ?', textAlign: TextAlign.center, style: TextStyle(color: C.danger, fontWeight: FontWeight.w600)),
                          ),
                        if (state['open'] == true) _Now(state: state, onToggle: () => _cmd('toggle'), onSeek: (v) => _cmd('seek', v)),
                        if (_field)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: TextField(
                              controller: _text,
                              autofocus: true,
                              onChanged: _write,
                              onSubmitted: (v) => _write(v, done: true),
                              textInputAction: TextInputAction.search,
                              decoration: const InputDecoration(hintText: 'Écris ici, ça s’affiche sur la TV', prefixIcon: Icon(Icons.keyboard_rounded)),
                            ),
                          ),
                        const SizedBox(height: 10),
                        _Pad(onKey: _key, size: (box.maxWidth - 60).clamp(200.0, 290.0)),
                        const SizedBox(height: 20),
                        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                          _Round(Icons.arrow_back_rounded, 'Retour', () => _key('retour')),
                          _Round(Icons.home_rounded, 'Accueil', () => _key('accueil')),
                          _Round(Icons.menu_rounded, 'Options', () => _key('menu')),
                        ]),
                        const SizedBox(height: 14),
                        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                          _Round(Icons.volume_down_rounded, 'Son −', () => _key('son-'), repeat: true),
                          _Round(Icons.play_arrow_rounded, 'Lecture', () => _key('lecture')),
                          _Round(Icons.volume_up_rounded, 'Son +', () => _key('son+'), repeat: true),
                        ]),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final bool searching;
  final VoidCallback onRetry;
  const _Empty({required this.searching, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(30),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (searching) const CircularProgressIndicator() else Icon(Icons.tv_off_rounded, size: 52, color: C.muted),
            const SizedBox(height: 20),
            Text(searching ? 'Je cherche ta TV…' : 'Aucune TV trouvée', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('Ouvre UTOPIA sur la TV, avec le même abonnement et le même Wi-Fi que ce téléphone.', textAlign: TextAlign.center, style: TextStyle(color: C.muted, height: 1.4)),
            const SizedBox(height: 20),
            if (!searching) PillButton(label: 'Chercher encore', icon: Icons.refresh_rounded, primary: true, onTap: onRetry),
          ]),
        ),
      );
}

/// Ce qui joue sur la TV.
class _Now extends StatefulWidget {
  final Map<String, dynamic> state;
  final VoidCallback onToggle;
  final ValueChanged<double> onSeek;
  const _Now({required this.state, required this.onToggle, required this.onSeek});
  @override
  State<_Now> createState() => _NowState();
}

class _NowState extends State<_Now> {
  double? _drag;
  @override
  Widget build(BuildContext context) {
    double n(String k) => (widget.state[k] as num?)?.toDouble() ?? 0;
    final dur = n('dur'), pos = (_drag ?? n('pos')).clamp(0.0, dur > 0 ? dur : 1.0), title = asStr(widget.state['titre']);
    String t(double s) => fmtDuration(Duration(seconds: s.round()));
    return Container(
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16)),
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 8),
      child: Column(children: [
        Row(children: [
          Expanded(child: Text(title.isEmpty ? 'En lecture sur la TV' : title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
          IconButton(tooltip: 'Lecture ou pause', iconSize: 32, onPressed: widget.onToggle, icon: Icon(widget.state['playing'] == true ? Icons.pause_rounded : Icons.play_arrow_rounded)),
        ]),
        if (dur > 0)
          Row(children: [
            Text(t(pos), style: TextStyle(color: C.muted, fontSize: 12)),
            Expanded(
              child: Slider(
                value: pos,
                max: dur,
                activeColor: C.progress,
                onChanged: (v) => setState(() => _drag = v),
                onChangeEnd: (v) {
                  widget.onSeek(v);
                  Future<void>.delayed(const Duration(seconds: 2), () {
                    if (mounted) setState(() => _drag = null);
                  });
                },
              ),
            ),
            Padding(padding: const EdgeInsets.only(right: 10), child: Text('-${t(dur - pos)}', style: TextStyle(color: C.muted, fontSize: 12))),
          ]),
      ]),
    );
  }
}

/// Croix directionnelle ; la touche maintenue se répète.
class _Pad extends StatelessWidget {
  final ValueChanged<String> onKey;
  final double size;
  const _Pad({required this.onKey, required this.size});

  @override
  Widget build(BuildContext context) {
    Widget arrow(Alignment a, IconData i, String k) => Align(
          alignment: a,
          child: _Hold(
            onTap: () => onKey(k),
            repeat: true,
            child: SizedBox(width: a.x == 0 ? size * .5 : size * .32, height: a.y == 0 ? size * .5 : size * .32, child: Icon(i, size: 38, semanticLabel: k)),
          ),
        );
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: C.surface),
        child: Stack(children: [
          arrow(Alignment.topCenter, Icons.keyboard_arrow_up_rounded, 'haut'),
          arrow(Alignment.bottomCenter, Icons.keyboard_arrow_down_rounded, 'bas'),
          arrow(Alignment.centerLeft, Icons.keyboard_arrow_left_rounded, 'gauche'),
          arrow(Alignment.centerRight, Icons.keyboard_arrow_right_rounded, 'droite'),
          Center(
            child: _Hold(
              onTap: () => onKey('ok'),
              child: Container(
                width: size * .36,
                height: size * .36,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: C.button),
                child: Text('OK', style: TextStyle(color: C.buttonText, shadows: const [], fontWeight: FontWeight.w900, fontSize: 20)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Hold extends StatefulWidget {
  final VoidCallback onTap;
  final bool repeat;
  final Widget child;
  const _Hold({required this.onTap, required this.child, this.repeat = false});
  @override
  State<_Hold> createState() => _HoldState();
}

class _HoldState extends State<_Hold> {
  Timer? _t;
  bool _down = false;

  void _start() {
    setState(() => _down = true);
    widget.onTap();
    if (!widget.repeat) return;
    _t = Timer(const Duration(milliseconds: 420), () => _t = Timer.periodic(const Duration(milliseconds: 170), (_) => widget.onTap()));
  }

  void _stop() {
    _t?.cancel();
    if (mounted) setState(() => _down = false);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _start(),
        onPointerUp: (_) => _stop(),
        onPointerCancel: (_) => _stop(),
        child: AnimatedScale(scale: _down ? .92 : 1, duration: const Duration(milliseconds: 80), child: widget.child),
      );
}

class _Round extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool repeat;
  const _Round(this.icon, this.label, this.onTap, {this.repeat = false});
  @override
  Widget build(BuildContext context) => Column(children: [
        _Hold(
          onTap: onTap,
          repeat: repeat,
          child: Container(width: 64, height: 64, decoration: BoxDecoration(shape: BoxShape.circle, color: C.surface2), child: Icon(icon, size: 28)),
        ),
        const SizedBox(height: 6),
        Text(label, style: TextStyle(fontSize: 12, color: C.muted)),
      ]);
}
