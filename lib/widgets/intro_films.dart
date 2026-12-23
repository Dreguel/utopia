import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/app_state.dart';
import '../core/errors.dart';
import 'common.dart' show NetImage;

/// Intro « Mes films » : un mur d'affiches du catalogue défile de tout près, la caméra recule d'un
/// grand coup, et les affiches qui restent allumées écrivent UTOPIA.
/// Les affiches sont rassemblées d'avance dans une seule image (planche), gardée sur l'appareil :
/// au lancement il n'y a rien à télécharger, et tout le mur se dessine en un seul appel.
class FilmWall {
  final ui.Image sheet;
  FilmWall(this.sheet);

  static const length = 4.2, exit = 3.72;
  static const cols = 8, rows = 5, count = cols * rows, w = 160, h = 240;

  void dispose() => sheet.dispose();

  static Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/intro_films.png');

  static Future<FilmWall?> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return null;
      return FilmWall(await _decode(await f.readAsBytes()));
    } catch (_) {
      return null; // l'intro habituelle prend le relais
    }
  }

  static Future<ui.Image> _decode(Uint8List b, {bool poster = false}) async {
    final codec = await ui.instantiateImageCodec(b, targetWidth: poster ? w : null, targetHeight: poster ? h : null);
    final img = (await codec.getNextFrame()).image;
    codec.dispose();
    return img;
  }

  static bool _busy = false;

  /// Prépare (ou renouvelle au bout d'une semaine) la planche avec les films bien notés et récents.
  /// Vrai si une planche est prête.
  static Future<bool> prepare({bool force = false}) async {
    if (_busy) return false;
    _busy = true;
    final got = <ui.Image>[];
    try {
      final f = await _file();
      if (!force && await f.exists() && DateTime.now().difference(await f.lastModified()).inDays < 7) return true;
      final seen = <String>{};
      final all = AppState.I.movies.where((m) => m.poster.startsWith('http') && seen.add(m.poster)).toList()
        ..sort((a, b) => b.added.compareTo(a.added));
      final good = all.where((m) => m.rating >= 6.5 && m.rating < 10).take(240).toList()..shuffle();
      final pool = [...good, ...all.take(120)];
      for (var i = 0; i < pool.length && i < 140 && got.length < count; i += 6) {
        final part = await Future.wait(pool.skip(i).take(6).map((m) async {
          try {
            final r = await http.get(Uri.parse(NetImage.hiRes(m.poster, w))).timeout(const Duration(seconds: 8));
            return r.statusCode == 200 ? await _decode(r.bodyBytes, poster: true) : null;
          } catch (_) {
            return null;
          }
        }));
        got.addAll(part.whereType<ui.Image>());
      }
      if (got.length < 12) return await f.exists();
      final img = await compose(got);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsBytes(png!.buffer.asUint8List(), flush: true);
      await tmp.rename(f.path);
      return true;
    } catch (e, s) {
      ErrorLog.add(e, s, where: 'intro films');
      return false;
    } finally {
      for (final i in got) {
        i.dispose();
      }
      _busy = false;
    }
  }

  static Future<ui.Image> compose(List<ui.Image> posters) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    for (var i = 0; i < count; i++) {
      final p = posters[i % posters.length];
      c.drawImageRect(p, Offset.zero & Size(p.width.toDouble(), p.height.toDouble()),
          Rect.fromLTWH((i % cols) * w.toDouble(), (i ~/ cols) * h.toDouble(), w.toDouble(), h.toDouble()), Paint()..filterQuality = FilterQuality.medium);
    }
    final pic = rec.endRecording();
    return pic.toImage(cols * w, rows * h).whenComplete(pic.dispose);
  }
}

class FilmWallPainter extends CustomPainter {
  final Animation<double> clock;
  final FilmWall wall;
  FilmWallPainter(this.clock, this.wall) : super(repaint: clock);

  static const bg = Color(0xFF08080E), warm = Color(0xFFF3E9FF);
  static const brand = [Color(0xFF5BA0E0), Color(0xFF8B5CF6), Color(0xFFC056D0)];
  static const hit = 2.35;

  // UTOPIA en affiches : traits de deux affiches de large, une colonne vide entre les lettres
  static const _word = [
    '##...##.######..#####..######..##..#####.',
    '##...##...##...##...##.##...##.##.##...##',
    '##...##...##...##...##.##...##.##.##...##',
    '##...##...##...##...##.##...##.##.##...##',
    '##...##...##...##...##.######..##.#######',
    '##...##...##...##...##.##......##.##...##',
    '#######...##...##...##.##......##.##...##',
    '.#####....##....#####..##......##.##...##',
  ];

  static double _seg(double t, double a, double b, [Curve c = Curves.easeOutCubic]) => c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value * FilmWall.length, x = t - hit;
    final out = _seg(t, FilmWall.exit, FilmWall.length, Curves.easeInCubic), k = 1 - out;
    canvas.drawRect(Offset.zero & size, Paint()..color = bg.withValues(alpha: k));

