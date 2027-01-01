import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';

import '../player/player_screen.dart';
import '../widgets/tv_text_field.dart';
import 'app_state.dart';
import 'errors.dart';
import 'launcher.dart';
import 'models.dart';
import 'native.dart';

/// Où en est le lecteur ouvert sur la TV.
typedef TvState = ({bool open, bool playing, bool loading, double pos, double dur, String error});

class TvFound {
  final String host, name;
  const TvFound(this.host, this.name);
}

/// « Envoyer sur ma TV » : l'appli UTOPIA de la TV écoute sur le Wi-Fi, celle du téléphone la trouve et
/// lui dit quoi lire. La TV lit avec son propre lecteur : tous les formats passent, sans rien convertir.
///
/// Seuls les appareils connectés au même abonnement se répondent ; ses identifiants ne circulent jamais.
class TvLink {
  static const port = 47811;
  static final navigator = GlobalKey<NavigatorState>();
  /// Dernier Retour envoyé par un téléphone : il ne ferme pas l'appli (il ne pourrait plus la rouvrir).
  static DateTime phoneBack = DateTime(2000);

  static HttpServer? _server;

  /// Empreinte de l'abonnement : prouve qu'on a le même, sans le donner.
  static String get key {
    final a = AppState.I.current;
    return a == null ? '' : sha256.convert(utf8.encode('utopia-tv|${a.id}|${a.password}')).toString();
  }

