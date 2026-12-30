# Essais sur tv

| Essai | Résultat | Détail |
|---|---|---|
| L'appli s'ouvre et affiche l'accueil | réussi | accueil en 15 s (simulateur, version de test) |
| Fiche d'un film : avis, listes, saga, acteurs, page d'un acteur ; fiche série : « où j'en étais » | réussi | série jamais commencée |
| Ce que coûte la neige, à l'accueil puis en naviguant : sans (0), avec (1) | réussi | repos0 images=0 calcul=- dessin=- occupe=0% / navigue0 images=92 calcul=3.7 dessin=56.4 occupe=50% / repos1 images=67 calcul=0.7 dessin=46.5 occupe=33% / navigue1 images=107 calcul=2.0 dessin=68.2 occupe=73% / repos0 images=0 calcul=- dessin=- occupe=0% / navigue0 images=89 calcul=3.4 dessin=51.4 oc |
| Chaque façon de décoder donne une image, en Full HD et en 4K, et l'appli compte les images perdues | réussi |  |
| Toutes les lignes de l'accueil, dans l'ordre | réussi | Continuer à regarder > Films ajoutés récemment > Séries mises à jour > Action et aventure > Comédies > Séries policières > Thrillers > Séries fantastiques et science-fiction > À voir en famille > Science-fiction et fantastique > Séries comiques > Drames > Séries dramatiques |
| Aperçu en image quand on avance, avec plusieurs connexions puis une seule ; le film repart au bon endroit | réussi |  |
| Intros dans Apparence | réussi |  |
| Chaîne en direct, zapping, puis coupure du serveur | réussi |  |
| Mes équipes : on en choisit, leurs matchs passent en premier, puis sur l'accueil | réussi |  |
| Ouverture pendant une panne : pas de blocage, puis tout revient | réussi | pendant la panne : ['Essai film normal', 'Reste 22:34', 'Reprendre', 'Infos', 'Continuer à regarder', '\U000f0258'] |
| Toutes les pages de la V2, vues comme à la télé ou au téléphone | réussi | [] ; [] ; chaine[Télé Une Météo] ; [TF1] ; [] ; reglage-profil[Mon profil Équipes, bilan de l] |

## Erreurs notées par l'appli

- (neige) [2026-12-30 19:41:43] (info) Fluidité : 100 % des images en retard sur 240 · calcul 0.8 ms (95 % sous 20.7) · dessin 48.5 ms (95 % sous 80.6) → animations légères activées
- (accueil) [2026-12-30 19:45:43] (info) Fluidité : 100 % des images en retard sur 240 · calcul 1.0 ms (95 % sous 69.7) · dessin 50.8 ms (95 % sous 97.0) (animations légères)
- (apercu) [2026-12-30 19:47:34] (info) Aperçu : première image en 833 ms (1280 x 720)
- (apercu) [2026-12-30 19:46:22] (info) Aperçu : première image en 687 ms (1280 x 720)
- (equipes) [2026-12-30 19:48:59] (info) Fluidité : 100 % des images en retard sur 240 · calcul 0.7 ms (95 % sous 33.6) · dessin 36.5 ms (95 % sous 75.3) (animations légères)
- (v2) [2026-12-30 19:51:48] (info) Fluidité : 100 % des images en retard sur 240 · calcul 0.8 ms (95 % sous 9.0) · dessin 42.8 ms (95 % sous 78.4) (animations légères)
