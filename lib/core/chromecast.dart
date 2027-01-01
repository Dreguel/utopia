import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

class CcDevice {
  final String name, host, model;
  final int port;
  const CcDevice({required this.name, required this.host, this.port = 8009, this.model = 'Chromecast'});
}

/// La conversation avec un Chromecast (protocole Cast v2) : une connexion chiffrée, et des messages
/// « taille sur 4 octets + protobuf » qui contiennent du JSON.
///
/// Écrit ici parce que le module « cast » ne se disait connecté qu'une fois une appli ouverte sur la TV,
/// alors qu'on attendait ce signal pour l'ouvrir : rien ne partait jamais.
class CcLink {
  static const receiver = 'urn:x-cast:com.google.cast.receiver';
  static const media = 'urn:x-cast:com.google.cast.media';
  static const _connection = 'urn:x-cast:com.google.cast.tp.connection';
  static const _heartbeat = 'urn:x-cast:com.google.cast.tp.heartbeat';
  static const home = 'receiver-0';

  CcLink._(this._socket) {
    _socket.listen(_read, onError: (Object _) => _end(), onDone: _end, cancelOnError: true);
    unawaited(_socket.done.then((_) {}, onError: (Object _) => _end()));
    _send(home, _connection, {'type': 'CONNECT'});
    _beat = Timer.periodic(const Duration(seconds: 5), (_) {
      // Plus un signe de vie : Wi-Fi coupé ou TV éteinte
      if (DateTime.now().difference(_heard) > const Duration(seconds: 20)) return _end();
      _send(home, _heartbeat, {'type': 'PING'});
    });
  }

  final SecureSocket _socket;
  final _me = 'sender-${Random().nextInt(1 << 30)}';
  final _out = StreamController<Map<String, dynamic>>();
  late final Timer _beat;
  DateTime _heard = DateTime.now();
  Uint8List _rest = Uint8List(0);
  int _request = 1;
  bool closed = false;

  /// Messages du Chromecast ; se termine quand la connexion tombe.
  Stream<Map<String, dynamic>> get messages => _out.stream;

  static Future<CcLink> open(String host, int port) async => CcLink._(await SecureSocket.connect(host, port,
      onBadCertificate: (_) => true, // (un Chromecast signe lui-même son certificat)
      timeout: const Duration(seconds: 6)));

  /// À faire une fois avant de parler à l'appli ouverte sur la TV.
  void join(String transport) => _send(transport, _connection, {'type': 'CONNECT'});

  void send(String to, String namespace, Map<String, dynamic> payload) => _send(to, namespace, {...payload, 'requestId': _request++});

  void _send(String to, String namespace, Map<String, dynamic> payload) {
    if (closed) return;
    final b = BytesBuilder();
    void varint(int v) {
      while (v > 127) {
        b.addByte(v & 127 | 128);
        v >>= 7;
      }
      b.addByte(v);
    }

    void text(int field, String s) {
      final u = utf8.encode(s);
      b.addByte(field << 3 | 2);
      varint(u.length);
      b.add(u);
    }

    b.add(const [8, 0]); // version
    text(2, _me);
    text(3, to);
    text(4, namespace);
    b.add(const [40, 0]); // du texte
    text(6, jsonEncode(payload));
    final m = b.takeBytes();
    try {
      _socket.add([...(ByteData(4)..setUint32(0, m.length)).buffer.asUint8List(), ...m]);
    } catch (_) {
      _end();
    }
  }

  void _read(Uint8List data) {
    _heard = DateTime.now();
    // Un envoi peut contenir la moitié d'un message, ou trois
    var b = _rest.isEmpty ? data : Uint8List.fromList([..._rest, ...data]);
    while (b.length >= 4) {
      final n = ByteData.sublistView(b).getUint32(0);
      if (n > 1 << 20) return _end();
      if (b.length < n + 4) break;
      try {
        _message(Uint8List.sublistView(b, 4, n + 4));
      } catch (_) {} // message inconnu : on l'ignore
      b = Uint8List.sublistView(b, n + 4);
    }
    _rest = Uint8List.fromList(b);
  }

  void _message(Uint8List m) {
    var i = 0;
    int varint() {
      var v = 0, shift = 0;
      while (true) {
        final c = m[i++];
        v |= (c & 127) << shift;
        if (c < 128) return v;
        shift += 7;
      }
    }

    String namespace = '', payload = '';
    while (i < m.length) {
      final tag = varint();
      if (tag & 7 == 0) {
        varint();
      } else if (tag & 7 == 2) {
        final n = varint(), part = Uint8List.sublistView(m, i, i + n);
        i += n;
        if (tag >> 3 == 4) namespace = utf8.decode(part);
        if (tag >> 3 == 6) payload = utf8.decode(part);
      } else {
        return;
      }
    }
    if (payload.isEmpty) return;
    final j = jsonDecode(payload);
    if (j is! Map<String, dynamic>) return;
    if (namespace == _heartbeat) {
      if (j['type'] == 'PING') _send(home, _heartbeat, {'type': 'PONG'});
    } else if (!_out.isClosed) {
      _out.add({...j, 'ns': namespace});
    }
  }

  void _end() {
    if (closed) return;
    closed = true;
    _beat.cancel();
    _socket.destroy();
    unawaited(_out.close());
  }

  Future<void> close() async {
    if (closed) return;
    _send(home, _connection, {'type': 'CLOSE'});
    try {
      await _socket.flush().timeout(const Duration(seconds: 1));
    } catch (_) {}
    _end();
  }
}
