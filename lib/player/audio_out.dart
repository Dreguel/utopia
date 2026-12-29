import 'dart:async';
import 'dart:io';

import 'package:media_kit/media_kit.dart';

import 'player_screen.dart';

/// La sortie son de chaque lecteur, sur Android.
///
/// Le moteur vidéo garde la sortie « AudioTrack » en un seul exemplaire pour toute l'appli : quand deux
/// lecteurs s'en servent (deux chaînes côte à côte, un film qui s'ouvre pendant qu'un autre se ferme),
/// le premier qui s'arrête fait planter l'autre. Elle va donc au premier arrivé ; les autres passent par OpenSL.
class AudioOut {
  static Player? _owner;
  static Timer? _free;

  /// Vrai si [p] a la sortie principale (il la prend si elle est libre).
  static bool mine(Player p) => identical(_owner ??= p, p);

  static Map<String, String> of(Player p) => !Platform.isAndroid || PlayerScreen.headless ? const {} : {'ao': mine(p) ? 'audiotrack,opensles' : 'opensles'};

  /// Ferme [p]. Le moteur met encore quelques secondes à s'éteindre : la sortie n'est rendue qu'après.
  static Future<void> close(Player p) async {
    try {
      await p.dispose();
    } finally {
      if (identical(_owner, p)) {
        _free?.cancel();
        _free = Timer(const Duration(seconds: 7), () {
          if (identical(_owner, p)) _owner = null;
        });
      }
    }
  }
}
