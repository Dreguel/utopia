import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Sert un flux IPTV au Chromecast depuis le téléphone, quand il refuse l'adresse d'origine : il exige
/// une autorisation (CORS) que les serveurs IPTV n'envoient pas, et certains serveurs refusent Chrome.
class CastProxy {
  CastProxy._(this._server, this._host, this._userAgent);

  final HttpServer _server;
  final String _host, _userAgent;
  final _secret = Random.secure().nextInt(1 << 32).toRadixString(16);
  final _client = HttpClient()..badCertificateCallback = (_, __, ___) => true;

  static Future<CastProxy?> start(String deviceHost, String userAgent) async {
    try {
      final s = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      final p = CastProxy._(s, await _myAddress(deviceHost), userAgent);
      s.listen((r) => p._serve(r).catchError((Object _) {}), onError: (_) {});
      return p;
    } catch (_) {
      return null;
    }
  }

  /// Mon adresse sur le même réseau que l'appareil.
  static Future<String> _myAddress(String device) async {
    final all = [for (final n in await NetworkInterface.list(type: InternetAddressType.IPv4)) ...n.addresses.map((a) => a.address)];
    final net = device.contains('.') ? device.substring(0, device.lastIndexOf('.') + 1) : '192.168.';
    return all.firstWhere((a) => a.startsWith(net), orElse: () => all.firstWhere((a) => a.startsWith('192.168.'), orElse: () => all.first));
  }

  String urlFor(String source) => 'http://$_host:${_server.port}/$_secret/${base64Url.encode(utf8.encode(source))}';

  Future<void> _serve(HttpRequest req) async {
    final res = req.response;
    res.headers
      ..set('Access-Control-Allow-Origin', '*')
      ..set('Access-Control-Allow-Headers', '*')
      ..set('Access-Control-Expose-Headers', 'Content-Length, Content-Range, Accept-Ranges');
    final p = req.uri.pathSegments;
    if (req.method == 'OPTIONS') return res.close();
    if (p.length != 2 || p[0] != _secret) {
      res.statusCode = HttpStatus.notFound;
      return res.close();
    }
    var at = Uri.parse(utf8.decode(base64Url.decode(p[1])));
    try {
      HttpClientResponse up;
      for (var i = 0;; i++) {
        final r = await _client.openUrl(req.method == 'HEAD' ? 'HEAD' : 'GET', at);
        r.followRedirects = false;
        r.headers.set(HttpHeaders.userAgentHeader, _userAgent);
        final range = req.headers.value(HttpHeaders.rangeHeader);
        if (range != null) r.headers.set(HttpHeaders.rangeHeader, range);
        up = await r.close();
        final to = up.headers.value('location');
        if (up.statusCode < 300 || up.statusCode >= 400 || to == null || i > 4) break;
        await up.drain<void>();
        at = at.resolve(to);
      }
      final type = '${up.headers.contentType ?? ''}'.toLowerCase();
      if (up.statusCode == 200 && (type.contains('mpegurl') || at.path.endsWith('.m3u8')) && req.method != 'HEAD') {
        // Liste HLS : chaque morceau repasse aussi par ici
        final list = await utf8.decodeStream(up);
        String via(String u) => urlFor('${at.resolve(u)}');
        res.headers.set('Content-Type', 'application/x-mpegURL');
        res.write(const LineSplitter().convert(list).map((l) {
          final t = l.trim();
          if (t.isEmpty) return l;
          if (t.startsWith('#')) return l.replaceAllMapped(RegExp(r'URI="([^"]+)"'), (m) => 'URI="${via(m[1]!)}"');
          return via(t);
        }).join('\n'));
        return await res.close();
      }
      res.statusCode = up.statusCode;
      for (final h in const ['content-type', 'content-range', 'accept-ranges']) {
        final v = up.headers.value(h);
        if (v != null) res.headers.set(h, v);
      }
      res.contentLength = up.contentLength;
      await res.addStream(up);
    } catch (_) {
      try {
        res.statusCode = HttpStatus.badGateway;
      } catch (_) {}
    }
    try {
      await res.close();
    } catch (_) {}
  }

  void close() {
    _client.close(force: true);
    _server.close(force: true);
  }
}
