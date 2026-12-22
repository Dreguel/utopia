import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'native.dart';

/// Affiches gardées sur l'appareil. Par défaut, Flutter n'en garde que 200 (l'accueil seul en montre
/// davantage) : elles étaient retéléchargées sans arrêt.
class Posters {
  static final cache = CacheManager(Config(
    'affiches',
    stalePeriod: const Duration(days: 45),
    maxNrOfCacheObjects: Native.lowEnd ? 1500 : 4000,
  ));

  static Future<void> empty() async {
    await cache.emptyCache();
    await DefaultCacheManager().emptyCache(); // ancien cache
  }
}