  // ---------------- Côté TV ----------------
  static Future<void> listen() async {
    if (_server != null) return;
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
      _server!.listen((r) => _answer(r).catchError((Object _) {}), onError: (_) {});
    } catch (e) {
      ErrorLog.add('Réception depuis le téléphone indisponible ($e)', null, where: 'info');
    }
  }

  static Future<void> close() async {
    await _server?.close(force: true);
    _server = null;
  }

  static Future<void> _answer(HttpRequest req) async {
    final res = req.response..headers.contentType = ContentType.json;
    Future<void> reply(Map<String, Object?> j, [int code = 200]) {
      res.statusCode = code;
      res.write(jsonEncode(j));
      return res.close();
    }

    if (key.isEmpty || req.headers.value('x-utopia') != key) return reply({'app': 'utopia'}, HttpStatus.forbidden);
    switch (req.uri.path) {
      case '/bonjour':
        return reply({'app': 'utopia', 'name': await Native.deviceName()});
      case '/etat':
        final s = await _state();
        final field = _field();
        return reply({'champ': field != null, if (field != null) 'texte': field.widget.obscureText ? '' : field.textEditingValue.text, 'titre': s.open ? PlayerScreen.remoteTitle : '', 'open': s.open, 'playing': s.playing, 'loading': s.loading, 'pos': s.pos, 'dur': s.dur, 'error': s.error});
      case '/commande':
        final j = await _body(req);
        final v = (j['v'] as num?)?.toDouble() ?? 0;
        if (Native.playing) {
          await Native.remote(asStr(j['c']), v);
        } else {
          PlayerScreen.remote?.call(asStr(j['c']), v);
        }
        return reply({'ok': true});
      case '/touche':
        final k = asStr((await _body(req))['k']);
        if (k == 'accueil') {
          if (Native.playing) await Native.remote('stop', 0);
          navigator.currentState?.popUntil((r) => r.isFirst);
        } else {
          if (k == 'retour') phoneBack = DateTime.now();
          await Native.key(k);
        }
        return reply({'ok': true});
      case '/texte':
        final j = await _body(req), f = _field(), t = asStr(j['t']);
        if (f == null) return reply({'ok': false}, HttpStatus.conflict);
        f.userUpdateTextEditingValue(TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length)), SelectionChangedCause.keyboard);
        TvKeyboard.typed.value++;
        if (j['fini'] == true) {
          f.widget.onSubmitted?.call(t);
          if (TvKeyboard.target != null) await Native.key('retour'); // le clavier de la TV se referme
        }
        return reply({'ok': true});
      case '/lire':
        final why = await _play(await _body(req));
        return reply({'ok': why == null, 'error': why}, why == null ? 200 : HttpStatus.conflict);
    }
    return reply({}, HttpStatus.notFound);
  }

  /// Le champ de texte choisi sur la TV, s'il y en a un.
  static EditableTextState? _field() {
    final k = TvKeyboard.target;
    if (k != null && k.mounted) return k;
    final c = FocusManager.instance.primaryFocus?.context;
    return c != null && c.mounted ? c.findAncestorStateOfType<EditableTextState>() : null;
  }

  static Future<Map<String, dynamic>> _body(HttpRequest req) async {
    final b = <int>[];
    await for (final c in req) {
      b.addAll(c);
      if (b.length > 100000) throw const FormatException('trop long');
    }
    return Map<String, dynamic>.from(jsonDecode(utf8.decode(b)) as Map);
  }

  static Future<TvState> _state() async {
    if (Native.playing) {
      final r = await Native.remote('etat', 0);
      if (r != null) return (open: true, playing: r['playing'] == true, loading: r['loading'] == true, pos: asInt(r['pos']) / 1000, dur: asInt(r['dur']) / 1000, error: '');
    }
    return PlayerScreen.remoteState?.call() ?? (open: false, playing: false, loading: false, pos: 0.0, dur: 0.0, error: '');
  }

  static Future<String?> _play(Map<String, dynamic> j) async {
    final s = AppState.I;
    final nav = navigator.currentState;
    if (nav == null || WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) return 'Ouvre UTOPIA sur la TV, puis réessaie.';
    if (!s.profileChosen) return 'Choisis un profil sur la TV, puis réessaie.';
    final id = asStr(j['key']), meta = Map<String, dynamic>.from(j['meta'] as Map? ?? {});
    final channel = s.channelById[asInt(j['channel'])];
    if (channel == null && meta['type'] != 'movie' && meta['type'] != 'episode' && meta['type'] != 'drive') return 'La TV ne trouve pas ce titre dans son catalogue.';
    final pos = Duration(seconds: asInt(j['pos'])), dur = Duration(seconds: asInt(j['dur']));
    if (channel == null) {
      await s.removeProgress(id);
      await s.saveProgress(id, pos, dur, meta);
    }
    if (Native.playing) await Native.remote('stop', 0);
    nav.popUntil((r) => r.isFirst);
    await Future<void>.delayed(const Duration(milliseconds: 400)); // l'ancien film rend sa connexion
    if (!nav.mounted) return 'Réessaie dans un instant.';
    unawaited(channel != null ? Launcher.playChannels(nav.context, [channel], 0) : Launcher.resume(nav.context, id, meta));
    return null;
  }

  // ---------------- Côté téléphone ----------------
  static Future<TvFound?> hello(String host) async {
    final j = await ask(host, '/bonjour', timeout: const Duration(seconds: 3));
    return j?['app'] == 'utopia' && j?['name'] != null ? TvFound(host, asStr(j!['name'])) : null;
  }

  /// Les TV du Wi-Fi où UTOPIA est ouverte avec le même abonnement.
  static Stream<TvFound> find() {
    final out = StreamController<TvFound>();
    () async {
      try {
        final hosts = await neighbours();
        var next = 0;
        Future<void> walk() async {
          while (next < hosts.length && !out.isClosed) {
            final h = hosts[next++];
            if (!await knock(h, port)) continue;
            final t = await hello(h);
            if (t != null && !out.isClosed) out.add(t);
          }
        }

        await Future.wait([for (var i = 0; i < 40; i++) walk()]);
      } catch (e) {
        ErrorLog.add('Recherche de la TV : $e', null, where: 'info');
      }
      await out.close();
    }();
    return out.stream;
  }

  /// Essais : une TV inventée, sans réseau.
  static Map<String, dynamic>? Function(String path, Object? body)? debugTv;

  static Future<Map<String, dynamic>?> ask(String host, String path, {Map<String, Object?>? body, Duration timeout = const Duration(seconds: 6)}) async {
    if (debugTv != null) return debugTv!(path, body);
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final r = await c.openUrl(body == null ? 'GET' : 'POST', Uri.parse('http://$host:$port$path'));
      r.headers.set('x-utopia', key);
      if (body != null) r.add(utf8.encode(jsonEncode(body)));
      final res = await r.close().timeout(timeout);
      final text = await utf8.decodeStream(res).timeout(timeout);
      final j = jsonDecode(text);
      return j is Map<String, dynamic> ? {...j, 'code': res.statusCode} : null;
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }

  /// Mes adresses sur le Wi-Fi ou le câble (pas le réseau mobile, pas un VPN).
  static Future<List<String>> myAddresses() async => [
        for (final n in await NetworkInterface.list(type: InternetAddressType.IPv4))
          if (!RegExp(r'^(pdp_ip|rmnet|ccmni|utun|tun|ppp|ipsec|dummy)').hasMatch(n.name))
            for (final a in n.addresses)
              if (RegExp(r'^(192\.168|10\.|172\.(1[6-9]|2\d|3[01])\.)').hasMatch(a.address)) a.address,
      ];

  /// Adresses des autres appareils du Wi-Fi (réseau domestique : 254 au plus).
  static Future<List<String>> neighbours() async {
    if (debugTv != null) return const [];
    final mine = await myAddresses();
    final out = {
      for (final a in mine)
        for (var i = 1; i < 255; i++) '${a.substring(0, a.lastIndexOf('.'))}.$i',
    };
    return out.difference(mine.toSet()).toList();
  }

  /// Vrai si quelque chose écoute à cette adresse.
  static Future<bool> knock(String host, int port, {Duration timeout = const Duration(milliseconds: 1200), void Function()? onBlocked, void Function()? onReached}) async {
    try {
      final s = await Socket.connect(host, port, timeout: timeout);
      s.destroy();
      onReached?.call();
      return true;
    } on SocketException catch (e) {
      if (e.osError?.errorCode == 61) onReached?.call(); // il a répondu « non » : il est joignable
      if (e.osError?.errorCode == 65) onBlocked?.call(); // iPhone : « aucune route », l'accès au réseau local est refusé
      return false;
    } catch (_) {
      return false;
    }
  }
}
