import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'errors.dart';
import 'models.dart';
import 'my_videos.dart';

class EventEpisode {
  final int n;
  final String title, plot, image, fileId;
  const EventEpisode(this.n, this.title, this.plot, this.image, this.fileId);
}

/// Série maison : des vidéos à nous, visibles seulement à partir d'une date et mises en avant jusqu'à une autre.
///
/// Tout vient du serveur (titre, affiches, heures, fichiers) : avant l'heure il ne donne que l'heure, et une
/// vidéo remplacée est prise sans mettre l'appli à jour.
class EventShow extends ChangeNotifier {
  EventShow._();
  static final I = EventShow._();

  static const _url = 'https://lhhuyysxuuiaksvtafbd.supabase.co/functions/v1/utopia-evenement';

  /// Essais : remplace internet, et l'heure.
  static Future<Map> Function()? debugFetch;
  static DateTime Function()? debugNow;

  String slug = '', title = '', plot = '', poster = '', backdrop = '';
  bool posterTitled = false; // le titre est déjà écrit sur l'affiche
  DateTime? end;
  List<EventEpisode> episodes = const [];
  Timer? _timer;
  bool _loading = false;
  Duration _skew = Duration.zero; // écart entre l'horloge du serveur et celle de la TV (souvent fausse)

  DateTime get now => debugNow?.call() ?? DateTime.now().add(_skew);

  /// Sortie : on peut la regarder.
  bool get out => episodes.isNotEmpty;

  /// Mise en avant partout, jusqu'à l'heure prévue.
  bool get featured => out && end != null && now.isBefore(end!);

  String key(EventEpisode e) => 'drive:special-$slug-${e.n}';

  Future<void> start() async {
    if (debugFetch == null && !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final p = await SharedPreferences.getInstance(), c = p.getString('eventShow');
      if (c != null) _apply(jsonDecode(c) as Map);
    } catch (_) {}
    await load();
  }

  void _apply(Map j) {
    final eps = [
      for (final e in (j['episodes'] as List?) ?? const [])
        if (e is Map && asStr(e['id']).isNotEmpty) EventEpisode(asInt(e['n']), asStr(e['titre']), asStr(e['resume']), asStr(e['image']), asStr(e['id'])),
    ];
    slug = asStr(j['slug']);
    title = asStr(j['titre']);
    plot = asStr(j['resume']);
    poster = asStr(j['affiche']);
    posterTitled = j['titree'] == true;
    backdrop = asStr(j['fond']);
    end = asInt(j['fin']) > 0 ? DateTime.fromMillisecondsSinceEpoch(asInt(j['fin'])) : null;
    episodes = eps;
    notifyListeners();
  }

  /// Relit le serveur, puis prévoit la prochaine fois : pile à l'heure de sortie, et régulièrement ensuite.
  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    var next = const Duration(minutes: 15);
    try {
      final Map j;
      if (debugFetch != null) {
        j = await debugFetch!();
      } else {
        final r = await http.get(Uri.parse(_url)).timeout(const Duration(seconds: 20));
        if (r.statusCode != 200) throw 'évènement : ${r.statusCode}';
        j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      }
      final t = asInt(j['maintenant']);
      if (t > 0) _skew = DateTime.fromMillisecondsSinceEpoch(t).difference(DateTime.now());
      final p = await SharedPreferences.getInstance();
      if ((j['episodes'] as List?)?.isNotEmpty ?? false) {
        _apply(j);
        await p.setString('eventShow', jsonEncode(j));
      } else if (!j.containsKey('episodes')) {
        // Pas encore l'heure, ou plus rien de prévu
        if (out) _apply(const {});
        await p.remove('eventShow');
        final left = DateTime.fromMillisecondsSinceEpoch(asInt(j['debut'])).difference(now);
        if (asInt(j['debut']) > 0 && left < next) next = left.isNegative ? const Duration(seconds: 20) : left + const Duration(seconds: 2);
      } else {
        next = const Duration(minutes: 2); // sortie, mais les vidéos ne sont pas encore dans le dossier
      }
    } catch (e, st) {
      ErrorLog.add(e, st, where: 'évènement');
      next = const Duration(minutes: 2);
    } finally {
      _loading = false;
    }
    // La mise en avant s'arrête à l'heure, même appli ouverte
    final left = featured ? end!.difference(now) + const Duration(seconds: 1) : null;
    if (left != null && left < next) next = left;
    _timer?.cancel();
    if (debugFetch == null) {
      _timer = Timer(next, () {
        notifyListeners();
        load();
      });
    }
  }

  List<PlayItem> get playlist => [
        for (final e in episodes)
          PlayItem(
            kind: MediaKind.movie,
            key: key(e),
            title: title,
            subtitle: e.title,
            image: e.image.isNotEmpty ? e.image : poster,
            plot: e.plot,
            // (une adresse complète si un jour la vidéo est rangée ailleurs que sur Drive)
            urls: e.fileId.startsWith('http') ? [e.fileId] : [MyVideo.driveUrl(e.fileId), 'https://drive.google.com/uc?export=download&id=${e.fileId}&confirm=t'],
            meta: {
              'type': 'drive',
              'special': slug,
              'ep': e.n,
              'title': title,
              'sub': e.title,
              'image': e.image.isNotEmpty ? e.image : poster,
              'poster': poster,
              'backdrop': e.image.isNotEmpty ? e.image : backdrop,
            },
          ),
      ];

  bool started(EventEpisode e) {
    final p = AppState.I.progressFor(key(e));
    return p != null && p['done'] != true;
  }

  double? progress(EventEpisode e) {
    final p = AppState.I.progressFor(key(e));
    if (p == null || p['done'] == true) return null;
    final d = asInt(p['dur']);
    return d > 0 ? asInt(p['pos']) / d : null;
  }

  /// Épisode à lancer : celui commencé, sinon le premier pas encore vu, sinon le premier.
  int get nextIndex {
    final a = episodes.indexWhere(started);
    if (a >= 0) return a;
    final b = episodes.indexWhere((e) => !AppState.I.isWatched(key(e)));
    return b < 0 ? 0 : b;
  }

  String get playLabel {
    if (!out) return 'Regarder';
    final e = episodes[nextIndex];
    return started(e) ? 'Reprendre l’épisode ${e.n}' : e.n == 1 ? 'Regarder' : 'Regarder l’épisode ${e.n}';
  }
}
