/// Mesure les images perdues pendant un film ou une chaîne, par morceaux de quelques secondes.
class Smooth {
  static const limit = .06; // au-delà, ça se voit
  int _drops = -1, _bad = 0;
  Duration _at = Duration.zero;

  /// Part des images perdues sur le dernier morceau, et le pire depuis le début.
  double lost = 0, worst = 0;

  /// [drops] : total des images perdues, [at] : endroit du film. Vrai quand ça saccade pour de bon
  /// (deux morceaux de suite) : il faut soulager l'appareil.
  bool add(int drops, Duration at, double fps) {
    final n = drops - _drops, secs = (at - _at).inMilliseconds / 1000, first = _drops < 0;
    _drops = drops;
    _at = at;
    // Un saut, une pause ou un nouveau film : ce morceau ne dit rien
    if (first || n < 0 || secs < 2 || secs > 9 || fps <= 0) {
      _bad = 0;
      return false;
    }
    lost = (n / (fps * secs)).clamp(0.0, 1.0);
    if (lost > worst) worst = lost;
    _bad = lost > limit ? _bad + 1 : 0;
    if (_bad < 2) return false;
    _bad = 0;
    return true;
  }

  void reset() {
    _drops = -1;
    _bad = 0;
    lost = worst = 0;
  }
}

/// Fréquence d'écran où chaque image de la vidéo reste affichée aussi longtemps que les autres
/// (24 images/s sur 60 Hz : une sur deux reste plus longtemps, et les mouvements lents tremblent).
/// Null : rien à changer, celle en cours convient déjà ou aucune ne convient.
int? bestScreen(double fps, int now, Map<int, double> modes) {
  if (fps < 10 || fps > 121) return null;
  double off(double hz) {
    final times = (hz / fps).round();
    return times < 1 ? 1 : (hz / times - fps).abs() / fps;
  }

  const fine = .0015; // 23,976 sur 24 Hz : une image répétée toutes les 40 s, invisible
  if (off(modes[now] ?? 0) <= fine) return null;
  final good = [for (final e in modes.entries) if (off(e.value) <= fine) e]
    ..sort((a, b) {
      final ta = (a.value / fps).round(), tb = (b.value / fps).round();
      return ta != tb ? tb - ta : off(a.value).compareTo(off(b.value)); // la plus rapide (menus fluides), puis la plus juste
    });
  return good.firstOrNull?.key;
}
