#!/bin/bash
# Tout ce qu'il faut pour vérifier et publier UTOPIA.
#   outils/lancer.sh tests                 analyse + tests automatiques (envoie dev)
#   outils/lancer.sh tv|tel|son            essais sur Android simulé ; TOUCHES=600 GRAINE=3 SEUL=film,direct possibles
#   outils/lancer.sh explorer / constats   explorateur approfondi (6 passages), puis liste des problèmes
#   outils/lancer.sh resultats tv          récupère rapport et captures dans /tmp/resultats-tv
#   outils/lancer.sh tout                  tests, TV, téléphone et son en parallèle
#   outils/lancer.sh publier "notes"       dev -> main, attend la mise en ligne
#   outils/lancer.sh relancer              relance les étapes ratées du dernier passage de main (iPhone surtout)
set -u; cd "$(dirname "$0")/.."; D=Dreguel/utopia
run() { gh api "repos/$D/actions/runs?branch=$1&per_page=1" -q '.workflow_runs[0].id'; }
du_commit() { for i in $(seq 1 15); do r=$(gh api "repos/$D/actions/runs?head_sha=$1&per_page=1" -q '.workflow_runs[0].id'); [ -n "$r" ] && echo "$r" && return; sleep 6; done; }
attend() { for i in $(seq 1 ${3:-38}); do c=$(gh api repos/$D/actions/runs/$1/jobs -q "[.jobs[]|select(.name|test(\"$2\"))|.conclusion//\"\"]|join(\",\")"); [ -n "$c" ] && break; sleep 15; done; echo "${c:-en cours}"; }
journal() { j=$(gh api repos/$D/actions/runs/$1/jobs -q ".jobs[]|select(.name|test(\"$2\"))|.id"); gh api repos/$D/actions/jobs/$j/logs | cut -c30-; }
envoie() { # l'état actuel du dossier part sur essais-<quoi>, sans toucher à dev
  I=$(mktemp -u); cp .git/index $I; export GIT_INDEX_FILE=$I; git add -A
  printf 'PAS=%s\nTOUCHES=%s\nGRAINE=%s\nSEUL=%s\n' "${PAS:-500}" "${TOUCHES:-250}" "${GRAINE:-1}" "${SEUL:-}" > /tmp/.options; o=$(git hash-object -w /tmp/.options); git update-index --add --cacheinfo 100644,$o,outils/.options
  c=$(git commit-tree $(git write-tree) -p HEAD -m "Essais $1"); unset GIT_INDEX_FILE; rm -f $I; git push -q -f origin $c:refs/heads/essais-$1 2>&1 | grep -i error; echo "essais $1 : https://github.com/$D/actions/runs/$(du_commit $c)"; }
case "${1:-}" in
  tests) git push -q origin dev; r=$(du_commit $(git rev-parse HEAD)); echo "tests : $(attend $r Tests)"; journal $r Tests | grep -v pw.loop | grep -E "(error|warning) •|\[E\]|Expected|Actual|All tests|Some tests|GROS|PERF|rror: " | cut -c1-220 | head -60;;
  tv*|tel*|son|explorer) envoie $1;;
  constats) r=$(run essais-explorer); for i in $(seq 1 40); do [ "$(gh api repos/$D/actions/runs/$r -q .status)" = completed ] && break; sleep 14; done
    rm -f /tmp/constats.txt; for j in $(gh api repos/$D/actions/runs/$r/jobs -q '.jobs[]|select(.name|test("explorateur"))|.id'); do gh api repos/$D/actions/jobs/$j/logs 2>/dev/null | cut -c30- >> /tmp/constats.txt; done; python3 outils/constats.py /tmp/constats.txt;;
  resultats) r=$(run essais-$2); echo "essais $2 : $(attend $r essais)"; rm -rf /tmp/resultats-$2; git clone -q --depth 1 -b resultats-$2 "$(git remote get-url origin)" /tmp/resultats-$2; journal $r essais | grep -E "^(OK   |ECHEC|BILAN|PLANTAGE|BANC|      e|e: )" | cut -c1-420;;
  tout) "$0" tests & for q in tv tel son; do "$0" $q; done; wait; for q in tv tel son; do "$0" resultats $q; done;;
  publier) r=$(du_commit $(git rev-parse dev)); [ "$(attend $r 'APK')" = success ] || { echo "APK pas prêt ou raté"; exit 1; }
    git checkout -q main && git pull -q --ff-only && git merge -q --no-ff dev -m "$2" && git push -q origin main; git checkout -q dev; echo "envoyé, mise en ligne dans une dizaine de minutes";;
  etat) curl -sL https://github.com/$D/releases/download/latest/version.json | cut -c1-15; gh api repos/$D/releases/tags/latest -q '.assets[]|[.name,.updated_at]|@tsv'; r=$(run main); gh api repos/$D/actions/runs/$r/jobs -q '.jobs[]|[.name,.status,.conclusion]|@tsv';;
  relancer) gh run rerun $(run main) -R $D --failed && echo relancé;;
  *) sed -n 2,11p "$0";;
esac
