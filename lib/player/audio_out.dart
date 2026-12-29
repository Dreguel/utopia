import 'dart:async';

import 'package:media_kit/media_kit.dart';

/// Qui a la sortie son « AudioTrack » d'Android (celle des voix renforcées).
///
/// Le moteur vidéo la garde en un seul exemplaire pour toute l'appli : si deux lecteurs s'en servent en
/// même temps, le premier qui s'arrête fait planter l'autre. Elle va donc au premier arrivé.
class AudioOut {
  static Player? _owner;

  /// Vrai si [p] a cette sortie (il la prend si elle est libre).
  static bool take(Player p) => identical(_owner ??= p, p);

  /// Ferme [p]. Le son s'arrête juste après : la sortie n'est rendue qu'à ce moment-là.
  static Future<void> close(Player p) async {
    try {
      await p.dispose();
    } finally {
      if (identical(_owner, p)) {
        Timer(const Duration(milliseconds: 1500), () {
          if (identical(_owner, p)) _owner = null;
        });
      }
    }
  }
}
