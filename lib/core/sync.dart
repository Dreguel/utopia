import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' as c;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'errors.dart';
import 'models.dart';
import 'native.dart';
import 'room.dart';
import 'tmdb.dart' show showTitle;
import 'watch_log.dart';

/// Un profil déjà synchronisé ailleurs avec le même abonnement.
class SyncFound {
  final String code, name;
  final List<String> devices;
  final int at;
  const SyncFound(this.code, this.name, this.devices, this.at);
}

/// Le même profil sur plusieurs appareils, relié par un code. Fusionne, n'efface jamais ce que l'autre a fait.
class Sync extends ChangeNotifier with WidgetsBindingObserver {
  Sync._();
  static final Sync I = Sync._();

  String code = '';
  DateTime? last;
  String error = '';
  bool busy = false;
  Map<String, dynamic> devices = {}; // identifiant -> {n: nom, at: dernière fois}

  Room? _room;
  int _rev = 0;
  String _scope = '', _device = '', _sent = '';
  Map<String, dynamic>? _base;
  Timer? _soon, _often;
  bool _again = false, _applying = false;

  bool get on => _room != null;

  /// Le code suffit : l'adresse du serveur peut s'écrire autrement d'un appareil à l'autre (http, https, port…).
  static const _salt = 'synchro 2';

  /// Quelques films tirés du catalogue (numéro et début du titre) : deux abonnements sont compatibles si ce sont les mêmes.
  static Map<String, String> catalogue([Iterable<Movie>? films]) {
    final l = topBy<Movie>(films ?? AppState.I.movies, 80, (m) => (m.id * 2654435761) & 0xffffffff);
    return {for (final m in l) '${m.id}': _short(m.name)};
  }

  static String _short(String s) {
    final t = fold(showTitle(s)).replaceAll(RegExp('[^a-z0-9]'), '');
    return t.length > 14 ? t.substring(0, 14) : t;
  }

  static bool sameCatalogue(Map? theirs) {
    final s = AppState.I;
    if (theirs == null || theirs.length < 10 || s.movies.length < 10) return true;
    var n = 0;
    for (final e in theirs.entries) {
      final m = s.movieById[int.tryParse('${e.key}')];
      if (m != null && _short(m.name) == e.value) n++;
    }
    return n * 2 >= theirs.length;
  }

  void start() {
    WidgetsBinding.instance.addObserver(this);
    AppState.I.addListener(_changed);
    _often = Timer.periodic(const Duration(minutes: 3), (_) => sync());
    open();
  }