    final nw = _word.first.length, nh = _word.length;
    final cw = size.width * (size.width > size.height ? 0.80 : 0.92) / nw, ch = cw * 1.5; // une case, mur vu en entier
    // Caméra : de tout près (une affiche ≈ un tiers de l'écran), puis le grand recul
    final near = math.max(size.shortestSide * 0.62 / ch, 4.0);
    final back = _seg(t, 1.45, hit + 0.05, Curves.easeInOutCubic);
    final close = near * (1 - 0.16 * _seg(t, 0, 1.5, Curves.easeInOutSine));
    final kick = x >= 0 ? 0.035 * math.exp(-x / 0.12) * math.cos(x * 24) : 0.0;
    final scale = math.exp(math.log(close) * (1 - back)) * (1 + kick) * (1 + 0.55 * out);
    // Elle file le long du mur, de plus en plus vite, et s'arrête au centre
    final run = Curves.easeInOutSine.transform((t / 2.2).clamp(0.0, 1.0));
    final cam = Offset(-11.0 * (1 - run) * cw, 1.7 * (1 - run) * ch);

    final dim = _seg(t, 1.75, hit, Curves.easeInOut); // le reste du mur s'éteint
    final light = x >= 0 ? math.exp(-x / 0.22) : 0.0;
    final left = -nw / 2, top = -nh / 2;
    // Cases visibles seulement
    final hw = size.width / 2 / scale / cw, hh = size.height / 2 / scale / ch;
    final c0 = (cam.dx / cw - hw - left).floor() - 1, c1 = (cam.dx / cw + hw - left).ceil() + 1;
    final r0 = (cam.dy / ch - hh - top).floor() - 1, r1 = (cam.dy / ch + hh - top).ceil() + 1;
    // Une ligne sur deux glisse dans l'autre sens au début
    final slide = 2.4 * (1 - _seg(t, 0, 2.15, Curves.easeInOutCubic));

    final n = (c1 - c0 + 6) * (r1 - r0 + 1);
    final xf = Float32List(n * 4), src = Float32List(n * 4), col = Int32List(n);
    var j = 0;
    final lit = Path();
    final s = cw * 0.94 / FilmWall.w; // petit espace entre les affiches
    for (var r = r0; r <= r1; r++) {
      final off = r.isEven ? slide : -slide;
      for (var c = c0 - 3; c < c1 + 3 && j < n; c++) {
        final on = r >= 0 && r < nh && c >= 0 && c < nw && _word[r][c] == '#';
        final px = (left + c + off) * cw, py = (top + r) * ch;
        final i = ((c * 7 + r * 11) % FilmWall.count + FilmWall.count) % FilmWall.count;
        xf[j * 4] = s;
        xf[j * 4 + 2] = px + cw * 0.03;
        xf[j * 4 + 3] = py + cw * 0.03;
        final sx = (i % FilmWall.cols) * FilmWall.w.toDouble(), sy = (i ~/ FilmWall.cols) * FilmWall.h.toDouble();
        src[j * 4] = sx + 1;
        src[j * 4 + 1] = sy + 1;
        src[j * 4 + 2] = sx + FilmWall.w - 1;
        src[j * 4 + 3] = sy + FilmWall.h - 1;
        final v = on ? 1.0 : 1 - 0.86 * dim;
        col[j] = Color.fromRGBO((255 * v).round(), (255 * v).round(), (255 * v).round(), k).toARGB32();
        if (on) lit.addRect(Rect.fromLTWH(px + cw * 0.03, py + cw * 0.03, cw * 0.94, ch * 0.94));
        j++;
      }
    }

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-cam.dx, -cam.dy);
    canvas.drawRawAtlas(wall.sheet, Float32List.sublistView(xf, 0, j * 4), Float32List.sublistView(src, 0, j * 4),
        Int32List.sublistView(col, 0, j), BlendMode.modulate, null, Paint()..filterQuality = FilterQuality.low);
    if (x > -0.25) {
      // Le mot s'allume : éclair blanc, puis les couleurs d'UTOPIA par-dessus les affiches
      final a = _seg(t, hit - 0.25, hit + 0.02, Curves.easeInCubic);
      final word = Rect.fromLTWH(left * cw, top * ch, nw * cw, nh * ch);
      canvas.drawPath(
          lit,
          Paint()
            ..shader = LinearGradient(colors: [
              for (final c in brand) Color.lerp(c, warm, 0.12 + 0.88 * light)!.withValues(alpha: a * (0.62 + 0.34 * light) * k),
            ]).createShader(word));
      final sweep = -0.2 + 1.4 * _seg(t, hit + 0.45, hit + 1.15, Curves.easeInOutSine);
      if (sweep > -0.2 && sweep < 1.2) {
        canvas.drawPath(
            lit,
            Paint()
              ..shader = LinearGradient(begin: const Alignment(-1, -0.4), end: const Alignment(1, 0.4), colors: [
                const Color(0x00FFFFFF),
                Colors.white.withValues(alpha: 0.75 * k),
                const Color(0x00FFFFFF),
              ], stops: [
                (sweep - 0.1).clamp(0.0, 1.0),
                sweep.clamp(0.0, 1.0),
                (sweep + 0.1).clamp(0.0, 1.0),
              ]).createShader(word));
      }
    }
    canvas.restore();

    final dark = 1 - _seg(t, 0, 0.25); // ouverture au noir
    final flash = x >= 0 ? 0.35 * math.exp(-x / 0.07) : 0.0;
    if (dark > 0) canvas.drawRect(Offset.zero & size, Paint()..color = bg.withValues(alpha: dark));
    if (flash > 0.01) canvas.drawRect(Offset.zero & size, Paint()..color = warm.withValues(alpha: flash * k));
  }

  @override
  bool shouldRepaint(FilmWallPainter o) => o.wall != wall;
}
