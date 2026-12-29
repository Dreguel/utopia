import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/errors.dart';
import '../core/launcher.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// Une mesure et ce qu'elle veut dire.
class SpeedStep {
  final String title;
  String text = 'En attente';
  bool? ok; // null : pas encore mesuré
  double value = 0; // ms ou Mb/s
  SpeedStep(this.title);
}

/// D'où vient un problème : ton Wi-Fi, le serveur, ou la chaîne ?
class SpeedTest {
  final net = SpeedStep('Ta connexion internet'), server = SpeedStep('Le serveur de ton abonnement'), film = SpeedStep('Un film'), channel = SpeedStep('Une chaîne');
  List<SpeedStep> get all => [net, server, film, channel];
  bool _stop = false;
  void stop() => _stop = true;

  /// Où télécharger pour mesurer internet (remplacé dans les essais).
  static Uri internet = Uri.parse('https://speed.cloudflare.com/__down?bytes=25000000');

  /// Télécharge pendant [secs] secondes au plus et répond le débit en Mb/s et le délai de départ en ms.
  Future<(double, int)> measure(Uri url, {int secs = 6, int max = 60 << 20}) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    final w = Stopwatch()..start();
    try {
      final r = await (await c.getUrl(url)
            ..headers.set('User-Agent', AppState.I.userAgent))
          .close()
          .timeout(const Duration(seconds: 12));
      if (r.statusCode >= 400) throw HttpException('réponse ${r.statusCode}');
      int? first;
      var bytes = 0;
      final run = Stopwatch();
      await for (final b in r.timeout(const Duration(seconds: 8))) {
        first ??= w.elapsedMilliseconds;
        run.start();
        bytes += b.length;
        if (_stop || run.elapsedMilliseconds > secs * 1000 || bytes > max) break;
      }
      if (bytes == 0) throw const HttpException('rien reçu');
      final ms = run.elapsedMilliseconds.clamp(1, 1 << 30);
      return (bytes * 8 / 1000 / ms, first ?? w.elapsedMilliseconds);
    } finally {
      c.close(force: true);
    }
  }

  static String can(double mbps) => mbps >= 25 ? 'assez pour la 4K' : mbps >= 8 ? 'assez pour la Full HD' : mbps >= 4 ? 'assez pour la HD, pas plus' : 'trop lent pour une image nette';

  Future<void> run(void Function() changed) async {
    final s = AppState.I, api = s.api;
    if (api == null) return; // compte fermé entre-temps
    Future<void> step(SpeedStep t, Future<void> Function() f) async {
      if (_stop) return;
      t.text = 'Mesure en cours…';
      changed();
      try {
        await f();
      } catch (e) {
        t.ok = false;
        t.text = e is TimeoutException || e is SocketException ? 'Pas de réponse' : 'Échec (${e is HttpException ? e.message : 'erreur'})';
        if (e is! TimeoutException && e is! IOException) ErrorLog.add(e, null, where: 'test de connexion');
      }
      changed();
    }

    await step(net, () async {
      final (mbps, _) = await measure(internet);
      net.value = mbps;
      net.ok = mbps >= 8;
      net.text = '${mbps.round()} Mb/s, ${can(mbps)}';
    });
    await step(server, () async {
      final times = <int>[];
      for (var i = 0; i < 3 && !_stop; i++) {
        final w = Stopwatch()..start();
        await api.authenticate();
        times.add(w.elapsedMilliseconds);
      }
      times.sort();
      server.value = times[times.length ~/ 2].toDouble();
      server.ok = server.value < 1500;
      server.text = 'Répond en ${server.value.round()} ms${server.value < 500 ? ', c’est rapide' : server.value < 1500 ? ', c’est normal' : ', c’est lent'}';
    });
    await step(film, () async {
      final m = s.recentMovieForTest;
      if (m == null) {
        film.text = 'Aucun film à essayer';
        return;
      }
      final (mbps, ms) = await measure(Uri.parse(Launcher.movieItem(m).urls.first), secs: 7);
      film.value = mbps;
      film.ok = mbps >= 8;
      film.text = '${mbps.toStringAsFixed(mbps < 10 ? 1 : 0)} Mb/s, ${can(mbps)} (départ en ${(ms / 1000).toStringAsFixed(1)} s)';
    });
    await step(channel, () async {
      final id = s.recentChannels.where(s.channelById.containsKey).firstOrNull ?? s.channels.firstOrNull?.id;
      final c = s.channelById[id];
      if (c == null) {
        channel.text = 'Aucune chaîne à essayer';
        return;
      }
      final (mbps, ms) = await measure(Uri.parse(api.liveUrls(c.id, preferHls: false).first), secs: 6);
      channel.value = mbps;
      // Un direct n'envoie que ce qu'il faut : c'est le fait que ça arrive sans attendre qui compte
      channel.ok = ms < 6000;
      channel.text = '${c.name} : arrive en ${(ms / 1000).toStringAsFixed(1)} s${ms < 6000 ? ', tout va bien' : ', c’est long'}';
    });
  }

  /// La conclusion en une phrase.
  String get verdict {
    if (net.ok == false && net.value == 0) return server.ok == true ? 'Ta connexion marche (le site de mesure ne répond pas).' : 'Pas d’internet : vérifie ton Wi-Fi ou ta box.';
    if (net.ok == false) return 'C’est ta connexion qui est lente. Rapproche-toi de la box ou branche un câble.';
    if (server.ok == false && server.value == 0) return 'Ta connexion va bien, mais le serveur de ton abonnement ne répond pas.';
    if (film.ok == false && film.value > 0) return 'Ta connexion va bien : c’est le serveur qui envoie lentement en ce moment. Ça se calme souvent hors des heures de pointe.';
    if (film.ok == false && channel.ok == false) return 'Ta connexion va bien, mais le serveur refuse les vidéos en ce moment. Quelqu’un d’autre regarde peut-être sur ton compte.';
    if (channel.ok == false) return 'Tout va bien sauf cette chaîne : le problème vient d’elle.';
    if (film.ok == false) return 'Tout va bien sauf ce film : il est peut-être abîmé sur le serveur.';
    if (server.ok == false) return 'Ça marche, mais le serveur est lent à répondre.';
    return 'Tout va bien.';
  }
}

