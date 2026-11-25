#!/bin/bash
# Forced command for the GitHub Actions deploy key. SSH_ORIGINAL_COMMAND is the service to update.
exec 9>/tmp/9itchi-deploy.lock
flock -w 900 9 || { echo "another deploy is running"; exit 1; }
cd "$HOME/production/9itchi-pfe" || exit 1

svc="${SSH_ORIGINAL_COMMAND:-}"
if ! [[ "$svc" =~ ^[a-z-]+$ ]]; then echo "invalid service name"; exit 2; fi
case " account-api ai-api chat-api client email-api job-api notification-api payments-api resume-api schedule-api statistics-api tracker-api " in
  *" $svc "*) ;;
  *) echo "unknown service: $svc"; exit 2 ;;
esac

dc() { docker compose --env-file .env.production "$@"; }

ok=0
for i in 1 2 3 4 5; do
  if timeout 240 docker compose --env-file .env.production pull -q "$svc"; then ok=1; break; fi
  echo "pull retry $i"; sleep 10
done
[ "$ok" = 1 ] || { echo "pull failed for $svc"; exit 1; }

dc up -d "$svc"

# nginx resolves upstream IPs once, so reload it after the container is recreated.
state=starting
for i in $(seq 1 30); do
  state=$(docker inspect --format '{{.State.Health.Status}}' "9itchi-pfe-$svc-1" 2>/dev/null || echo missing)
  [ "$state" = healthy ] && break
  sleep 5
done
docker exec 9itchi-pfe-nginx-1 nginx -s reload >/dev/null 2>&1
docker image prune -f >/dev/null 2>&1
echo "$svc: $state"
[ "$state" = healthy ]
