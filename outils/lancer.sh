#!/bin/bash
# Tout ce qu'il faut pour vérifier et publier UTOPIA.
#   outils/lancer.sh vite "message"        ENREGISTRE et envoie dev : tests + APK en même temps (~6 min), puis suivre
#   outils/lancer.sh suivre                attend tests et APK de dev, montre ce qui rate
#   outils/lancer.sh express a,b[,c]       ces essais seulement, sur TV et téléphone simulés, partagés sur 2 machines
#   outils/lancer.sh complet               tous les essais, TV et téléphone, sur 6 machines chacun + explorateur (gros changements)
#   outils/lancer.sh tv|tel|son            essais au choix ; SEUL=film,direct TOUCHES=600 GRAINE=3 PARTS=3 possibles
#   outils/lancer.sh bilan tv tel          attend et résume ; captures dans /tmp/r-tv, /tmp/r-tel
#   outils/lancer.sh explorer / constats   explorateur approfondi, puis liste des problèmes
#   outils/lancer.sh publier "notes"       met en ligne l'APK de dev déjà vérifié, sans rien recompiler (~1 min)
set -u; cd "$(dirname "$0")/.."; D=Dreguel/utopia
run() { gh api "repos/$D/actions/runs?branch=$1&per_page=1" -q '.workflow_runs[0].id'; }
du_commit() { W=actions; [ "${2:-}" = dev ] && W=actions/workflows/build.yml; for i in $(seq 1 15); do r=$(gh api "repos/$D/$W/runs?head_sha=$1&per_page=1" -q '.workflow_runs[0].id'); [ -n "$r" ] && echo "$r" && return; sleep 6; done; }
attend() { for i in $(seq 1 ${3:-38}); do c=$(gh api repos/$D/actions/runs/$1/jobs -q "[.jobs[]|select(.name|test(\"$2\"))|.conclusion//\"\"]|join(\",\")"); [ -n "$c" ] && break; sleep 15; done; echo "${c:-en cours}"; }
journal() { j=$(gh api repos/$D/actions/runs/$1/jobs -q ".jobs[]|select(.name|test(\"$2\"))|.id"); gh api repos/$D/actions/jobs/$j/logs | cut -c30-; }
envoie() { # l'état actuel du dossier part sur essais-<quoi>, sans toucher à dev
  I=$(mktemp -u); cp .git/index $I; export GIT_INDEX_FILE=$I; git add -A
  printf 'PAS=%s\nTOUCHES=%s\nGRAINE=%s\nSEUL=%s\nPARTS=%s\n' "${PAS:-500}" "${TOUCHES:-250}" "${GRAINE:-1}" "${SEUL:-}" "${PARTS:-1}" > /tmp/.options; o=$(git hash-object -w /tmp/.options); git update-index --add --cacheinfo 100644,$o,outils/.options
  c=$(git commit-tree $(git write-tree) -p HEAD -m "Essais $1"); unset GIT_INDEX_FILE; rm -f $I; git push -q -f origin $c:refs/heads/essais-$1 2>&1 | grep -i error; echo "essais $1 : https://github.com/$D/actions/runs/$(du_commit $c)"; }
