import 'dart:async';

import 'package:flutter/foundation.dart';

import 'app_state.dart';
import 'models.dart';

/// Guide des programmes chargé à la demande (uniquement les chaînes affichées),
/// avec un nombre limité de requêtes en parallèle et un cache de 10 minutes.
class EpgCache {
  EpgCache._(this.limit);
  static final EpgCache I = EpgCache._(3);

  /// Guide en grille et matchs du jour : la journée entière.
  static final EpgCache day = EpgCache._(24);

  final int limit;

  final _data = <int, ValueNotifier<List<EpgEntry>?>>{};
  final _fetchedAt = <int, DateTime>{};
  final _queue = <int>[];
  int _running = 0;
  static const _maxParallel = 3;

  ValueListenable<List<EpgEntry>?> listen(int streamId) {
    final n = _data.putIfAbsent(streamId, () => ValueNotifier(null));
    final at = _fetchedAt[streamId];
    if (at == null || DateTime.now().difference(at) > const Duration(minutes: 10)) {
      if (!_queue.contains(streamId)) {
        _fetchedAt[streamId] = DateTime.now();
        // Les dernières chaînes demandées (celles qu'on voit) passent en premier
        _queue.insert(0, streamId);
        while (_queue.length > (limit > 3 ? 160 : 40)) {
          _fetchedAt.remove(_queue.removeLast()); // jamais demandée : le guide restait vide 10 minutes si on y revenait
        }
        _pump();
      }
    }
    return n;
  }

  void _pump() {
    while (_running < _maxParallel && _queue.isNotEmpty) {
      final id = _queue.removeAt(0);
      _running++;
      final api = AppState.I.api;
      final future = api == null ? Future.value(<EpgEntry>[]) : api.shortEpg(id, limit: limit);
      future.then((list) {
        _data[id]?.value = list;
      }).catchError((_) {
        _data[id]?.value = const [];
      }).whenComplete(() {
        _running--;
        _pump();
      });
    }
  }

  /// Encore en route (la page « Matchs du jour » dit où elle en est).
  int get waiting => _queue.length + _running;

  List<EpgEntry>? peek(int id) => _data[id]?.value;

  void clear() {
    _queue.clear();
    _fetchedAt.clear();
    for (final n in _data.values) {
      n.value = null;
    }
  }
}