class SpeedScreen extends StatefulWidget {
  const SpeedScreen({super.key});
  @override
  State<SpeedScreen> createState() => _SpeedScreenState();
}

class _SpeedScreenState extends State<SpeedScreen> {
  SpeedTest test = SpeedTest();
  bool busy = true;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    test.stop();
    super.dispose();
  }

  Future<void> _run() async {
    final t = SpeedTest();
    setState(() {
      test = t;
      busy = true;
    });
    await t.run(() => mounted && test == t ? setState(() {}) : null);
    if (mounted && test == t) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context), side = wide ? 56.0 : 16.0;
    return Scaffold(
      backgroundColor: C.scaffold,
      appBar: wide ? null : AppBar(backgroundColor: C.scaffold, title: const Text('Test de connexion')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.fromLTRB(side, 14, side, 20),
              children: [
                if (wide) const Text('Test de connexion', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -.6)),
                const SizedBox(height: 14),
                for (final t in test.all)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3.5),
                    child: Container(
                      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: Row(children: [
                        SizedBox(
                          width: 26,
                          child: t.ok != null
                              ? Icon(t.ok! ? Icons.check_circle_rounded : Icons.error_rounded, color: t.ok! ? C.accent2 : C.danger)
                              : t.text.startsWith('Mesure')
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                                  : Icon(Icons.circle_outlined, color: C.muted),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(t.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                            const SizedBox(height: 2),
                            Text(t.text, style: TextStyle(color: C.muted)),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(busy ? 'Ça prend une vingtaine de secondes.' : test.verdict, style: TextStyle(fontSize: 17, height: 1.35, fontWeight: busy ? FontWeight.w500 : FontWeight.w800, color: busy ? C.muted : null)),
                const SizedBox(height: 18),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  PillButton(label: busy ? 'Arrêter' : 'Fermer', icon: Icons.close_rounded, primary: true, autofocus: true, onTap: () => Navigator.of(context).pop()),
                  if (!busy) PillButton(label: 'Recommencer', icon: Icons.replay_rounded, onTap: _run),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
