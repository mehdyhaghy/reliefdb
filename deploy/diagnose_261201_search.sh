#!/bin/sh
# Read-only report for bug bash item 261201-001: why "cooperation jackson mississippi" finds nothing
# while close spellings finds facility 10133.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/diagnose_261201_search.sh
set -eu
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"

$dc exec -T web bin/rails runner - <<'RUBY'
s = Shelter.find_by(id: 10133)
p s && s.slice(:id, :name, :organization, :town, :state, :country)
term = "cooperation jackson mississippi"
p exact_match: Shelter.where(*FacilityTextSearch.condition(term)).pluck(:id)
%w[cooperation jackson mississippi].each { |w| p word: w, closest: SearchCorrection.closest(w) }
p correct: SearchCorrection.correct(term), resolve: SearchCorrection.resolve(term)
corrected, = SearchCorrection.resolve(term)
p corrected_match: Shelter.where(*FacilityTextSearch.condition(corrected)).limit(10).pluck(:id, :name)
RUBY

echo "\n== Searches containing cooperation, jackson or mississippi in the web log (last 4 days)"
$dc logs --since 96h --no-log-prefix web 2>&1 | grep -E 'Started GET ' | grep -iE 'q=[^ "]*(cooper|jackson|mississ)' | sed -E 's/ for [0-9a-f.:]+//' | tail -n 30 || echo "(none)"
