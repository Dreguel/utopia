import 'dart:async';

import 'app_state.dart';
import 'models.dart';
import 'tmdb.dart';

/// Image d'un programme TV : seulement quand c'est un film ou une série de ton catalogue
/// (jamais une image au hasard pour un journal ou une émission).
class EpgArt {
  static final Map<String, (String, bool)?> _known = {};
  static int _version = -1;
  static final Set<int> _asked = {};

  // Émissions dont le nom ressemble à un film ou à une série
  static final _never = RegExp(
      r'journal|m[eé]t[eé]o|\binfos?\b|\bjt\b|actualit|t[eé]l[eé].?achat|programme|publicit|magazine|flash|sport|football|rugby|tennis|\b\d{1,2} ?h\b',
      caseSensitive: false);

  /// (image, affiche en hauteur ?) ou null.
  static Future<(String, bool)?> of(EpgEntry e) async {
    final s = AppState.I;
    if (_version != s.catalogVersion) {
      _version = s.catalogVersion;
      _known.clear();
    }
    final minutes = e.end.difference(e.start).inMinutes, title = _title(e.title), key = '$title|${minutes >= 70}';
    if (title.length < 3 || _never.hasMatch(title)) return null;
    if (_known.containsKey(key)) return _known[key];
    await TitleIndex.ensure();
    if (_known.length > 3000) _known.clear();
    final it = TmdbItem(0, title, '', '');
    (String, bool)? art;
    // Une série passe par épisodes, un film dure plus d'une heure
    final x = minutes >= 15 ? TitleIndex.series(it) : null;
    final m = minutes >= 70 ? TitleIndex.movie(it) : null;
    if (m != null) {
      var bd = s.movieArt[m.id] ?? '';
      if (bd.isEmpty && Tmdb.available && _asked.length < 400 && _asked.add(m.id)) {
        try {
          final f = await Tmdb.searchMovie(m.name, yearOf(m.name));
          if (f != null && normTitle(f.title) == normTitle(title)) bd = f.backdrop;
        } catch (_) {}
        if (bd.isNotEmpty) s.rememberArt(m.id, bd);
      }
      art = bd.isNotEmpty ? (bd, false) : m.poster.isNotEmpty ? (m.poster, true) : null;
    }
    if (art == null && x != null) art = x.backdrop.isNotEmpty ? (x.backdrop, false) : x.poster.isNotEmpty ? (x.poster, true) : null;
    return _known[key] = art;
  }

  /// « Hunger Games : L'embrasement (VF) - Film » → « Hunger Games : L'embrasement ».
  static String _title(String t) => t
      .replaceAll(RegExp(r'\s*[\(\[][^)\]]*[\)\]]'), '')
      .replaceFirst(RegExp(r'\s*[-–:|]\s*(film|s[eé]rie|saison \d+.*|s\d+ ?e\d+.*|[eé]pisode.*)$', caseSensitive: false), '')
      .replaceFirst(RegExp(r'^(film|s[eé]rie)\s*[-–:|]\s*', caseSensitive: false), '')
      .trim();
}
