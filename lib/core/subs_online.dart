import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'app_state.dart';
import 'models.dart';

/// Un sous-titre proposé par OpenSubtitles.
class OnlineSub {
  final int file, downloads;
  final String name, lang;
  final bool hearing, auto;
  const OnlineSub(this.file, this.name, this.lang, this.downloads, this.hearing, this.auto);
}

/// Sous-titres en ligne (opensubtitles.com, avec la clé gratuite de l'utilisateur).
class SubsOnline {
  static const _base = 'https://api.opensubtitles.com/api/v1';
  static String get key => AppState.I.optStr('subsKey', '').trim();
  static http.Client? debugClient;
  static http.Client get _c => debugClient ?? http.Client();
  static Map<String, String> get _h => {'Api-Key': key, 'User-Agent': 'UTOPIA v1', 'Accept': 'application/json', 'Content-Type': 'application/json'};

  /// Français d'abord, puis anglais, portugais et espagnol ; les plus téléchargés en tête.
  static Future<List<OnlineSub>> search({required int tmdb, String query = '', int? season, int? episode}) async {
    final q = {
      'languages': 'en,es,fr,pt-pt',
      if (season == null && tmdb > 0) 'tmdb_id': '$tmdb',
      if (season != null && tmdb > 0) 'parent_tmdb_id': '$tmdb',
      if (tmdb <= 0) 'query': query.toLowerCase(),
      if (season != null) 'season_number': '$season',
      if (episode != null) 'episode_number': '$episode',
    };
    final sorted = {for (final k in q.keys.toList()..sort()) k: q[k]!};
    final r = await _c.get(Uri.parse('$_base/subtitles').replace(queryParameters: sorted), headers: _h).timeout(const Duration(seconds: 15));
    if (r.statusCode == 401 || r.statusCode == 403) throw const HttpException('Clé refusée');
    if (r.statusCode != 200) throw HttpException('réponse ${r.statusCode}');
    final out = <OnlineSub>[];
    for (final d in ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['data'] as List? ?? const []).whereType<Map>()) {
      final a = d['attributes'];
      if (a is! Map) continue;
      final f = (a['files'] as List? ?? const []).whereType<Map>().firstOrNull;
      if (f == null || asInt(f['file_id']) == 0) continue;
      out.add(OnlineSub(asInt(f['file_id']), asStr(a['release']).isNotEmpty ? asStr(a['release']) : asStr(f['file_name']), asStr(a['language']), asInt(a['download_count']), a['hearing_impaired'] == true, a['ai_translated'] == true || a['machine_translated'] == true));
    }
    const order = ['fr', 'en', 'pt-PT', 'pt-pt', 'es'];
    int rank(OnlineSub s) => order.contains(s.lang) ? order.indexOf(s.lang) : 9;
    out.sort((a, b) {
      final l = rank(a).compareTo(rank(b));
      if (l != 0) return l;
      if (a.auto != b.auto) return a.auto ? 1 : -1;
      return b.downloads.compareTo(a.downloads);
    });
    return out;
  }

  /// Le texte du sous-titre.
  static Future<String> download(OnlineSub s) async {
    final r = await _c.post(Uri.parse('$_base/download'), headers: _h, body: jsonEncode({'file_id': s.file})).timeout(const Duration(seconds: 15));
    final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    if (r.statusCode == 406) throw HttpException('Limite du jour atteinte, réessaie demain');
    final link = asStr(j['link']);
    if (link.isEmpty) throw HttpException(asStr(j['message']).isEmpty ? 'réponse ${r.statusCode}' : asStr(j['message']));
    final t = await _c.get(Uri.parse(link)).timeout(const Duration(seconds: 20));
    if (t.statusCode != 200) throw HttpException('réponse ${t.statusCode}');
    return text(t.bodyBytes);
  }

  /// Les vieux fichiers français ne sont pas en UTF-8.
  static String text(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } catch (_) {
      const win = {0x80: '€', 0x85: '…', 0x8C: 'Œ', 0x91: '‘', 0x92: '’', 0x93: '“', 0x94: '”', 0x96: '–', 0x97: '—', 0x9C: 'œ'};
      return String.fromCharCodes([for (final b in bytes) win[b]?.codeUnitAt(0) ?? b]);
    }
  }

  static const names = {'fr': 'Français', 'en': 'Anglais', 'pt-PT': 'Portugais', 'pt-pt': 'Portugais', 'es': 'Espagnol'};
}
