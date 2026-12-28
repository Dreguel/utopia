import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter/foundation.dart';

import 'models.dart';

/// Le serveur ne garde que des salles chiffrées : ni titres, ni compte, ni code.
/// (Clé « publiable » : elle ne donne accès qu'à trois fonctions, avec un identifiant impossible à deviner.)
class Room {
  static const _url = 'https://lhhuyysxuuiaksvtafbd.supabase.co/rest/v1/rpc/';
  static const _key = 'sb_publishable_ODm0Tvz3G0rITXZHL7RI5w_g93rjwt7';

  /// Essais : remplace internet. Reçoit (fonction, arguments).
  static Future<dynamic> Function(String f, Map<String, dynamic> a)? debugCall;

  final String id; // 64 caractères hexadécimaux
  final List<int> secret; // 32 octets
  final bool short;
  const Room(this.id, this.secret, {this.short = false});

  // Sans 0/O, 1/I/L : lisible sur une TV et facile à dicter
  static const alphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';

  static String newCode(int n, [Random? r]) {
    final rnd = r ?? Random.secure();
    return List.generate(n, (_) => alphabet[rnd.nextInt(alphabet.length)]).join();
  }

  static String clean(String code) => code.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '').replaceAll('0', 'Q').replaceAll('O', 'Q').replaceAll(RegExp('[1IL]'), 'J');
  static String pretty(String code) => code.length <= 5 ? code : '${code.substring(0, code.length ~/ 2)}-${code.substring(code.length ~/ 2)}';

  /// Volontairement lent (dérivation répétée) : essayer des codes au hasard ne mène nulle part.
  static Future<Room> open(String code, String salt, {bool short = false}) async {
    final k = await compute(_derive, (clean(code), salt, short ? 20000 : 80000));
    return Room([for (final b in k.sublist(32)) b.toRadixString(16).padLeft(2, '0')].join(), k.sublist(0, 32), short: short);
  }

  static Uint8List _derive((String, String, int) a) {
    final mac = c.Hmac(c.sha256, utf8.encode(a.$1)), out = BytesBuilder();
    for (var block = 1; block <= 2; block++) {
      var u = mac.convert([...utf8.encode('utopia|${a.$2}'), 0, 0, 0, block]).bytes;
      final t = Uint8List.fromList(u);
      for (var i = 1; i < a.$3; i++) {
        u = mac.convert(u).bytes;
        for (var k = 0; k < 32; k++) {
          t[k] ^= u[k];
        }
      }
      out.add(t);
    }
    return out.toBytes();
  }

  static Future<String> seal(Object? data, List<int> secret) => compute(_seal, (data, secret));
  static Future<dynamic> unseal(String text, List<int> secret) => compute(_unseal, (text, secret));

  static Future<String> _seal((Object?, List<int>) a) async {
    final box = await DartAesGcm.with256bits().encrypt(gzip.encode(utf8.encode(jsonEncode(a.$1))), secretKey: SecretKey(a.$2));
    return base64.encode(box.concatenation());
  }

  static Future<dynamic> _unseal((String, List<int>) a) async {
    final box = SecretBox.fromConcatenation(base64.decode(a.$1), nonceLength: 12, macLength: 16);
    return jsonDecode(utf8.decode(gzip.decode(await DartAesGcm.with256bits().decrypt(box, secretKey: SecretKey(a.$2)))));
  }

  static Future<dynamic> _call(String f, Map<String, dynamic> a) async {
    if (debugCall != null) return debugCall!(f, a);
    final h = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final q = await h.postUrl(Uri.parse('$_url$f'));
      q.headers
        ..set('apikey', _key)
        ..contentType = ContentType.json;
      q.add(utf8.encode(jsonEncode(a)));
      final r = await q.close().timeout(const Duration(seconds: 20));
      final body = await r.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
      if (r.statusCode >= 300) throw HttpException('synchro : réponse ${r.statusCode}');
      return body.isEmpty ? null : jsonDecode(body);
    } finally {
      h.close(force: true);
    }
  }

  /// (version, contenu) ; contenu nul si rien de plus récent que [after], version 0 si la salle n'existe pas.
  Future<(int, dynamic)> read([int after = 0]) async {
    final j = await _call('utopia_lire', {'p_id': id, 'p_rev': after});
    if (j is! Map) return (0, null);
    final t = asStr(j['contenu']);
    return (asInt(j['rev']), t.isEmpty ? null : await unseal(t, secret));
  }

  /// Écrit par-dessus la version [rev]. Si quelqu'un a écrit entre-temps : (faux, sa version, son contenu).
  Future<(bool, int, dynamic)> write(int rev, Object? data) async {
    final j = await _call('utopia_ecrire', {'p_id': id, 'p_rev': rev, 'p_contenu': await seal(data, secret), 'p_court': short}) as Map;
    final t = asStr(j['contenu']);
    return (j['ok'] == true, asInt(j['rev']), t.isEmpty ? null : await unseal(t, secret));
  }

  Future<void> erase() => _call('utopia_effacer', {'p_id': id});
}
