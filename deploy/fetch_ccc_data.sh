#!/bin/sh
# Copies reliefdb.org's operational data (facilities, items, campaigns, settings; no users,
# suggestions or history) into deploy/backup/ on this machine. Read-only on the server: the
# dump streams over SSH and nothing is written there.
# Usage: sh deploy/fetch_ccc_data.sh   (DEPLOY_HOST and DEPLOY_SSH_KEY override deploy/host.env)
# Then load it locally with script/restore_operational_backup.rb (see its header).
set -eu
cd "$(dirname "$0")/.."
. deploy/host.sh
C='docker compose --env-file .env.production -f deploy/docker-compose.prod.yml'
TABLES="categories categories_items conditions faq_categories faq_entries items loads projects resources
        resources_shelters shelters tasks campaigns campaign_memberships site_settings facility_type_colors"
args=""
for t in $TABLES; do args="$args -t public.$t"; done
mkdir -p deploy/backup
out=deploy/backup/ccc-data-$(date -u +%Y%m%dT%H%M%SZ).sql
ssh -i "$SSH_KEY" "$HOST" "cd /opt/reliefdb && $C exec -T db pg_dump -U relief_user --data-only --no-owner $args relief_production" > "$out"
grep -c '^COPY public\.' "$out" | xargs printf 'Saved %s tables to '"$out"'\n'