  @visibleForTesting
  void stop() {
    WidgetsBinding.instance.removeObserver(this);
    AppState.I.removeListener(_changed);
    _soon?.cancel();
    _often?.cancel();
    _room = null;
    _scope = '';
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed || state == AppLifecycleState.paused) sync();
  }

  void _changed() {
    if (_applying) return;
    if (AppState.I.current == null || !AppState.I.profileChosen) return;
    if (AppState.I.scope != _scope) {
      open();
      return;
    }
    if (!on) return;
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 12), sync);
  }

  /// Le profil ouvert est-il relié ? Alors on se met à jour.
  Future<void> open() async {
    final s = AppState.I;
    if (s.current == null || !s.profileChosen) return;
    final scope = _scope = s.scope, p = await SharedPreferences.getInstance();
    _device = p.getString('sync.device') ?? '';
    if (_device.isEmpty) await p.setString('sync.device', _device = Room.newCode(8));
    _room = null;
    _base = null;
    _rev = 0;
    _sent = code = error = '';
    devices = {};
    last = null;
    try {
      final j = jsonDecode(p.getString('sync|$scope') ?? '{}') as Map;
      if (asStr(j['id']).length == 64) {
        code = asStr(j['code']);
        _room = Room(asStr(j['id']), base64.decode(asStr(j['key'])));
        // Relié avant : même code, nouvelle adresse, que tous les appareils trouvent
        if (asInt(j['v']) < 2) {
          final r = await Room.open(code, _salt);
          if (s.scope != scope) return;
          _room = r;
          await p.remove('syncbase|$scope');
          await _keep(p, scope, code, r);
        }
        final b = p.getString('syncbase|$scope');
        if (b != null) _base = Map<String, dynamic>.from(jsonDecode(b) as Map);
      }
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'synchro');
    }
    notifyListeners();
    if (on) await sync();
  }

  static Future<void> _keep(SharedPreferences p, String scope, String code, Room r) =>
      p.setString('sync|$scope', jsonEncode({'v': 2, 'code': code, 'id': r.id, 'key': base64.encode(r.secret)}));

  /// Relie ce profil. [create] : nouveau code ; sinon le code doit déjà exister. Répond le message d'erreur, ou rien.
  Future<String?> link(String typed, {bool create = false}) async {
    final s = AppState.I, scope = s.scope, c = Room.clean(typed);
    if (c.length != 10) return 'Un code fait 10 lettres et chiffres.';
    try {
      final room = await Room.open(c, _salt);
      final (rev, data) = await room.read();
      if (!create && rev == 0) return 'Ce code n’existe pas. Vérifie les lettres, et que l’autre appareil a bien la dernière version d’UTOPIA et affiche encore ce code.';
      if (data is Map && !sameCatalogue(data['k'] as Map?)) return 'L’autre appareil a un abonnement différent : les films n’y sont pas les mêmes, on ne peut pas les relier.';
      if (scope != s.scope) return 'Le profil a changé, réessaie.';
      final p = await SharedPreferences.getInstance();
      await p.remove('syncbase|$scope');
      await _keep(p, scope, c, room);
      await open();
      return error.isEmpty ? null : error;
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'synchro');
      return 'Pas de réponse. Vérifie ta connexion, puis réessaie.';
    }
  }

  // ---------- Retrouver ses appareils sans rien taper ----------
  // Une salle chiffrée par l'abonnement lui-même (identifiant et mot de passe, jamais envoyés) : elle dit
  // quels profils sont synchronisés, pour le proposer dès l'ouverture sur un nouvel appareil.
  final Map<String, Room> _dirs = {};
  String _told = '';

  Future<Room?> _directory() async {
    final a = AppState.I.current;
    if (a == null || a.username.isEmpty) return null;
    final h = c.sha256.convert(utf8.encode('${a.username}\u0000${a.password}')).toString();
    return _dirs[h] ??= await Room.open(h, 'annuaire 1');
  }

  Future<void> _edit(void Function(Map<String, dynamic> p) change) async {
    final room = await _directory();
    if (room == null) return;
    for (var i = 0; i < 3; i++) {
      final (rev, got) = await room.read();
      final p = Map<String, dynamic>.from(SyncMerge._m(SyncMerge._m(got)['p'])), before = jsonEncode(p);
      change(p);
      final old = DateTime.now().subtract(const Duration(days: 120)).millisecondsSinceEpoch;
      p.removeWhere((_, v) => SyncMerge._at(v) < old);
      if (jsonEncode(p) == before) return;
      final (ok, _, _) = await room.write(rev, {'p': p});
      if (ok) return;
    }
  }

  /// Dit aux autres appareils que ce profil se synchronise (une fois par ouverture).
  Future<void> _tell() async {
    final s = AppState.I, key = '$_scope|$code|${devices.length}';
    if (!on || code.isEmpty || _told == key) return;
    _told = key;
    final mine = code, name = s.profile.name, names = [for (final d in devices.values) asStr(SyncMerge._m(d)['n'])];
    try {
      await _edit((p) => p[mine] = {'n': name, 'd': names, 'at': DateTime.now().millisecondsSinceEpoch});
    } catch (e) {
      _told = ''; // pas de réseau : la prochaine fois
    }
  }

  /// Profils synchronisés ailleurs avec cet abonnement, sauf ceux déjà reliés ici.
  Future<List<SyncFound>> find() async {
    final room = await _directory();
    if (room == null) return const [];
    final (_, got) = await room.read();
    final p = await SharedPreferences.getInstance(), here = <String>{};
    for (final k in p.getKeys().where((k) => k.startsWith('sync|'))) {
      try {
        here.add(asStr((jsonDecode(p.getString(k) ?? '{}') as Map)['code']));
      } catch (_) {}
    }
    final mine = fold(AppState.I.profile.name);
    return [
      for (final e in SyncMerge._m(SyncMerge._m(got)['p']).entries)
        if (!here.contains('${e.key}'))
          SyncFound('${e.key}', asStr(SyncMerge._m(e.value)['n']), [for (final d in SyncMerge._l(SyncMerge._m(e.value)['d'])) '$d'], SyncMerge._at(e.value)),
    ]..sort((a, b) {
        final x = fold(a.name) == mine, y = fold(b.name) == mine;
        return x != y ? (x ? -1 : 1) : b.at.compareTo(a.at);
      });
  }

  /// Cet appareil arrête de suivre les autres (tout ce qu'il a reste là). [erase] : supprime aussi la copie en ligne.
  Future<void> unlink({bool erase = false}) async {
    final p = await SharedPreferences.getInstance(), r = _room;
    if (erase) {
      final gone = code;
      await r?.erase();
      unawaited(_edit((p) => p.remove(gone)).catchError((Object _) {}));
    }
    await p.remove('sync|$_scope');
    await p.remove('syncbase|$_scope');
    await open();
  }

  Future<void> sync() async {
    final room = _room, scope = _scope, s = AppState.I;
    if (room == null || s.current == null || s.scope != scope) return;
    if (busy) {
      _again = true;
      return;
    }
    busy = true;
    try {
      for (var tries = 0; tries < 4; tries++) {
        final (rev, got) = await room.read(_base == null ? 0 : _rev);
        if (s.scope != scope || _room != room) return;
        if (rev == 0 && _base != null) {
          // Effacé en ligne depuis un autre appareil : surtout ne pas en conclure que tout a été supprimé
          busy = false;
          await unlink();
          return;
        }
        final mine = await _mine();
        final sig = jsonEncode(mine);
        if (got == null && rev == _rev && _base != null && sig == _sent) break; // rien de neuf des deux côtés
        Map<String, dynamic> theirs;
        var at = rev;
        if (got != null) {
          theirs = Map<String, dynamic>.from(got as Map);
        } else if (rev == 0) {
          theirs = {};
        } else {
          final (r2, full) = await room.read();
          if (full is! Map) throw const FormatException('synchro illisible');
          theirs = Map<String, dynamic>.from(full);
          at = r2;
        }
        final merged = SyncMerge.all(_base, mine, theirs);
        (merged['d'] as Map)[_device] = {'n': await Native.shortName(), 'at': DateTime.now().millisecondsSinceEpoch};
        if (!SyncMerge.same(merged, theirs)) {
          final (ok, r, _) = await room.write(at, merged);
          if (!ok) continue; // un autre appareil vient d'écrire : on refait la fusion avec lui
          at = r;
        }
        if (s.scope != scope || _room != room) return;
        // Ce qui a changé ici pendant l'échange est gardé
        final now = await _mine(), end = SyncMerge.all(SyncMerge.base(mine), now, merged);
        await _apply(end, scope);
        _rev = at;
        _base = SyncMerge.base(merged);
        _sent = jsonEncode(await _mine());
        devices = Map<String, dynamic>.from(merged['d'] as Map);
        await (await SharedPreferences.getInstance()).setString('syncbase|$scope', jsonEncode(_base));
        break;
      }
      last = DateTime.now();
      error = '';
      unawaited(_tell());
    } catch (e, st) {
      error = 'Pas de réponse, on réessaiera tout seul.';
      if (e is! TimeoutException) ErrorLog.add(e, st, where: 'synchro');
    } finally {
      busy = false;
      notifyListeners();
      if (_again) {
        _again = false;
        _soon?.cancel();
        _soon = Timer(const Duration(seconds: 5), sync);
      }
    }
  }

  Future<Map<String, dynamic>> _mine() async {
    final s = AppState.I;
    return {
      'p': {for (final e in s.progress.entries) e.key: Map<String, dynamic>.from(e.value)},
      'f': s.favorites.toList(),
      't': Map<String, dynamic>.from(s.tastes),
      'l': [for (final l in s.lists) l.toJson()],
      'c': s.recentChannels.take(30).toList(),
      'w': {_device: await WatchLog.I.raw()},
      'd': <String, dynamic>{},
      'k': catalogue(),
    };
  }

  Future<void> _apply(Map<String, dynamic> m, String scope) async {
    _applying = true;
    try {
      await AppState.I.applySync(
        progress: {for (final e in (m['p'] as Map).entries) '${e.key}': Map<String, dynamic>.from(e.value as Map)},
        favorites: {for (final f in m['f'] as List) '$f'},
        tastes: {for (final e in (m['t'] as Map).entries) '${e.key}': asInt(e.value)},
        lists: [for (final l in m['l'] as List) UserList.fromJson(l as Map)],
        recent: [for (final c in m['c'] as List) asInt(c)],
      );
      final others = Map<String, dynamic>.from(m['w'] as Map)..remove(_device);
      await (await SharedPreferences.getInstance()).setString('watchx|$scope', jsonEncode(others));
    } finally {
      _applying = false;
    }
  }
}

