# Essais sur tel

| Essai | Résultat | Détail |
|---|---|---|
| L'appli s'ouvre et affiche l'accueil | réussi | accueil en 12 s (simulateur, version de test) |
| Film 4K HEVC 10 bits | réussi | image 3840 px |
| Fichier sans vidéo : l'appli le dit | réussi |  |
| Image indéchiffrable : autres décodages essayés, puis message, jamais l'autre lecteur | réussi |  |
| Fin d'un épisode très court : la saison 2 s'enchaîne | réussi | S2 · É1  Partie 1 |
| Chaîne en direct, zapping, puis coupure du serveur | réussi |  |
| Guide TV en grille, matchs du jour, rappel qui s'affiche pendant un film | réussi |  |
| Mes équipes : on en choisit, leurs matchs passent en premier, puis sur l'accueil | **raté** | jamais arrivé en 90 s : la ligne de l'accueil ; écran ["Je s'appelle Groot", 'Série  ·  2007  ·  Animation', '\U000f00a0', 'Voir', '\uf815', 'Infos', 'Continuer à regarder', '\U000f0258', 'Gérer', '\U000f00a0', 'Essai film normal', 'Reste 24:36'] |
| Une chaîne morte : son autre version prend le relais toute seule | réussi |  |
| Test de connexion | réussi | 20 Mb/s, assez pour la Full HD · Répond en 39 ms, c’est rapide · 19 Mb/s, assez pour la Full HD (départ en 0.5 s) |
| Deux chaînes côte à côte : les deux images, le son suit la sélection, plein écran | réussi |  |
| Serveur en panne au lancement d'un film : le message, « Réessayer » sélectionné, et ça repart avec OK | réussi | réessayer[Réessayer] |
| Serveur à une seule connexion : la reprise marche | réussi | repris à 909 s |
| Touche accueil pendant un film, puis retour dans l'appli | réussi |  |
| Ouverture pendant une panne : pas de blocage, puis tout revient | réussi | pendant la panne : ['Le dernier étage', 'Film  ·  ★ 9.2', '\U000f00a0', 'Lecture', '\uf815', 'Infos'] |
| Téléphone tourné dans tous les sens | réussi |  |
| Un film malmené longtemps : pauses, sauts, langue, sorties et reprises ; ni plantage, ni mémoire qui gonfle | réussi | 7 tours, mémoire 416 → 471 Mo |
| Toutes les pages de la V2, vues comme à la télé ou au téléphone | réussi |  |
| Touches au hasard dans toute l'appli | réussi | 450 touches, 127 textes différents vus |
| Intro Bibliothèque : la vidéo, le plan dessiné avec les affiches (13 à 16,6 s), puis la vidéo. | réussi |  |
| Intro Pellicule : la vidéo entière, puis l'appli | réussi |  |
| Intro du Nouvel An : le film entier, puis l'appli | réussi |  |
| Choix du profil : une grande image derrière, dès le démarrage à froid | réussi |  |

## Erreurs notées par l'appli

- (4k) [2026-12-29 11:44:38] (info) Aperçu : première image en 2248 ms (3840 x 2160)
- (secours) [2026-12-29 11:49:34] (lecteur) « FR: Télé Une FHD » ne répond pas, « FR: Télé Une HD » prend le relais
- (debit) [2026-12-29 11:49:51] (info) Fluidité : 100 % des images en retard sur 240 · calcul 3.9 ms (95 % sous 66.0) · dessin 55.2 ms (95 % sous 271.7) → animations légères activées
- (endurance) [2026-12-29 11:53:34] (info) Aperçu : première image en 1447 ms (1280 x 720)
- (singe) [2026-12-29 12:08:28] (info) Fluidité : 98 % des images en retard sur 240 · calcul 4.4 ms (95 % sous 93.3) · dessin 62.3 ms (95 % sous 156.3) (animations légères)
- (singe) [2026-12-29 12:05:32] (info) Aperçu : première image en 1773 ms (1280 x 720)
- (singe) [2026-12-29 12:02:38] (info) Aperçu : première image en 1605 ms (1280 x 720)
- (singe) [2026-12-29 12:02:09] (info) Fluidité : 98 % des images en retard sur 240 · calcul 4.1 ms (95 % sous 51.1) · dessin 51.6 ms (95 % sous 93.3) (animations légères)
