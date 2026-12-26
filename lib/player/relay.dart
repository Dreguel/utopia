import 'dart:async';
import 'dart:io';
import 'dart:math';

/// Une ligne du relais : la demande en cours du lecteur (film) ou celle des aperçus.
class _Line {
  final String path = '/${Random.secure().nextInt(1 << 32).toRadixString(16)}';
  HttpClient? client;
  int turn = 0;

  void cut() {
    client?.close(force: true);
    client = null;
  }
}

/// Relais local pour les serveurs qui n'acceptent qu'une connexion à la fois.
///
/// Pour reprendre un film au milieu, le lecteur (mpv) ouvre une 2e connexion AVANT de fermer la
/// première : ces serveurs la refusent et le film repart du début. Ici, on ferme toujours
/// l'ancienne connexion d'abord, puis on insiste un peu le temps que le serveur la libère.
///
/// Les images d'aperçu passent par une 2e ligne. Une seule des deux parle au serveur à la fois :
/// pendant un aperçu, le film attend (il vit sur son avance), puis reprend exactement où il en était.
class Relay {
  Relay._(this._server, this._source, this._userAgent);

  final HttpServer _server;
  final Uri _source;
  final String _userAgent;
  final _film = _Line(), _thumb = _Line();
  bool _thumbs = false, _closed = false;

  /// Le serveur a répondu, mais pour dire non (à distinguer d'une coupure du réseau).
  bool refused = false;

  /// Serveurs repérés comme ayant besoin du relais (jusqu'à la fermeture de l'appli).
  static final hosts = <String>{};

  static Future<Relay> start(String url, String userAgent) async {
    final r = Relay._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), Uri.parse(url), userAgent);
    r._server.listen(r._serve, onError: (_) {});
    return r;
  }

  String get url => 'http://127.0.0.1:${_server.port}${_film.path}';
  String get thumbUrl => 'http://127.0.0.1:${_server.port}${_thumb.path}';

  /// Donne la connexion aux aperçus (vrai) ou la rend au film (faux).
  bool get thumbs => _thumbs;
  set thumbs(bool on) {
    if (on == _thumbs || _closed) return;
    _thumbs = on;
    (on ? _film : _thumb).cut();
  }

  bool _mine(_Line l) => identical(l, _thumb) == _thumbs;

  Future<void> _serve(HttpRequest req) async {
    final res = req.response;
    final line = req.uri.path == _film.path ? _film : (req.uri.path == _thumb.path ? _thumb : null);
    if (line == null) {
      res.statusCode = HttpStatus.notFound;
      return _end(res);
    }
    final turn = ++line.turn;
    bool current() => !_closed && turn == line.turn;
    line.cut();
    // Le film demande un autre endroit : il passe devant les aperçus
    if (identical(line, _film)) thumbs = false;
    final range = RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(req.headers.value(HttpHeaders.rangeHeader) ?? '');
    final from = int.parse(range?[1] ?? '0'), to = range?[2] ?? '';
    var sent = 0, total = -1, started = false;
    try {
      while (current()) {
        if (!_mine(line)) {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          continue;
        }
        final ask = range == null && sent == 0 ? null : 'bytes=${from + sent}-$to';
        final up = await _connect(line, ask, current);
        if (!current()) return;
        if (up == null) {
          if (!_mine(line)) continue; // coupé pour laisser la place à l'autre ligne
          if (!started) res.statusCode = HttpStatus.serviceUnavailable;
          return;
        }
        if (!started) {
          started = true;
          res.statusCode = up.statusCode;
          for (final h in const ['content-type', 'content-range', 'accept-ranges']) {
            final v = up.headers.value(h);
            if (v != null) res.headers.set(h, v);
          }
          total = up.statusCode < 400 ? up.contentLength : 0;
          res.contentLength = total;
          if (up.statusCode >= 400) return;
        } else if (up.statusCode != HttpStatus.partialContent) {
          return; // ce serveur ne sait pas reprendre au milieu
        }
        await res.addStream(_quiet(up).map((b) {
          sent += b.length;
          return b;
        }));
        if (total < 0 || sent >= total || _mine(line)) return; // fini, ou vraie coupure : le lecteur redemande
      }
    } catch (_) {
      // Connexion coupée côté lecteur (saut, arrêt)
    } finally {
      if (turn == line.turn) line.cut();
      await _end(res);
    }
  }

  /// Une coupure du serveur termine le flux sans erreur : on sait alors où reprendre.
  static Stream<List<int>> _quiet(Stream<List<int>> s) => s.transform(StreamTransformer.fromHandlers(
        handleError: (_, __, sink) => sink.close(),
      ));

  Future<HttpClientResponse?> _connect(_Line line, String? range, bool Function() current) async {
    for (var i = 0; i < 12 && current() && _mine(line); i++) {
      line.cut();
      final client = line.client = HttpClient()
        ..userAgent = _userAgent
        ..autoUncompress = false
        ..badCertificateCallback = ((_, __, ___) => true) // comme le lecteur : beaucoup de serveurs IPTV sont auto-signés
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final r = await client.getUrl(_source);
        if (range != null) r.headers.set(HttpHeaders.rangeHeader, range);
        final up = await r.close();
        if (up.statusCode < 400 || up.statusCode == 404 || up.statusCode == 416) return up;
        refused = true;
        await up.drain<void>();
      } on Exception {
        // certains serveurs coupent la ligne au lieu de répondre « refusé »
      } on StateError {
        // ligne coupée pendant la demande
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    return null;
  }

  static Future<void> _end(HttpResponse res) async {
    try {
      await res.close();
    } catch (_) {}
  }

  void close() {
    _closed = true;
    _film.cut();
    _thumb.cut();
    _server.close(force: true);
  }
}
