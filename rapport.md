# Essais sur tv

| Essai | Résultat | Détail |
|---|---|---|
| L'appli s'ouvre et affiche l'accueil | réussi | accueil en 17 s (simulateur, version de test) |
| Thèmes de fête à l'accueil et leurs intros | réussi |  |
| Toutes les lignes de l'accueil, dans l'ordre | réussi | Films ajoutés récemment > Séries mises à jour > Action et aventure > Comédies > Séries policières > Thrillers > Séries fantastiques et science-fiction > À voir en famille > Science-fiction et fantastique > Séries comiques > Drames > Séries dramatiques > Horreur |
| Aperçu en image quand on avance, avec plusieurs connexions puis une seule ; le film repart au bon endroit | réussi |  |
| Aperçu dans les conditions d'un vrai serveur IPTV : redirection, lenteur, débit limité, MKV puis 4K | réussi | mkv 151 s, mp4 318 s, 4k 160 s ; (info) Aperçu : première image en 2960 ms (1280 x 720) / (info) Aperçu : première image en 1543 ms (1280 x 720) / (info) Aperçu : première image en 2219 ms (1280 x 720) |
| Intros dans Apparence | réussi |  |
| Image indéchiffrable : autres décodages essayés, puis message, jamais l'autre lecteur | réussi |  |
| Fin d'un épisode très court : la saison 2 s'enchaîne | réussi | S2 · É1  Partie 1 |
| Chaîne en direct, zapping, puis coupure du serveur | réussi |  |
| Guide TV en grille, matchs du jour, rappel qui s'affiche pendant un film | réussi |  |
| Mes équipes : on en choisit, leurs matchs passent en premier, puis sur l'accueil | réussi |  |
| Une chaîne morte : son autre version prend le relais toute seule | réussi |  |
| Serveur en panne au lancement d'un film : le message, « Réessayer » sélectionné, et ça repart avec OK | réussi | réessayer[Réessayer] |
| Liste des chaînes ouverte pendant le direct : la chaîne en cours est sélectionnée, on en change | réussi | Chaîne 4 > Chaîne 5 |
| Serveur à une seule connexion : la reprise marche | réussi | repris à 909 s |
| Touche accueil pendant un film, puis retour dans l'appli | réussi |  |
| Ouverture pendant une panne : pas de blocage, puis tout revient | réussi | pendant la panne : ['Essai film normal', 'Reste 09:51', 'Reprendre', 'Infos', 'Continuer à regarder', '\U000f0258'] |
| Touches au hasard dans toute l'appli | réussi | 400 touches, 138 textes différents vus |
| Choix du profil : une grande image derrière, dès le démarrage à froid | réussi |  |

## Erreurs notées par l'appli

- (themes) [2026-12-29 13:35:57] (info) Fluidité : 100 % des images en retard sur 240 · calcul 0.8 ms (95 % sous 6.5) · dessin 41.7 ms (95 % sous 67.4) → animations légères activées
- (apercu) [2026-12-29 13:39:16] (info) Aperçu : première image en 1543 ms (1280 x 720)
- (apercu) [2026-12-29 13:37:55] (info) Aperçu : première image en 2219 ms (1280 x 720)
- (apercu_reel) [2026-12-29 13:40:32] (info) Aperçu : première image en 2960 ms (1280 x 720)
- (secours) [2026-12-29 13:48:44] (lecteur) « FR: Télé Une FHD » ne répond pas, « FR: Télé Une HD » prend le relais
- (singe) [2026-12-29 13:52:06] (info) Aperçu : première image en 1701 ms (1280 x 720)
