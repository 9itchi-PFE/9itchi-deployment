#!/usr/bin/env bash
# TLS helper for the nginx container (run from the deployment folder on the server).
#   ./certbot.sh selfsigned   temporary self-signed cert so nginx can start
#   ./certbot.sh issue        Let's Encrypt cert (HTTP-01 over the public hostname); keeps the self-signed one on failure
#   ./certbot.sh renew        renew now + reload nginx (the compose `certbot` service already renews twice a day: no cron)
set -euo pipefail
cd "$(dirname "$0")"
D="${DOMAIN:-9itchi-pfe.com}"
LIVE="certbot/conf/live/$D"
mkdir -p certbot/conf/live certbot/www

certbot() { docker run --rm -v "$PWD/certbot/conf:/etc/letsencrypt" -v "$PWD/certbot/www:/var/www/certbot" certbot/certbot "$@"; }
reload() { docker compose --env-file .env.production exec -T nginx nginx -s reload; }
selfsigned() {
  mkdir -p "$LIVE"
  openssl req -x509 -nodes -newkey rsa:2048 -days 365 -subj "/CN=$D" \
    -keyout "$LIVE/privkey.pem" -out "$LIVE/fullchain.pem" 2>/dev/null
}

case "${1:-}" in
  selfsigned) selfsigned; reload ;;
  issue)
    [ -d "$LIVE" ] && mv "$LIVE" "$LIVE.selfsigned"
    if certbot certonly --webroot -w /var/www/certbot -d "$D" --register-unsafely-without-email --agree-tos --non-interactive; then
      rm -rf "$LIVE.selfsigned"; reload
    else
      rm -rf "$LIVE"; mv "$LIVE.selfsigned" "$LIVE"; echo "issue failed, kept self-signed cert"; exit 1
    fi ;;
  renew) certbot renew --webroot -w /var/www/certbot -q; reload ;;
  *) echo "usage: $0 selfsigned|issue|renew"; exit 2 ;;
esac