/// La fusion, sans réseau ni appareil : trois versions (la dernière commune, la mienne, l'autre) en donnent une.
class SyncMerge {
  static const maxProgress = 400;

  static Map _m(dynamic v) => v is Map ? v : const {};
  static List _l(dynamic v) => v is List ? v : const [];
  static int _at(dynamic v) => asInt(_m(v)['at']);

  /// Ce qu'il faut retenir de la dernière version commune.
  static Map<String, dynamic> base(Map m) => {
        'p': {for (final e in _m(m['p']).entries) '${e.key}': _at(e.value)},
        'f': _l(m['f']),
        't': _m(m['t']),
        'l': _l(m['l']),
        'c': _l(m['c']),
      };

  static bool same(Map a, Map b) {
    // L'heure de passage d'un appareil seule ne vaut pas une écriture, sauf une fois par heure
    Object? trim(Map m) => {...m, 'd': {for (final e in _m(m['d']).entries) '${e.key}': '${_m(e.value)['n']}|${_at(e.value) ~/ 3600000}'}};
    return jsonEncode(_sorted(trim(a))) == jsonEncode(_sorted(trim(b)));
  }

  static Object? _sorted(Object? v) => v is Map
      ? {for (final k in v.keys.map((k) => '$k').toList()..sort()) k: _sorted(v[k])}
      : v is List
          ? [for (final x in v) _sorted(x)]
          : v;

