# UTOPIA : travailler vite

Le propriétaire veut ses modifications **vite**. Une petite modification doit être en ligne en 10 minutes environ. Tout passe par `outils/lancer.sh`, directement sur `dev`.

| Taille | Exemple | Ce qu'on fait |
|---|---|---|
| Petite | texte, couleur, taille, position, réglage | `vite`, `suivre`, `publier`. Pas de simulateur. |
| Moyenne | un écran, une navigation, une option | pareil, et `express <1 à 3 essais concernés>` lancé en même temps que `vite` ; regarder les captures une fois |
| Grosse | lecteur, son, synchro, démarrage, refonte | pareil, et `complet` une seule fois, sur la version finale |

- Regrouper toutes les corrections avant de relancer ; ne jamais relancer `complet` pour un détail trouvé après.
- Pas de branche à part ni de deuxième passage de tests : `publier` reprend l'APK de `dev` sans recompiler et refuse si un test a raté.
- Un échec du robot n'est pas forcément un bug : regarder la capture `ECHEC_*.png` avant de toucher au code.
- Un problème rare trouvé en route et sans rapport avec la demande : le noter et le traiter à part, sauf s'il vient de la modification.
- iPhone : l'IPA suit toute seule après la mise en ligne, ne jamais l'attendre.
- Jamais de clé ni de mot de passe dans ce dépôt public.

## Tester sur place (à préférer dès que le réseau le permet)

Si `storage.googleapis.com` et `pub.dev` répondent : installer Flutter (même version que la CI, 3.50.4 stable) dans `~/flutter`, `flutter pub get`, `bash outils/moteur.sh`, puis avant tout envoi :
`flutter analyze --no-fatal-infos --no-fatal-warnings lib checks` et `flutter test checks/screens_test.dart --plain-name "<écran modifié>"`. Captures : `flutter test shots/ --update-goldens` (dossier `shots/out`). L'APK reste fabriqué par GitHub (clé de signature).

## Ce que le propriétaire a décidé

- Répondre en français simple et court, il lit sur son téléphone. Prévenir par notification quand une mise à jour est installable.
- Android (TV, Fire TV, téléphones) d'abord ; iPhone seulement quand il le demande.
- Un seul APK pour tous les appareils : il ne veut pas qu'on le sépare en deux.
- Chaînes en FHD par défaut (puis HD, 4K, SD) ; ↓ sur une chaîne montre les qualités. Menu à gauche comme Netflix (icônes toujours visibles, ← tout à gauche l'ouvre, → le ferme) ; les genres, thèmes et familles sont des bulles AU-DESSUS du contenu, pas sur le côté ; affiches en grand (`posterWidth` partout, ne pas réduire). Téléchargements hors connexion sur téléphone/tablette (`lib/core/downloads.dart`) : un à la fois, en pause pendant une lecture en ligne.
- Lecteur natif seulement pour Groot, sur TV. Pas d'option « vraie 4K ».
- Intro Éclipse par défaut ; les nouvelles jamais par défaut, sauf Noël (24-25/12) et Nouvel An (31/12-1/1).
- « Mes vidéos » pas sur l'accueil. « Tu regardes toujours ? » jamais pour les films.
- V1 gardée sous l'étiquette `v1-derniere`. Pas de logos de marques ni de vraies affiches dans le dépôt.
- Supabase : seulement le coin `utopia` ; ne pas toucher au reste.

## Version TV VIDAA (web, `main/docs/tele/`)
Page servie par GitHub Pages (dreguel.github.io/utopia/tele), connexion du téléphone par `docs/lier/`. Chromium 111, JS sans outil de construction. Modifier sur `main` (worktree, `[skip ci]`), puis monter le `?v=` partout dans `tele/index.html` : les TV se rechargent seules.
- `donnees.js` catalogue et reprises (même forme que `AppState.progress`), `synchro.js` même salle que `sync.dart` (on fusionne, on ne crée ni n'efface jamais une salle), `langues.js` pistes, `lecteur.js`, `appli.js`. Si `sync.dart` ou `room.dart` change, changer aussi `synchro.js`.
- Priorités d'André : langues et sous-titres, puis fluidité ; intros, apparence et extras retirés si ça allège. Pas d'événement du 31 décembre.
- Comptes rendus techniques de la TV : salles `d1a6…` en clair dans `utopia.salles` (effacées après 6 h), jamais de titre ni de compte.
- Essai local : `outils/essai_tele.py` (avec `serveur.py` et un `http.server` sur `docs`).
- La TV est très faible : jamais de défilement du navigateur, de masque CSS, d'ombre ni d'agrandissement ; on déplace des calques (`defX`/`defY`). Comparer le coût par touche avec une trace avant de publier, et tester avec des titres très longs.
- Génériques : fonction Supabase `utopia-generique` (relais TheIntroDB, source déployée seulement), sinon appris quand on saute l'intro à la main (`intro.<série>`). Listes préparées dans `D.memo` (vidées par `prend`).
