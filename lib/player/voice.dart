import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import '../core/app_state.dart';
import '../core/native.dart';
import 'audio_out.dart';

/// Voix audibles sans que les explosions réveillent la maison.
/// - Partout : la voie centrale des films 5.1 (les dialogues) est renforcée au passage en stéréo,
///   et la réduction de dynamique prévue par Dolby est appliquée.
/// - Android : en plus, le compresseur d'Android remonte les voix et retient les bruits forts, sur
///   toutes les pistes. Il lui faut une « session » audio connue : la sortie AudioTrack.
class Voice {
  /// Règle [player] sur le mode choisi. [playing] : la lecture a déjà commencé.
  static Future<void> apply(Player player, {bool playing = false}) async {
    final mode = AppState.I.voiceMode;
    final session = await Native.voice(mode);
    if (mode == 0 && !playing) return; // le lecteur est déjà réglé d'origine
    final props = <String, String>{
      // Sortie AudioTrack déjà prise par un autre lecteur : celui-ci garde la sortie d'origine (OpenSL)
      if (session != null && mode > 0 && AudioOut.take(player)) ...{'audiotrack-session-id': '$session', 'ao': 'audiotrack,opensles'},
      'ad-lavc-ac3drc': const ['0', '1', '2', '1'][mode],
      'audio-normalize-downmix': mode == 0 ? 'no' : 'yes',
      'audio-swresample-o': const ['', 'center_mix_level=1.0,surround_mix_level=0.5', 'center_mix_level=1.2,surround_mix_level=0.35', 'center_mix_level=0.9,surround_mix_level=0.6'][mode],
      'audio-channels': mode == 0 ? 'auto-safe' : 'stereo',
    };
    for (final e in props.entries) {
      try {
        await (player.platform as dynamic).setProperty(e.key, e.value);
      } catch (err) {
        debugPrint('[UTOPIA] voix, ${e.key} ignoré : $err');
      }
    }
  }
}
