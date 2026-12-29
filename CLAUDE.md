# UTOPIA : travailler vite

Le propriétaire veut ses modifications **vite**. Une petite modification doit être en ligne en 10 minutes environ. Tout passe par `outils/lancer.sh`, directement sur `dev`.

| Taille | Exemple | Ce qu'on fait |
|---|---|---|
| Petite | texte, couleur, taille, position, réglage | `vite`, `suivre`, `publier`. Pas de simulateur. |
| Moyenne | un écran, une navigation, une option | pareil, et `express <1 à 3 essais concernés>` lancé en même temps que `vite` ; regarder les captures une fois |
| Grosse | lecteur, son, synchro, démarrage, refonte | pareil, et `complet` une seule fois, sur la version finale |

- Regrouper toutes les corrections avant de relancer ; ne jamais relancer `complet` pour un détail trouvé après.
- Pas de branche à part ni de deuxième passage de tests : `publier` reprend l'APK de `dev` sans recompiler et refuse si un test a raté.
- Un échec du robot n'est pas forcément un bug : regarder la capture `ECHEC_*.png` avant de toucher au code.
- Un problème rare trouvé en route et sans rapport avec la demande : le noter et le traiter à part, sauf s'il vient de la modification.
- iPhone : l'IPA suit toute seule après la mise en ligne, ne jamais l'attendre.
- Jamais de clé ni de mot de passe dans ce dépôt public.
