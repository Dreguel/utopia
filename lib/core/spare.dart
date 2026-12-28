import 'app_state.dart';
import 'models.dart';

/// « TF1 FHD » en panne : « TF1 HD » du même pays prend le relais.
class Spare {
  static final _quality = RegExp(
      r'\b(uhd|4k|8k|fhd|hd|sd|lq|hq|raw|hevc|h\.?26[45]|x26[45]|avc|1080p?|720p?|576p?|480p?|50 ?fps|60 ?fps|fps|backup|secours|vip|low|high|bas|plus fluide|multi)\b|[ᴴᴰᶠʰᵈˢᵁᴿᴬᵂ⁴ᴷ⁶⁰ᶠᵖˢ]+|[\[\](){}|◉●★✦☆]',
      caseSensitive: false);
  static final _country = RegExp(r'^\W*([A-Z]{2,3})\s*[|:\-–/\]]');

  static String base(String name) => fold(name.replaceAll(_quality, ' ')).replaceAll(RegExp(r'[^a-z0-9+]+'), ' ').trim();

  static int _rank(String n) {
    final f = fold(n);
    if (RegExp(r'\b(uhd|4k|8k)\b').hasMatch(f)) return 3; // la plus lourde en dernier
    if (RegExp(r'\b(sd|lq|480|576|low)\b').hasMatch(f)) return 2;
    return RegExp(r'\b(fhd|1080p?|hd|720p?)\b').hasMatch(f) ? 0 : 1;
  }

  /// Les autres versions de la chaîne, la meilleure d'abord.
  static List<LiveChannel> of(LiveChannel c) {
    final b = base(c.name);
    if (b.length < 2) return const [];
    final country = _country.firstMatch(c.name)?.group(1);
    final out = [
      for (final x in AppState.I.channels)
        if (x.id != c.id && base(x.name) == b && (country == null || (_country.firstMatch(x.name)?.group(1) ?? country) == country)) x
    ];
    // Même catégorie d'abord : « Canal+ » existe dans plusieurs pays
    out.sort((x, y) {
      final cat = (x.categoryId == c.categoryId ? 0 : 1).compareTo(y.categoryId == c.categoryId ? 0 : 1);
      return cat != 0 ? cat : _rank(x.name).compareTo(_rank(y.name));
    });
    return out;
  }
}
