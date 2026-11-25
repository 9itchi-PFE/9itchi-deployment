#!/bin/bash
# Renews the 9itchi-pfe.com certificate (webroot via Coachify's nginx) and reloads nginx only when it changed.
docker run --rm -v /etc/letsencrypt:/etc/letsencrypt -v coachify_certbot_data:/var/www/certbot \
  certbot/certbot renew --cert-name 9itchi-pfe.com --non-interactive --deploy-hook "touch /etc/letsencrypt/.9itchi-renewed" || exit 1
if docker run --rm -v /etc/letsencrypt:/le alpine sh -c 'test -f /le/.9itchi-renewed && rm /le/.9itchi-renewed'; then
  docker exec coachify-nginx-proxy nginx -s reload
fi
