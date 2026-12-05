#!/bin/sh
# certbot deploy hook (/etc/letsencrypt/renewal-hooks/deploy/reliefdb.sh runs it): copies the renewed
# reliefdb.org certificate to deploy/ssl, where Pingap reads it. The pre and post hooks stop and
# start Pingap around the renewal.
set -eu
: "${RENEWED_LINEAGE:?certbot sets RENEWED_LINEAGE}"
ssl=/opt/reliefdb/deploy/ssl
install -m 644 "$RENEWED_LINEAGE/fullchain.pem" "$ssl/cert.pem"
install -m 600 "$RENEWED_LINEAGE/privkey.pem" "$ssl/key.pem"
echo "Copied $(basename "$RENEWED_LINEAGE") certificate to $ssl."
