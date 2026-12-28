import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'secrets.dart';
import 'models.dart';

class XtreamException implements Exception {
  final String message;
  XtreamException(String m) : message = sansSecrets(m); // affiché à l'écran
  @override
  String toString() => message;
}

// ---- Parsing dans un isolate (les listes peuvent faire des dizaines de milliers d'entrées) ----

// (jsonDecode donne déjà le bon type : recopier 50 000 fiches doublait la mémoire pour rien)
Map<String, dynamic> _strMap(Map e) => e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e);

List<Map<String, dynamic>> _mapList(dynamic decoded) {
  if (decoded is List) {
    return decoded.whereType<Map>().map(_strMap).toList();
  }
  if (decoded is Map) {
    // Certains serveurs renvoient {"0": {...}, "1": {...}}
    return decoded.values.whereType<Map>().map(_strMap).toList();
  }
  return [];
}

List<XCategory> parseCategories(String body) => _mapList(jsonDecode(body)).map(XCategory.fromJson).toList();
List<LiveChannel> parseLive(String body) =>
    _mapList(jsonDecode(body)).map(LiveChannel.fromJson).where((c) => c.id != 0).toList();
List<Movie> parseMovies(String body) =>
    _mapList(jsonDecode(body)).map(Movie.fromJson).where((m) => m.id != 0).toList();
List<Series> parseSeries(String body) =>
    _mapList(jsonDecode(body)).map(Series.fromJson).where((s) => s.id != 0).toList();

String _decodeB64(String s) {
  if (s.isEmpty) return s;
  try {
    return utf8.decode(base64.decode(base64.normalize(s.trim())), allowMalformed: true);
  } catch (_) {
    return s;
  }
}

DateTime? _parseEpgTime(dynamic ts, dynamic str) {
  final t = asInt(ts);
  if (t > 0) return DateTime.fromMillisecondsSinceEpoch(t * 1000);
  final s = asStr(str);
  if (s.isEmpty) return null;
  return DateTime.tryParse(s.replaceFirst(' ', 'T'));
}

class XtreamApi {
  final Account account;
  String userAgent;

  XtreamApi(this.account, {required this.userAgent});

  static final http.Client _client = http.Client();

  Map<String, String> get headers => {'User-Agent': userAgent, 'Accept': '*/*'};

  Uri _api([Map<String, String> extra = const {}]) {
    return Uri.parse('${account.server}/player_api.php').replace(queryParameters: {
      'username': account.username,
      'password': account.password,
      ...extra,
    });
  }

  Future<String> _get(Map<String, String> params,
          {Duration timeout = const Duration(seconds: 45), int attempts = 3}) async =>
      utf8.decode(await _bytes(params, timeout: timeout, attempts: attempts), allowMalformed: true);

  Future<Uint8List> _bytes(Map<String, String> params, {required Duration timeout, int attempts = 3}) async {
    Object? lastError;
    // Plusieurs tentatives : les serveurs Xtream sont souvent capricieux
    for (var attempt = 0; attempt < attempts; attempt++) {
      try {
        final res = await _client.get(_api(params), headers: headers).timeout(timeout);
        if (res.statusCode == 200) {
          return res.bodyBytes;
        }
        if (res.statusCode == 401 || res.statusCode == 403) {
          throw XtreamException('Accès refusé par le serveur (${res.statusCode}). Vérifie tes identifiants.');
        }
        lastError = XtreamException('Erreur serveur ${res.statusCode}');
      } on XtreamException {
        rethrow;
      } catch (e) {
        lastError = e;
      }
      if (attempt < attempts - 1) await Future.delayed(Duration(milliseconds: 600 * (attempt + 1)));
    }
    throw XtreamException('Impossible de joindre le serveur : $lastError');
  }

