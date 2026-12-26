# Essais sur tel

| Essai | Résultat | Détail |
|---|---|---|
| L'appli s'ouvre et affiche l'accueil | réussi | accueil en 9 s (simulateur, version de test) |
| Un film se lance, avance rapide, et reprend au bon endroit | réussi | quitté à 616 s, repris à 617 s |
| Lecteur à la télécommande : pause, avance, options, retour | réussi | sans objet sur téléphone |
| Ce que coûte la neige, à l'accueil puis en naviguant : sans (0), avec (1) | réussi | repos0 images=5 calcul=7.5 dessin=82.2 occupe=5% / navigue0 images=18 calcul=1.2 dessin=51.9 occupe=12% / repos1 images=63 calcul=0.7 dessin=54.7 occupe=38% / navigue1 images=75 calcul=0.8 dessin=60.9 occupe=50% / repos0 images=3 calcul=6.2 dessin=41.9 occupe=2% / navigue0 images=19 calcul=2.5 dessi |
| Changer le format de l'image à la télécommande : la sélection reste, et le film répond encore | réussi | sans objet sur téléphone |
| Version française choisie, sous-titres désactivés | réussi | audio auto null null, sous-titres 2 Français forcés |
| Groot : sur TV le lecteur natif habillé UTOPIA (commandes, aperçu, panneaux, 4K), sur téléphone le lecteur UTOPIA | réussi | lecteur UTOPIA |
| Film, épisode, Groot et chaîne envoyés par le téléphone : la TV les ouvre au bon endroit et obéit | réussi | la TV seulement |
| Toutes les lignes de l'accueil, dans l'ordre | réussi | Continuer à regarder > Films ajoutés récemment > Séries mises à jour > Action et aventure > Comédies > Séries policières > Thrillers > Séries fantastiques et science-fiction > À voir en famille > Science-fiction et fantastique > Séries comiques > Drames > Séries dramatiques > Horreur |
| Option « vraie 4K » : film 4K dans le lecteur natif, film normal jamais ; coupée ensuite | réussi | sans objet |
| Aperçu en image quand on avance, avec plusieurs connexions puis une seule ; le film repart au bon endroit | réussi | à la télécommande seulement |
| Intros dans Apparence | réussi |  |
| Films normaux : jamais le lecteur natif, même après une fermeture forcée en pleine lecture | réussi |  |
| Film 4K HEVC 10 bits | réussi | image 3840 px |
| Fichier sans vidéo : l'appli le dit | réussi |  |
| Image indéchiffrable : autres décodages essayés, puis message, jamais l'autre lecteur | réussi |  |
| Fin d'un épisode très court : la saison 2 s'enchaîne | réussi | S2 · É1  Partie 1 |
| Chaîne en direct, zapping, puis coupure du serveur | réussi |  |
| Serveur à une seule connexion : la reprise marche | réussi | repris à 909 s |
| Touche accueil pendant un film, puis retour dans l'appli | réussi |  |
| Ouverture pendant une panne : pas de blocage, puis tout revient | réussi | pendant la panne : ['Essai 4K HEVC', 'Film  ·  ★ 4.2', '\U000f00a0', 'Lecture', '\uf815', 'Infos'] |
| Téléphone tourné dans tous les sens | réussi |  |
| Touches au hasard dans toute l'appli | réussi | 200 touches, 46 textes différents vus |
| Intro Bibliothèque : la vidéo, le plan dessiné avec les affiches (13 à 16,6 s), puis la vidéo. | réussi |  |
| Intro Pellicule : la vidéo entière, puis l'appli | réussi |  |
| Choix du profil : une grande image derrière, dès le démarrage à froid | réussi |  |

## Erreurs notées par l'appli

- (neige) [2026-12-26 00:31:59] (info) Fluidité : 100 % des images en retard sur 240 · calcul 0.7 ms (95 % sous 12.0) · dessin 57.4 ms (95 % sous 93.3) → animations légères activées
- (accueil) [2026-12-26 00:34:43] (info) Fluidité : 100 % des images en retard sur 240 · calcul 1.3 ms (95 % sous 42.5) · dessin 46.7 ms (95 % sous 79.5) (animations légères)
- (singe) [2026-12-26 00:41:30] (info) Fluidité : 100 % des images en retard sur 240 · calcul 1.3 ms (95 % sous 48.1) · dessin 51.9 ms (95 % sous 123.3) (animations légères)