case "${1:-}" in
  vite) [ "$(git branch --show-current)" = dev ] || { echo "pas sur dev"; exit 1; }; python3 -m py_compile outils/*.py || exit 1
    git add -A && git commit -qm "$2" -m "Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_01BTriLtYyyF1bdP4i3m7eqs"; git push -q origin dev; echo "envoyé : $(git log --oneline -1)";;
  suivre) r=$(du_commit $(git rev-parse dev) dev); for i in $(seq 1 ${2:-55}); do l=$(gh api "repos/$D/actions/runs/$r/jobs?per_page=100" -q '.jobs[]|select(.name|test("^(Tests|Lecteur|APK)"))|"\(.conclusion // "…")|\(.name)|\(.id)"'); echo "$l" | grep -q '^failure' && break; [ "$(echo "$l" | grep -c '^success')" -ge 11 ] && break; sleep 10; done
    echo "$l" | cut -d'|' -f1 | sort | uniq -c; echo "$l" | grep '^failure' | while IFS='|' read -r c n id; do echo "== RATÉ $n"; gh api repos/$D/actions/jobs/$id/logs | cut -c30- | grep -v pw.loop | grep -E "error •|\[E\]|Expected|  Actual|  Which|rror: |overflowed|FAILURE|What went wrong" -A1 | cut -c1-230 | head -50; done;;
  express) for q in tv tel; do SEUL=$2 TOUCHES=${TOUCHES:-100} PARTS=${PARTS:-2} "$0" $q; done;;
  complet) TOUCHES=${TOUCHES:-350} GRAINE=${GRAINE:-$RANDOM}; export TOUCHES GRAINE PARTS=6; for q in tv tel; do "$0" $q; done; "$0" explorer;;
  bilan) shift; for q in "$@"; do r=$(run essais-$q); for i in $(seq 1 ${TOURS:-36}); do [ "$(gh api repos/$D/actions/runs/$r -q .status)" = completed ] && break; sleep 15; done
      echo "== $q : $(gh api repos/$D/actions/runs/$r -q '.status+" "+(.conclusion//"")')"; rm -rf /tmp/r-$q; mkdir -p /tmp/r-$q
      gh api "repos/$D/actions/runs/$r/jobs?per_page=50" -q '.jobs[]|select(.name|startswith("essais"))|select(.status=="completed")|"\(.id) \(.name|split(" ")[1])"' | while read -r id k; do echo "-- machine $k"; gh api repos/$D/actions/jobs/$id/logs | cut -c30- | grep -E "^(OK  |ECHEC|PLANTAGE|BILAN|DETAIL|      e|      mém)" | grep -v "(info)" | cut -c1-300; git clone -q --depth 1 -b resultats-$q-$k "$(git remote get-url origin)" /tmp/r-$q/$k 2>/dev/null; done; done;;
  tv*|tel*|son|explorer) envoie $1;;
  constats) r=$(run essais-explorer); for i in $(seq 1 40); do [ "$(gh api repos/$D/actions/runs/$r -q .status)" = completed ] && break; sleep 14; done
    rm -f /tmp/constats.txt; for j in $(gh api repos/$D/actions/runs/$r/jobs -q '.jobs[]|select(.name|test("explorateur"))|.id'); do gh api repos/$D/actions/jobs/$j/logs 2>/dev/null | cut -c30- >> /tmp/constats.txt; done; python3 outils/constats.py /tmp/constats.txt;;
  publier) c=$(git rev-parse dev); r=$(du_commit $c dev); "$0" suivre; git fetch -q origin main; git checkout -q main && git pull -q --ff-only && git merge -q --no-ff $c -m "$2" && git push -q origin main; git checkout -q dev
    gh workflow run publier.yml -R $D --ref main -f passage=$r -f notes="$2" || exit 1; n=$(gh api repos/$D/actions/runs/$r -q .run_number)
    for i in $(seq 1 40); do sleep 8; curl -sL https://github.com/$D/releases/download/latest/version.json | grep -q "\"build\": *$n" && break; done
    curl -sIL -o /dev/null -w "UTOPIA.apk %{http_code}\n" https://github.com/$D/releases/download/latest/UTOPIA.apk; "$0" etat;;
  etat) curl -sL https://github.com/$D/releases/download/latest/version.json | cut -c1-15; gh api repos/$D/releases/tags/latest -q '.assets[]|[.name,.updated_at]|@tsv'; r=$(du_commit $(git rev-parse dev) dev); gh api "repos/$D/actions/runs/$r/jobs?per_page=50" -q '.jobs[]|[.name,.status,.conclusion]|@tsv';;
  *) sed -n 2,12p "$0";;
esac