  Future<AccountStatus> authenticate() async {
    final body = await _get({}, timeout: const Duration(seconds: 15), attempts: 2);
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      throw XtreamException("Réponse inattendue du serveur. Vérifie l'URL.");
    }
    if (decoded is! Map || decoded['user_info'] is! Map) {
      throw XtreamException("Ce serveur ne répond pas comme un serveur Xtream Codes.");
    }
    final u = Map<String, dynamic>.from(decoded['user_info']);
    if (asInt(u['auth']) != 1) {
      throw XtreamException('Identifiants incorrects.');
    }
    final exp = asInt(u['exp_date']);
    return AccountStatus(
      asStr(u['status']),
      exp > 0 ? DateTime.fromMillisecondsSinceEpoch(exp * 1000) : null,
      asInt(u['active_cons']),
      asInt(u['max_connections']),
    );
  }

  /// Réponse brute d'une action (plusieurs Mo : décodée hors du fil d'affichage).
  Future<Uint8List> raw(String action, {Duration timeout = const Duration(seconds: 120)}) =>
      _bytes({'action': action}, timeout: timeout);

  Future<MovieInfo> movieInfo(int id) async {
    final body = await _get({'action': 'get_vod_info', 'vod_id': '$id'}, timeout: const Duration(seconds: 20), attempts: 2);
    try {
      return MovieInfo.fromJson(jsonDecode(body));
    } catch (_) {
      return MovieInfo.fromJson(null);
    }
  }

  Future<SeriesInfo> seriesInfo(int id) async {
    final body = await _get({'action': 'get_series_info', 'series_id': '$id'}, timeout: const Duration(seconds: 30), attempts: 2);
    try {
      return SeriesInfo.fromJson(jsonDecode(body));
    } on FormatException {
      throw XtreamException('Le serveur a mal répondu. Réessaie dans un instant.');
    }
  }

  Future<List<EpgEntry>> shortEpg(int streamId, {int limit = 4}) async {
    try {
      final body = await _get({'action': 'get_short_epg', 'stream_id': '$streamId', 'limit': '$limit'},
          timeout: const Duration(seconds: 15));
      final decoded = jsonDecode(body);
      final list = decoded is Map ? decoded['epg_listings'] : null;
      if (list is! List) return [];
      final out = <EpgEntry>[];
      for (final e in list.whereType<Map>()) {
        final start = _parseEpgTime(e['start_timestamp'], e['start']);
        final end = _parseEpgTime(e['stop_timestamp'], e['end'] ?? e['stop']);
        if (start == null || end == null) continue;
        out.add(EpgEntry(_decodeB64(asStr(e['title'])), _decodeB64(asStr(e['description'])), start, end));
      }
      out.sort((a, b) => a.start.compareTo(b.start));
      return out.where((e) => e.end.isAfter(DateTime.now())).toList();
    } catch (_) {
      return [];
    }
  }

  /// Programmes passés et à venir d'une chaîne (avec l'indication « replay disponible »).
  Future<List<EpgEntry>> archiveEpg(int streamId) async {
    try {
      final body = await _get({'action': 'get_simple_data_table', 'stream_id': '$streamId'},
          timeout: const Duration(seconds: 25));
      final decoded = jsonDecode(body);
      final list = decoded is Map ? decoded['epg_listings'] : null;
      if (list is! List) return [];
      final out = <EpgEntry>[];
      for (final e in list.whereType<Map>()) {
        final start = _parseEpgTime(e['start_timestamp'], e['start']);
        final end = _parseEpgTime(e['stop_timestamp'], e['end'] ?? e['stop']);
        if (start == null || end == null) continue;
        out.add(EpgEntry(
          _decodeB64(asStr(e['title'])),
          _decodeB64(asStr(e['description'])),
          start,
          end,
          rawStart: asStr(e['start']),
          archive: asInt(e['has_archive']) == 1,
        ));
      }
      out.sort((a, b) => a.start.compareTo(b.start));
      return out;
    } catch (_) {
      return [];
    }
  }

  // ---- URLs de lecture ----
  late final String _u = Uri.encodeComponent(account.username);
  late final String _p = Uri.encodeComponent(account.password);

  /// Live : on essaie d'abord le format choisi, puis l'autre en secours.
  List<String> liveUrls(int id, {required bool preferHls}) {
    final ts = '${account.server}/live/$_u/$_p/$id.ts';
    final hls = '${account.server}/live/$_u/$_p/$id.m3u8';
    final plain = '${account.server}/$_u/$_p/$id';
    return preferHls ? [hls, ts, plain] : [ts, hls, plain];
  }

  List<String> movieUrls(int id, String ext) => ['${account.server}/movie/$_u/$_p/$id.$ext'];

  List<String> episodeUrls(String id, String ext) => ['${account.server}/series/$_u/$_p/$id.$ext'];

  /// Replay (« timeshift ») : début au format du serveur AAAA-MM-JJ:HH-MM, durée en minutes.
  List<String> replayUrls(int id, EpgEntry e) {
    String two(int n) => n.toString().padLeft(2, '0');
    var start = '';
    final m = RegExp(r'^(\d{4}-\d{2}-\d{2})[ T](\d{2}):(\d{2})').firstMatch(e.rawStart);
    if (m != null) {
      start = '${m[1]}:${m[2]}-${m[3]}';
    } else {
      final t = e.start;
      start = '${t.year}-${two(t.month)}-${two(t.day)}:${two(t.hour)}-${two(t.minute)}';
    }
    final dur = e.end.difference(e.start).inMinutes.clamp(1, 600) + 2;
    return [
      '${account.server}/timeshift/$_u/$_p/$dur/$start/$id.ts',
      '${account.server}/streaming/timeshift.php?username=$_u&password=$_p&stream=$id&start=$start&duration=$dur',
    ];
  }
}