  static List<T> _set<T>(Iterable<T>? base, Iterable<T> mine, Iterable<T> theirs) {
    final b = {...?base}, m = {...mine}, t = {...theirs};
    return [
      for (final x in m) if (t.contains(x) || !b.contains(x)) x,
      for (final x in t) if (!m.contains(x) && !b.contains(x)) x,
    ];
  }

  /// Tout disparu d'un coup d'un côté (mise à jour ratée, stockage abîmé) : ce n'est pas quelqu'un qui a tout
  /// retiré, il n'existe aucun bouton pour ça. On oublie la version commune, donc rien n'est effacé.
  static Map _safe(Map base, Map mine, Map theirs) {
    bool lost(dynamic had, dynamic a, dynamic b) => (had as dynamic).length >= 8 && ((a as dynamic).isEmpty as bool || (b as dynamic).isEmpty as bool);
    return {
      ...base,
      if (lost(_m(base['p']), _m(mine['p']), _m(theirs['p']))) 'p': const {},
      if (lost(_l(base['f']), _l(mine['f']), _l(theirs['f']))) 'f': const [],
    };
  }

  static Map<String, dynamic> all(Map? common, Map mine, Map theirs) {
    final base = common == null ? null : _safe(common, mine, theirs);
    // Où en est chaque titre : le plus récent gagne ; retiré d'un côté = retiré, sauf s'il a été relancé depuis
    final bp = _m(base?['p']), mp = _m(mine['p']), tp = _m(theirs['p']), p = <String, dynamic>{};
    for (final k in {...mp.keys, ...tp.keys}) {
      final m = mp[k], t = tp[k];
      if (m != null && t != null) {
        p['$k'] = _at(m) >= _at(t) ? m : t;
      } else {
        final one = m ?? t;
        if (!bp.containsKey(k) || _at(one) > asInt(bp[k])) p['$k'] = one;
      }
    }
    final keep = p.length <= maxProgress ? p : Map.fromEntries((p.entries.toList()..sort((a, b) => _at(b.value).compareTo(_at(a.value)))).take(maxProgress));

    final bt = _m(base?['t']), mt = _m(mine['t']), tt = _m(theirs['t']), t = <String, dynamic>{};
    for (final k in {...mt.keys, ...tt.keys}) {
      final v = mt[k] != bt[k] ? mt[k] : tt[k];
      if (v != null && v != 0) t['$k'] = v;
    }

    final bl = {for (final l in _l(base?['l'])) asStr(_m(l)['id']): _m(l)};
    final tl = {for (final l in _l(theirs['l'])) asStr(_m(l)['id']): _m(l)};
    final ml = <String, Map>{};
    for (final l in _l(mine['l'])) {
      var id = asStr(_m(l)['id']);
      // Première liaison : deux listes du même nom n'en font qu'une
      if (base == null && !tl.containsKey(id)) id = tl.entries.where((e) => fold(asStr(e.value['name'])) == fold(asStr(_m(l)['name']))).firstOrNull?.key ?? id;
      ml[id] = _m(l);
    }
    final lists = [
      for (final id in _set<String>(bl.keys, ml.keys, tl.keys))
        {
          'id': id,
          'name': ml[id] == null ? tl[id]!['name'] : tl[id] == null || ml[id]!['name'] != (bl[id]?['name'] ?? tl[id]!['name']) ? ml[id]!['name'] : tl[id]!['name'],
          'keys': _set<String>(_l(bl[id]?['keys']).cast<String>(), _l(ml[id]?['keys']).cast<String>(), _l(tl[id]?['keys']).cast<String>()),
        },
    ];

    final mc = _l(mine['c']), tc = _l(theirs['c']), moved = jsonEncode(mc) != jsonEncode(_l(base?['c']));
    return {
      'v': 1,
      'p': keep,
      'f': _set<String>(base == null ? null : _l(base['f']).cast<String>(), _l(mine['f']).cast<String>(), _l(theirs['f']).cast<String>()),
      't': t,
      'l': lists,
      'c': (moved ? {...mc, ...tc} : tc.isEmpty ? {...mc} : {...tc}).take(30).toList(),
      'w': {..._m(theirs['w']), ..._m(mine['w'])},
      'd': {..._m(theirs['d']), ..._m(mine['d'])},
      'k': _m(theirs['k']).isNotEmpty ? theirs['k'] : _m(mine['k']),
    };
  }
}
