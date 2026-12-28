import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/launcher.dart';
import '../core/native.dart';
import '../core/reminders.dart';
import '../core/theme.dart';
import '../core/tv_link.dart';
import 'common.dart';

/// « Ça commence » : bandeau en haut de l'écran, même pendant un film. Se ferme tout seul.
void showDue(Reminder r) {
  final nav = TvLink.navigator.currentState;
  if (nav == null || Native.playing || !AppState.I.profileChosen) return;
  final c = AppState.I.channelById[r.channel];
  if (c == null) return;
  showGeneralDialog<bool>(
    context: nav.context,
    barrierDismissible: true,
    barrierLabel: 'Fermer',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 260),
    transitionBuilder: (_, a, __, child) => SlideTransition(position: Tween(begin: const Offset(0, -1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn)), child: child),
    pageBuilder: (_, __, ___) => _DueBanner(r),
  ).then((go) async {
    if (go != true || !nav.mounted) return;
    nav.popUntil((x) => x.isFirst);
    await Future<void>.delayed(const Duration(milliseconds: 400)); // l'ancien film rend sa connexion
    if (nav.mounted) unawaited(Launcher.playChannels(nav.context, [c], 0));
  });
}

class _DueBanner extends StatefulWidget {
  final Reminder r;
  const _DueBanner(this.r);
  @override
  State<_DueBanner> createState() => _DueBannerState();
}

class _DueBannerState extends State<_DueBanner> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(seconds: 25), () {
      if (mounted) Navigator.of(context).pop(false);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r, late = DateTime.now().isAfter(r.start);
    return Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Material(
              color: C.sheet,
              elevation: 12,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.notifications_active_rounded, color: C.accent2),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Text('${late ? 'A commencé' : 'Commence dans une minute'} sur ${r.channelName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted, fontSize: 13)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  // « Plus tard » d'abord : un OK donné par habitude ne coupe pas le film en cours
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    PillButton(label: 'Non merci', icon: Icons.close_rounded, autofocus: true, onTap: () => Navigator.of(context).pop(false)),
                    PillButton(label: 'Regarder', icon: Icons.play_arrow_rounded, primary: true, onTap: () => Navigator.of(context).pop(true)),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
