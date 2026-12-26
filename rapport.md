# Essais sur tv

| Essai | Résultat | Détail |
|---|---|---|
| L'appli s'ouvre et affiche l'accueil | réussi | accueil en 14 s (simulateur, version de test) |
| Un film se lance, avance rapide, et reprend au bon endroit | réussi | quitté à 616 s, repris à 617 s |
| Lecteur à la télécommande : pause, avance, options, retour | réussi | sélection sur « Audio & sous-titres » |
| Groot : sur TV le lecteur natif habillé UTOPIA (commandes, aperçu, panneaux, 4K), sur téléphone le lecteur UTOPIA | réussi | position gardée : 143 s |
| Aperçu en image quand on avance, avec plusieurs connexions puis une seule ; le film repart au bon endroit | réussi |  |
| Aperçu dans les conditions d'un vrai serveur IPTV : redirection, lenteur, débit limité, MKV puis 4K | réussi | mkv 147 s, mp4 985 s, 4k 148 s ; (info) Aperçu : première image en 3308 ms (1280 x 720) / (info) Aperçu : première image en 1536 ms (1280 x 720) / (info) Aperçu : première image en 1732 ms (1280 x 720) |
| Films normaux : jamais le lecteur natif, même après une fermeture forcée en pleine lecture | réussi |  |
| Film 4K HEVC 10 bits | réussi | image 3840 px |
| Fin d'un épisode très court : la saison 2 s'enchaîne | réussi | S2 · É1  Partie 1 |
| Serveur à une seule connexion : la reprise marche | réussi | repris à 1025 s |

## Erreurs notées par l'appli

- (film) [2026-12-26 10:21:40] (info) Aperçu : première image en 1732 ms (1280 x 720)
- (apercu) [2026-12-26 10:25:36] (info) Aperçu : première image en 1536 ms (1280 x 720)
- (apercu_reel) [2026-12-26 10:26:49] (info) Aperçu : première image en 3308 ms (1280 x 720)
- (lecteur_habituel) [2026-12-26 10:32:10] (info) Aperçu : première image en 1302 ms (1280 x 720)
- (4k) [2026-12-26 10:33:23] (info) Aperçu : première image en 4759 ms (3840 x 2160)
