import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'errors.dart';
import 'models.dart';
import 'tmdb.dart';

/// Une vidéo perso rangée dans le dossier Google Drive partagé.
class MyVideo {
  final String id; // identifiant du fichier Drive
  final String fileName;
  /// Sous-titres trouvés à côté dans le dossier (même nom de fichier) : url, langue, nom.
  List<Map<String, String>> subs = [];
  String title;
  String year;
  String poster;
  String backdrop;
  String plot;

  MyVideo(this.id, this.fileName, {this.title = '', this.year = '', this.poster = '', this.backdrop = '', this.plot = ''});

  String get key => 'drive:$id';
  String get shownTitle => title.isNotEmpty ? title : cleanTitle(stripExt(fileName).replaceAll(RegExp(r'[._]+'), ' '));

  static String stripExt(String n) => n.contains('.') ? n.substring(0, n.lastIndexOf('.')) : n;

  /// Lien de lecture direct (gros fichiers : « confirm=t » saute la page d'avertissement de Google).
  List<String> get urls => [
        driveUrl(id),
        'https://drive.google.com/uc?export=download&id=$id&confirm=t',
      ];

  Map<String, dynamic> metaJson() => {'t': title, 'y': year, 'p': poster, 'b': backdrop, 'o': plot};

  PlayItem toPlayItem() => PlayItem(
        kind: MediaKind.movie,
        key: key,
        title: shownTitle,
        subtitle: year,
        image: poster,
        urls: urls,
        meta: {
          'type': 'drive',
          'fileId': id,
          'title': shownTitle,
          'image': poster,
          'poster': poster,
          'backdrop': backdrop,
          if (subs.isNotEmpty) 'subs': subs,
        },
      );

  static String driveUrl(String id) => 'https://drive.usercontent.google.com/download?id=$id&export=download&confirm=t';
}

/// Langue d'un fichier de sous-titres d'après son nom (Film.fr.srt, Film.VF.srt, Film.english.srt…).
String subLangOf(String name) {
  final n = name.toLowerCase();
  if (RegExp(r'[._ -](fr|fre|fra|vf|vff|vfq|french|fran[cç]ais)([._ -]|$)').hasMatch(n)) return 'fr';
  if (RegExp(r'[._ -](en|eng|english|anglais|vo|vost)([._ -]|$)').hasMatch(n)) return 'en';
  if (RegExp(r'[._ -](pt|por|portuguese|portugu[eê]s)([._ -]|$)').hasMatch(n)) return 'pt';
  if (RegExp(r'[._ -](es|spa|spanish|espa[nñ]ol)([._ -]|$)').hasMatch(n)) return 'es';
  return '';
}

/// « Mes vidéos » : les films de l'utilisateur dans un dossier Google Drive partagé
/// (« Tous les utilisateurs disposant du lien »). Le même dossier sur tous les appareils.
class MyVideos extends ChangeNotifier {
  MyVideos._();
  static final I = MyVideos._();

  static const subExts = {'srt', 'ass', 'ssa', 'vtt', 'sub'};
  static const exts = {'mkv', 'mp4', 'm4v', 'mov', 'avi', 'webm', 'ts', 'm2ts', 'wmv', 'mpg', 'mpeg'};

  /// Dossier « Films » d'André dans Google Drive : connu de tous les appareils d'office.
  static const defaultFolder = '1w25p9QehBEr9gKZL_UhI6aw4xVIpkmyU';

  String folderId = '';
  List<MyVideo> list = [];
  bool loading = false;
  String error = '';
  bool _ready = false;
  final Set<String> _fetching = {};

  bool get configured => folderId.isNotEmpty;

