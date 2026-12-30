# Essais sur tv

| Essai | Résultat | Détail |
|---|---|---|
| L'appli s'ouvre et affiche l'accueil | réussi | accueil en 12 s (simulateur, version de test) |
| Lecteur à la télécommande : pause, avance, options, retour | réussi | sélection sur « Audio & sous-titres » |
| Minuterie : l'avertissement, on repousse, puis elle coupe vraiment | réussi |  |
| Groot : sur TV le lecteur natif habillé UTOPIA (commandes, aperçu, panneaux, 4K), sur téléphone le lecteur UTOPIA | réussi | position gardée : 135 s |
| Film, épisode, Groot et chaîne envoyés par le téléphone : la TV les ouvre au bon endroit et obéit | réussi | TV « sdk_gphone_x86_64 » |
| Le téléphone pilote toute l'appli : flèches, OK, clavier, retour, son ; et le lecteur de Groot | réussi |  |
| Temps d'écran d'un enfant : au bout d'une minute, le film s'arrête | réussi |  |
| Image indéchiffrable : autres décodages essayés, puis message, jamais l'autre lecteur | réussi |  |
| Serveur à une seule connexion : la reprise marche | réussi | repris à 909 s |
| Intro Bibliothèque : la vidéo, le plan dessiné avec les affiches (13 à 16,6 s), puis la vidéo. | réussi |  |

## Erreurs notées par l'appli

- (telecommande) [2026-12-30 19:37:35] (info) Aperçu : première image en 915 ms (1280 x 720)
- (intro) [2026-12-30 19:41:37] (info) Fluidité : 93 % des images en retard sur 240 · calcul 0.8 ms (95 % sous 19.5) · dessin 30.2 ms (95 % sous 73.7) → animations légères activées
