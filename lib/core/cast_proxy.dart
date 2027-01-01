import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'tv_link.dart';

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
    // AirPlay : on ne connaît pas l'appareil, on prend l'adresse du Wi-Fi
    if (device.isEmpty) return (await TvLink.myAddresses()).firstOrNull ?? '127.0.0.1';
    final net = device.contains('.') ? device.substring(0, device.lastIndexOf('.') + 1) : '192.168.';
    return all.firstWhere((a) => a.startsWith(net), orElse: () => all.firstWhere((a) => a.startsWith('192.168.'), orElse: () => all.first));
  }

  /// Le nom à la fin ne sert qu'à l'appareil : l'iPhone et l'Apple TV reconnaissent le format d'après lui.
  String urlFor(String source) {
    final ext = RegExp(r'\.(m3u8|mp4|m4v|mov|ts|aac|m4s|vtt)$').firstMatch(Uri.parse(source).path.toLowerCase())?[1];
    return 'http://$_host:${_server.port}/$_secret/${base64Url.encode(utf8.encode(source))}${ext == null ? '' : '/v.$ext'}';
  }

  Future<void> _serve(HttpRequest req) async {
    final res = req.response;
    res.headers
      ..set('Access-Control-Allow-Origin', '*')
      ..set('Access-Control-Allow-Headers', '*')
      ..set('Access-Control-Expose-Headers', 'Content-Length, Content-Range, Accept-Ranges');
    final p = req.uri.pathSegments;
    if (req.method == 'OPTIONS') return res.close();
    if (p.length < 2 || p.length > 3 || p[0] != _secret) {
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
      // Beaucoup de serveurs annoncent « fichier quelconque » : l'Apple TV refuserait un MP4
      if (p.length == 3 && RegExp(r'\.(mp4|m4v|mov)$').hasMatch(p[2])) res.headers.set('content-type', 'video/mp4');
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
