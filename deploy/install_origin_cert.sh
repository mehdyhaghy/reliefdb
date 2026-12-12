#!/bin/sh
# Installs a Cloudflare Origin CA certificate for Pingap and turns off certbot.
# Run on the server as root after copying the certificate and key there:
#   sh install_origin_cert.sh /root/origin_cert.pem /root/origin_key.pem
# Behind Cloudflare (SSL mode Full (strict)) visitors get Cloudflare's certificate; this one only
# secures the Cloudflare-to-origin hop and is trusted by Cloudflare alone. It lasts 15 years, so
# certbot is not needed: its standalone renewal would stop Pingap to take port 80.
set -eu
cert=${1:?certificate path}
key=${2:?key path}
ssl=/opt/reliefdb/deploy/ssl

[ "$(openssl x509 -in "$cert" -noout -pubkey)" = "$(openssl pkey -in "$key" -pubout)" ] || { echo "certificate and key do not match"; exit 1; }
openssl x509 -in "$cert" -noout -subject -enddate

backup=$ssl/letsencrypt-$(date -u +%Y%m%d)
mkdir -p "$backup"
cp -p "$ssl/cert.pem" "$ssl/key.pem" "$backup/"
install -m 644 "$cert" "$ssl/cert.pem"
install -m 600 "$key" "$ssl/key.pem"
rm -f "$cert" "$key"
echo "Installed; the Let's Encrypt files are in $backup."

systemctl disable --now certbot.timer 2>/dev/null && echo "certbot.timer disabled." || true

cd /opt/reliefdb
docker compose --env-file .env.production -f deploy/docker-compose.prod.yml restart pingap
sleep 3
echo | openssl s_client -connect 127.0.0.1:443 -servername reliefdb.org 2>/dev/null | openssl x509 -noout -issuer -enddate
curl -s -o /dev/null -w "through Cloudflare: %{http_code} in %{time_total}s\n" https://reliefdb.org/
