import 'package:flutter/scheduler.dart';

import 'app_state.dart';
import 'errors.dart';

/// Mesure la fluidité réelle sur l'appareil. La quantité de mémoire ne dit pas tout : beaucoup de TV
/// ont assez de mémoire mais une puce graphique lente. Si trop d'images arrivent en retard, UTOPIA
/// passe toute seule aux animations légères, et s'en souvient.
class Fluidity {
  static const _late = 17000; // µs : au-delà, l'image rate son tour (60 images/s)
  static const window = 240, warmup = 120;

  /// Vidéo en cours : ses images ne disent rien de la fluidité des menus.
  static int busy = 0;

  static int _seen = 0, _slow = 0, _count = 0;
  static final _draw = <int>[], _build = <int>[];
  static bool _logged = false;

  /// Décor qui sait s'alléger (la neige) : prévenu après [_quick] images trop lentes. Rend vrai s'il a pu.
  static bool Function()? relief;
  static const _quick = 50;
  static int _run = 0, _runSlow = 0;

  static void start() => SchedulerBinding.instance.addTimingsCallback((t) {
        for (final f in t) {
          add(f.buildDuration.inMicroseconds, f.rasterDuration.inMicroseconds);
        }
      });

  static void add(int build, int raster) {
    // (les premières images préparent les effets graphiques : toujours lentes)
    if (busy > 0 || ++_seen <= warmup) return;
    if (relief != null) {
      if (build + raster > 14000) _runSlow++;
      if (++_run >= _quick) {
        final slow = _runSlow > _quick * 0.3;
        _run = _runSlow = 0;
        // Le décor d'abord : les animations de l'appli ne paient pas pour lui
        if (slow && relief!()) return reset();
      }
    }
    _build.add(build);
    _draw.add(raster);
    if (build > _late || raster > _late) _slow++;
    if (++_count < window) return;
    final share = _slow / _count;
    final s = AppState.I;
    final tooSlow = share > 0.2 && s.perfMode == 0 && !s.lite;
    if (tooSlow || !_logged) {
      _logged = true;
      ErrorLog.add(
          'Fluidité : ${(share * 100).round()} % des images en retard sur $_count · calcul ${_ms(_build)} · dessin ${_ms(_draw)}'
          '${tooSlow ? ' → animations légères activées' : s.lite ? ' (animations légères)' : ''}',
          null,
          where: 'info');
    }
    if (tooSlow) s.setOpt('perfSlow', true);
    reset();
  }

  static String _ms(List<int> v) {
    v.sort();
    return '${(v[v.length ~/ 2] / 1000).toStringAsFixed(1)} ms (95 % sous ${(v[v.length * 95 ~/ 100] / 1000).toStringAsFixed(1)})';
  }

  static void reset({bool all = false}) {
    _slow = _count = 0;
    _draw.clear();
    _build.clear();
    if (all) {
      _seen = 0;
      _logged = false;
    }
  }
}
