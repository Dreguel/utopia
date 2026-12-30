# Essais sur tv

| Essai | Résultat | Détail |
|---|---|---|
| L'appli s'ouvre et affiche l'accueil | réussi | accueil en 15 s (simulateur, version de test) |
| Un film se lance, avance rapide, et reprend au bon endroit | réussi | quitté à 617 s, repris à 617 s |
| Surprends-moi : un titre sort, un autre au second tirage | réussi |  |
| Changer le format de l'image à la télécommande : la sélection reste, et le film répond encore | réussi |  |
| On regarde quoi ? : la partie se lance (vrai serveur de synchro) | réussi |  |
| Films normaux : jamais le lecteur natif, même après une fermeture forcée en pleine lecture | réussi |  |
| Une chaîne morte : son autre version prend le relais toute seule | réussi |  |
| Deux chaînes ouvertes puis fermées, encore et encore, puis un film aussitôt : le son ne plante jamais | réussi | 14 tours |
| Deux OK rapprochés pendant qu'un film s'ouvre : un seul lecteur, et Retour ne plante pas | réussi |  |
| Serveur en panne au lancement d'un film : le message, « Réessayer » sélectionné, et ça repart avec OK | réussi | réessayer[Réessayer] |
| Téléphone tourné dans tous les sens | réussi | sans objet sur TV |

## Erreurs notées par l'appli

- (format) [2026-12-30 19:40:49] (info) Aperçu : première image en 775 ms (1280 x 720)
- (secours) [2026-12-30 19:43:31] (lecteur) « FR: Télé Une FHD » ne répond pas, « FR: Télé Une HD » prend le relais
- (double_ok) [2026-12-30 19:49:04] (info) Aperçu : première image en 940 ms (1280 x 720)
