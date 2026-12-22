import 'package:media_kit/media_kit.dart';

const _langNames = <String, String>{
  'fr': 'Français', 'fre': 'Français', 'fra': 'Français', 'fr-ca': 'Français (Canada)', 'fr-fr': 'Français (France)',
  'en': 'Anglais', 'eng': 'Anglais',
  'es': 'Espagnol', 'spa': 'Espagnol',
  'pt': 'Portugais', 'por': 'Portugais',
  'de': 'Allemand', 'ger': 'Allemand', 'deu': 'Allemand',
  'it': 'Italien', 'ita': 'Italien',
  'ar': 'Arabe', 'ara': 'Arabe',
  'ja': 'Japonais', 'jpn': 'Japonais',
  'ko': 'Coréen', 'kor': 'Coréen',
  'zh': 'Chinois', 'chi': 'Chinois', 'zho': 'Chinois',
  'nl': 'Néerlandais', 'dut': 'Néerlandais', 'nld': 'Néerlandais',
  'tr': 'Turc', 'tur': 'Turc',
  'ru': 'Russe', 'rus': 'Russe',
  'pl': 'Polonais', 'pol': 'Polonais',
};

String langName(String? code) {
  if (code == null || code.isEmpty || code == 'und') return '';
  return _langNames[code.toLowerCase()] ?? code.toUpperCase();
}

bool _isFrench(String? code, String title) {
  final c = (code ?? '').toLowerCase();
  if (c.startsWith('fr')) return true;
  return RegExp(r'fran[cç]ais|french|\bvf|\bvq|truefrench', caseSensitive: false).hasMatch(title);
}

final _qcRe = RegExp(
    r'qu[eé]b|\bvfq\b|\bvq\b|\bqc\b|canad|fr[-_ ]?ca\b|\(ca\)|\bcan\b|\bvfc\b',
    caseSensitive: false);
final _frRe = RegExp(
    r'\bvff\b|\bvfi\b|truefrench|france|\(fr\)|fr[-_ ]?fr\b|parisien|\bvf\b|international',
    caseSensitive: false);

/// Variante du français d'une piste : 'qc' (québécois), 'fr' (France) ou null si on ne sait pas.
String? frenchVariant(String? code, String? title) {
  final c = (code ?? '').toLowerCase().replaceAll('_', '-');
  final t = (title ?? '').trim();
  if (!_isFrench(c, t)) return null;
  if (c == 'fr-ca' || c == 'fre-ca' || c == 'fra-ca' || _qcRe.hasMatch(t)) return 'qc';
  if (c == 'fr-fr' || _frRe.hasMatch(t)) return 'fr';
  return null;
}

/// Variante de chaque piste audio. S'il y a deux pistes françaises et qu'une seule est
/// identifiée, l'autre est forcément l'autre variante.
List<String?> frenchVariants(List<AudioTrack> audios) {
  final v = [for (final a in audios) frenchVariant(a.language, a.title)];
  final french = [for (var i = 0; i < audios.length; i++) if (_isFrench(audios[i].language, audios[i].title ?? '')) i];
  if (french.length == 2) {
    final a = v[french[0]], b = v[french[1]];
    if (a != null && b == null) v[french[1]] = a == 'qc' ? 'fr' : 'qc';
    if (b != null && a == null) v[french[0]] = b == 'qc' ? 'fr' : 'qc';
  }
  return v;
}

String audioLabel(AudioTrack t, int i, {String? variant}) {
  final title = (t.title ?? '').trim();
  var lang = langName(t.language);
  final v = variant ?? frenchVariant(t.language, title);
  if (v == 'qc') lang = 'Français (Québec)';
  if (v == 'fr') lang = 'Français (France)';
  if (lang.isEmpty && _isFrench(t.language, title)) lang = 'Français';
  // Le titre n'apporte rien s'il redit la langue ou la variante (VFQ, VFF, French…)
  final redundant = title.isEmpty ||
      title.toLowerCase() == lang.toLowerCase() ||
      (v != null && RegExp(r'^(vf[qfi]?|vq|truefrench|fran[cç]ais|french|qu[eé]b[eé]cois|fr(-ca|-fr)?)$', caseSensitive: false)
          .hasMatch(title));
  if (lang.isNotEmpty && !redundant) return '$lang · $title';
  if (lang.isNotEmpty) return lang;
  if (title.isNotEmpty) return title;
  return 'Piste ${i + 1}';
}

String subtitleLabel(SubtitleTrack t, int i) {
  final lang = langName(t.language);
  final title = (t.title ?? '').trim();
  if (lang.isNotEmpty && title.isNotEmpty && title.toLowerCase() != lang.toLowerCase()) return '$lang · $title';
  if (lang.isNotEmpty) return lang;
  if (title.isNotEmpty) return title;
  return 'Sous-titres ${i + 1}';
}

List<VideoTrack> realVideo(Tracks t) => t.video.where((v) => v.id != 'auto' && v.id != 'no').toList();
List<AudioTrack> realAudio(Tracks t) => t.audio.where((a) => a.id != 'auto' && a.id != 'no').toList();
List<SubtitleTrack> realSubs(Tracks t) => t.subtitle.where((s) => s.id != 'auto' && s.id != 'no').toList();
