# Essais sur tel

| Essai | Résultat | Détail |
|---|---|---|
| L'appli s'ouvre et affiche l'accueil | réussi | accueil en 11 s (simulateur, version de test) |
| Ton année UTOPIA : toutes les pages, jusqu'au résumé, puis Fermer | réussi |  |
| En pause : résumé, acteurs, heure de fin | réussi |  |
| Mini-fenêtre : on quitte l'appli pendant un film, il continue dans un coin ; retour en plein écran | réussi |  |
| Un film téléchargé : continue écran éteint, reprend après une coupure, puis se regarde sans internet | **raté** | jamais arrivé en 90 s : un autre film en ligne ; écran ['Au large', 'Film  ·  ★ 3.2', '\U000f00a0', 'Lecture', '\uf815', 'Infos', 'Continuer à regarder', '\U000f0258', 'Gérer', '\U000f00a0', 'x', 'Reste 1:51:00'] |
| Thèmes de fête à l'accueil et leurs intros | réussi | le simulateur de téléphone ne le supporte pas (vérifié à part sur TV) |
| Aperçu dans les conditions d'un vrai serveur IPTV : redirection, lenteur, débit limité, MKV puis 4K | réussi | à la télécommande seulement |
| Fin d'un épisode très court : la saison 2 s'enchaîne | réussi | S2 · É1  Partie 1 |
| Touche accueil pendant un film, puis retour dans l'appli | réussi |  |
| Choix du profil : une grande image derrière, dès le démarrage à froid | réussi |  |

## Erreurs notées par l'appli

- (annee) [2026-12-30 19:39:50] (info) Fluidité : 100 % des images en retard sur 240 · calcul 3.3 ms (95 % sous 34.9) · dessin 37.9 ms (95 % sous 58.7) → animations légères activées
- (telechargement) [2026-12-30 19:41:54] (plateforme) Null check operator used on a null value
#0      _obeit (file:///home/runner/work/utopia/utopia/outils/essai.dart:157:48)
#1      _raconte (file:///home/runner/work/utopia/utopia/outils/essai.dart:75:7)