  /// Accepte le lien complet du dossier (ou juste son identifiant).
  static String parseFolder(String input) {
    final s = input.trim();
    final m = RegExp(r'folders/([\w-]{10,})').firstMatch(s) ?? RegExp(r'[?&]id=([\w-]{10,})').firstMatch(s);
    if (m != null) return m.group(1)!;
    return RegExp(r'^[\w-]{10,}$').hasMatch(s) ? s : '';
  }

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    final p = await SharedPreferences.getInstance();
    folderId = p.getString('myVideos.folder') ?? defaultFolder;
    final cached = p.getString('myVideos.list');
    if (cached != null) {
      try {
        list = _fromJson(jsonDecode(cached));
      } catch (_) {}
    }
    notifyListeners();
    if (configured) load();
  }

  Future<void> setFolder(String id) async {
    final p = await SharedPreferences.getInstance();
    folderId = id;
    await p.setString('myVideos.folder', id);
    list = [];
    await p.remove('myVideos.list');
    notifyListeners();
    if (configured) await load();
  }

  List<MyVideo> _fromJson(dynamic j) => [
        for (final e in (j as List))
          MyVideo(asStr(e['id']), asStr(e['f']),
              title: asStr(e['t']), year: asStr(e['y']), poster: asStr(e['p']), backdrop: asStr(e['b']), plot: asStr(e['o']))
            ..subs = [for (final x in (e['s'] as List?) ?? const []) Map<String, String>.from(x as Map)],
      ];

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('myVideos.list', jsonEncode([for (final v in list) {'id': v.id, 'f': v.fileName, 's': v.subs, ...v.metaJson()}]));
  }

  bool _isVideo(String name) {
    final i = name.lastIndexOf('.');
    return i > 0 && exts.contains(name.substring(i + 1).toLowerCase());
  }

  static String _unescape(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .trim();

  /// Liste des fichiers du dossier (page publique de Google Drive, sans compte ni clé).
  Future<void> load() async {
    if (!configured || loading) return;
    loading = true;
    error = '';
    final folder = folderId;
    notifyListeners();
    try {
      final r = await http
          .get(Uri.parse('https://drive.google.com/embeddedfolderview?id=$folderId'),
              headers: {'User-Agent': 'Mozilla/5.0', 'Accept-Language': 'fr-FR'})
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) {
        error = r.statusCode == 404
            ? 'Dossier introuvable : vérifie le lien'
            : 'Dossier inaccessible : partage-le avec « Tous les utilisateurs disposant du lien »';
        return;
      }
      final html = utf8.decode(r.bodyBytes, allowMalformed: true);
      final entry = RegExp(r'id="entry-([\w-]+)"[\s\S]*?class="flip-entry-title">([^<]*)<');
      final old = {for (final v in list) v.id: v};
      final found = <MyVideo>[];
      final subFiles = <(String, String)>[];
      for (final m in entry.allMatches(html)) {
        final id = m.group(1)!, name = _unescape(m.group(2)!);
        final ext = name.contains('.') ? name.substring(name.lastIndexOf('.') + 1).toLowerCase() : '';
        if (subExts.contains(ext)) subFiles.add((id, name));
        if (!_isVideo(name)) continue;
        found.add(old[id] ?? MyVideo(id, name));
      }
      // Sous-titres : un fichier qui commence par le nom de la vidéo (ou le seul film du dossier)
      // (« Film 2.srt » va à « Film 2 », pas à « Film »)
      String? owner(String sub) {
        final n = sub.toLowerCase();
        String? best;
        for (final v in found) {
          final b = MyVideo.stripExt(v.fileName).toLowerCase();
          if (n.startsWith(b) && b.length > (best?.length ?? 0)) best = b;
        }
        return best;
      }

      for (final v in found) {
        final base = MyVideo.stripExt(v.fileName).toLowerCase();
        v.subs = [
          for (final (id, name) in subFiles)
            if (found.length == 1 || owner(name) == base)
              {'url': MyVideo.driveUrl(id), 'lang': subLangOf(name), 'title': MyVideo.stripExt(name)},
        ];
      }
      if (found.isEmpty && !html.contains('flip-entry')) {
        error = html.contains('accounts.google.com')
            ? 'Dossier privé : partage-le avec « Tous les utilisateurs disposant du lien »'
            : '';
      }
      found.sort((a, b) => a.shownTitle.toLowerCase().compareTo(b.shownTitle.toLowerCase()));
      if (folder != folderId) return; // dossier changé entre-temps
      list = found;
      await _save();
      for (final v in list) {
        if (v.poster.isEmpty && v.title.isEmpty) fetchInfo(v);
      }
    } catch (e, st) {
      error = 'Pas de connexion à Google Drive';
      ErrorLog.add(e, st, where: 'mes vidéos');
    } finally {
      loading = false;
      notifyListeners();
      if (folder != folderId) unawaited(load());
    }
  }

  /// Affiche, image et résumé depuis TMDB, d'après le nom du fichier.
  Future<void> fetchInfo(MyVideo v, {String? query}) async {
    if (_fetching.contains(v.id)) return;
    _fetching.add(v.id);
    try {
      final raw = MyVideo.stripExt(v.fileName);
      final year = RegExp(r'\b(19|20)\d{2}\b').firstMatch(raw)?.group(0) ?? '';
      final r = await Tmdb.searchMovie(query ?? raw, query != null ? '' : year);
      if (r != null) {
        v
          ..title = r.title
          ..year = r.year
          ..poster = r.poster
          ..backdrop = r.backdrop
          ..plot = r.plot;
      } else if (query != null) {
        v.title = query;
      }
      await _save();
      notifyListeners();
    } finally {
      _fetching.remove(v.id);
    }
  }

  Future<void> rename(MyVideo v, String newTitle) async {
    final t = newTitle.trim();
    if (t.isEmpty) return;
    v.title = t;
    notifyListeners();
    await fetchInfo(v, query: t);
  }

  MyVideo? byId(String id) => list.where((v) => v.id == id).firstOrNull;
}
