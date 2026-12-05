#!/bin/sh
# Runs on the production server: fetches the latest main from GitHub with the read-only deploy key
# into /opt/reliefdb-src.git and puts it in /opt/reliefdb. deploy/update_ccc.sh runs this file
# from the fetched main, so nothing comes from a dev machine. One-time setup:
# deploy/setup_github_source.sh.
set -eu
repo=${REPO:-git@github-reliefdb:mehdyhaghy/reliefdb.git}
src=/opt/reliefdb-src.git
[ -d "$src" ] || git init -q --bare "$src"
git -C "$src" fetch -q --force "$repo" +refs/heads/main:refs/heads/main
export_dir=$(mktemp -d)
trap 'rm -rf "$export_dir"' EXIT
git -C "$src" archive main | tar -x -C "$export_dir"
rsync -a --delete --exclude=/.env.production --exclude=/deploy/secrets/ \
  --exclude=/deploy/ssl/ --exclude=/deploy/backup/ "$export_dir"/ /opt/reliefdb/
echo "Checked out $(git -C "$src" log -1 --format='%h %s' main | cut -c1-100) from GitHub main."
