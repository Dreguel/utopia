# Essais sur tv

| Essai | Résultat | Détail |
|---|---|---|
| L'appli s'ouvre et affiche l'accueil | réussi | accueil en 15 s (simulateur, version de test) |
| Un film se lance, avance rapide, et reprend au bon endroit | réussi | quitté à 617 s, repris à 617 s |
| Lecteur à la télécommande : pause, avance, options, retour | réussi | sélection sur « Audio & sous-titres » |
| Groot : sur TV le lecteur natif habillé UTOPIA (commandes, aperçu, panneaux, 4K), sur téléphone le lecteur UTOPIA | réussi | position gardée : 142 s |
| Synchro : créer un code (vrai serveur), l'écran relié, puis tout effacer | réussi |  |
| Fin d'un épisode très court : la saison 2 s'enchaîne | réussi | S2 · É1  Partie 1 |
| Une chaîne morte : son autre version prend le relais toute seule | réussi |  |
| Test de connexion | réussi | 28 Mb/s, assez pour la 4K · Répond en 48 ms, c’est rapide · 26 Mb/s, assez pour la 4K (départ en 0.5 s) |
| Deux chaînes ouvertes puis fermées, encore et encore, puis un film aussitôt : le son ne plante jamais | réussi | 14 tours |
| Deux OK rapprochés pendant qu'un film s'ouvre : un seul lecteur, et Retour ne plante pas | réussi |  |
| Toutes les pages de la V2, vues comme à la télé ou au téléphone | réussi | [] ; [] ; chaine[Télé Une] ; [TF1] ; [] ; reglage-profil[Mon profil Équipes, bilan de l] |

## Erreurs notées par l'appli

- (film) [2026-12-29 14:25:11] (info) Aperçu : première image en 1326 ms (1280 x 720)
- (episodes) [2026-12-29 14:28:23] (info) Fluidité : 98 % des images en retard sur 240 · calcul 1.6 ms (95 % sous 38.2) · dessin 36.9 ms (95 % sous 65.5) → animations légères activées
- (secours) [2026-12-29 14:28:30] (lecteur) « FR: Télé Une FHD » ne répond pas, « FR: Télé Une HD » prend le relais
- (double_ok) [2026-12-29 14:34:03] (info) Aperçu : première image en 2045 ms (1280 x 720)
- (double_ok) [2026-12-29 14:33:00] (info) Aperçu : première image en 1788 ms (1280 x 720)
