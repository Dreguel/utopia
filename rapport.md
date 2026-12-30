# Essais sur tel

| Essai | Résultat | Détail |
|---|---|---|
| L'appli s'ouvre et affiche l'accueil | réussi | accueil en 14 s (simulateur, version de test) |
| Fiche d'un film : avis, listes, saga, acteurs, page d'un acteur ; fiche série : « où j'en étais » | réussi | série jamais commencée |
| Ce que coûte la neige, à l'accueil puis en naviguant : sans (0), avec (1) | réussi | repos0 images=4 calcul=24.6 dessin=126.1 occupe=6% / navigue0 images=15 calcul=2.9 dessin=70.9 occupe=14% / repos1 images=64 calcul=0.7 dessin=88.4 occupe=61% / navigue1 images=69 calcul=0.8 dessin=120.0 occupe=83% / repos0 images=6 calcul=7.0 dessin=68.2 occupe=6% / navigue0 images=15 calcul=3.5 de |
| Chaque façon de décoder donne une image, en Full HD et en 4K, et l'appli compte les images perdues | réussi |  |
| Toutes les lignes de l'accueil, dans l'ordre | réussi | Continuer à regarder > Films ajoutés récemment > Séries mises à jour > Action et aventure > Comédies > Séries policières > Thrillers > Séries fantastiques et science-fiction > À voir en famille > Science-fiction et fantastique > Séries comiques > Drames > Séries dramatiques > Horreur |
| Aperçu en image quand on avance, avec plusieurs connexions puis une seule ; le film repart au bon endroit | réussi | à la télécommande seulement |
| Intros dans Apparence | réussi |  |
| Chaîne en direct, zapping, puis coupure du serveur | réussi |  |
| Mes équipes : on en choisit, leurs matchs passent en premier, puis sur l'accueil | réussi |  |
| Ouverture pendant une panne : pas de blocage, puis tout revient | réussi | pendant la panne : ['Nébula', 'Film  ·  ★ 6.8', '\U000f00a0', 'Lecture', '\uf815', 'Infos'] |
| Toutes les pages de la V2, vues comme à la télé ou au téléphone | réussi |  |

## Erreurs notées par l'appli

- (neige) [2026-12-30 19:42:49] (info) Fluidité : 100 % des images en retard sur 240 · calcul 0.7 ms (95 % sous 18.1) · dessin 104.4 ms (95 % sous 155.0) → animations légères activées
- (accueil) [2026-12-30 19:46:43] (info) Fluidité : 100 % des images en retard sur 240 · calcul 1.5 ms (95 % sous 46.9) · dessin 65.1 ms (95 % sous 101.5) (animations légères)
- (v2) [2026-12-30 19:49:28] (info) Fluidité : 100 % des images en retard sur 240 · calcul 0.9 ms (95 % sous 34.5) · dessin 36.2 ms (95 % sous 88.1) (animations légères)
