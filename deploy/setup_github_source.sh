#!/bin/sh
# One-time setup on the production server so deploys fetch the code from GitHub, never from a dev
# machine. Creates a key for a read-only GitHub deploy key and prints its public half.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/setup_github_source.sh
# Then add the printed key on GitHub as a read-only deploy key (Settings > Deploy keys, or
# gh repo deploy-key add <file> --title "reliefdb.org production (read-only)").
set -eu
key=/root/.ssh/reliefdb_deploy
[ -f "$key" ] || ssh-keygen -q -t ed25519 -N "" -C "reliefdb-prod-deploy" -f "$key"
if ! grep -q "^Host github-reliefdb$" /root/.ssh/config 2>/dev/null; then
  printf 'Host github-reliefdb\n  HostName github.com\n  User git\n  IdentityFile %s\n  IdentitiesOnly yes\n' "$key" >> /root/.ssh/config
fi
chmod 600 /root/.ssh/config
grep -q "^github.com ssh-ed25519 " /root/.ssh/known_hosts 2>/dev/null || ssh-keyscan -t ed25519 github.com 2>/dev/null >> /root/.ssh/known_hosts
cat "$key.pub"
