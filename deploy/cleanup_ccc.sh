#!/bin/sh
# One-time server tidy-up (2026-10-14): old manual snapshots, unused images and the Docker build cache.
# Keeps the legacy import dump and the newest deploy snapshot. Usage: sh deploy/cleanup_ccc.sh
set -eu
. "$(dirname "$0")/host.sh"
ssh -i "$SSH_KEY" "$HOST" '
  set -eu
  cd /opt/reliefdb/deploy/backup
  newest=$(ls -1t pre-change-*.dump | head -1)
  for f in pre-*.dump geocodes-*.csv; do
    if [ -e "$f" ] && [ "$f" != "$newest" ]; then rm -v "$f"; fi
  done
  ls -la
  docker image prune -af >/dev/null
  docker builder prune -af | tail -1
  docker system df
  df -h / | tail -1
'
