import 'dart:async';
import 'dart:io';
import 'dart:math';

/// Relais local pour les serveurs qui n'acceptent qu'une connexion à la fois.
///
/// Pour reprendre un film au milieu, le lecteur (mpv) ouvre une 2e connexion AVANT de fermer la
/// première : ces serveurs la refusent et le film repart du début. Ici, on ferme toujours
/// l'ancienne connexion d'abord, puis on insiste un peu le temps que le serveur la libère.
class Relay {
  Relay._(this._server, this._source, this._userAgent);

  final HttpServer _server;
  final Uri _source;
  final String _userAgent;
  final _path = '/${Random.secure().nextInt(1 << 32).toRadixString(16)}';
  HttpClient? _client;
  int _turn = 0;

  /// Le serveur a répondu, mais pour dire non (à distinguer d'une coupure du réseau).
  bool refused = false;

  /// Serveurs repérés comme ayant besoin du relais (jusqu'à la fermeture de l'appli).
  static final hosts = <String>{};

  static Future<Relay> start(String url, String userAgent) async {
    final r = Relay._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), Uri.parse(url), userAgent);
    r._server.listen(r._serve, onError: (_) {});
    return r;
  }

  String get url => 'http://127.0.0.1:${_server.port}$_path';

  Future<void> _serve(HttpRequest req) async {
    final res = req.response;
    if (req.uri.path != _path) {
      res.statusCode = HttpStatus.notFound;
      return _end(res);
    }
    final turn = ++_turn;
    _client?.close(force: true);
    final client = _client = HttpClient()
      ..userAgent = _userAgent
      ..autoUncompress = false
      ..badCertificateCallback = ((_, __, ___) => true) // comme le lecteur : beaucoup de serveurs IPTV sont auto-signés
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final range = req.headers.value(HttpHeaders.rangeHeader);
      HttpClientResponse? up;
      for (var i = 0; i < 12 && turn == _turn; i++) {
        try {
          final r = await client.getUrl(_source);
          if (range != null) r.headers.set(HttpHeaders.rangeHeader, range);
          up = await r.close();
          if (up.statusCode < 400 || up.statusCode == 404 || up.statusCode == 416) break;
          refused = true;
          await up.drain<void>();
        } on IOException {
          up = null; // certains serveurs coupent la ligne au lieu de répondre « refusé »
        }
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      if (up == null || turn != _turn) {
        res.statusCode = HttpStatus.serviceUnavailable;
        return;
      }
      res.statusCode = up.statusCode;
      for (final h in const ['content-type', 'content-range', 'accept-ranges']) {
        final v = up.headers.value(h);
        if (v != null) res.headers.set(h, v);
      }
      res.contentLength = up.statusCode < 400 ? up.contentLength : 0;
      if (up.statusCode < 400) await res.addStream(up);
    } catch (_) {
      // Connexion coupée d'un côté ou de l'autre (saut, arrêt) : le lecteur redemande
    } finally {
      client.close(force: true);
      await _end(res);
    }
  }

  static Future<void> _end(HttpResponse res) async {
    try {
      await res.close();
    } catch (_) {}
  }

  void close() {
    _turn++;
    _client?.close(force: true);
    _server.close(force: true);
  }
}
