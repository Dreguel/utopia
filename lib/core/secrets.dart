/// Retire identifiants et mots de passe IPTV d'un texte (messages d'erreur, journal, photos d'écran) :
/// ils se trouvent dans l'adresse de chaque film et de chaque chaîne.
String sansSecrets(String s) => s
    .replaceAllMapped(_params, (m) => '${m[1]}•••')
    .replaceAllMapped(_chemin, (m) => '${m[1]}/•••/•••/')
    .replaceAllMapped(_compte, (m) => '${m[1]}•••@');

final _params = RegExp(r'''((?:username|password|user|pass|token|api_key)=)[^&\s"'<>,)]*''', caseSensitive: false);
final _chemin = RegExp(r'(https?://[^/\s]+(?:/(?:live|movie|series|timeshift))?)/[^/\s?]+/[^/\s?]+/(?=[\w:.-]*\d)', caseSensitive: false);
final _compte = RegExp(r'(https?://)[^/\s@]+@', caseSensitive: false);
