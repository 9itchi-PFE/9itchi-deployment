# 9itchi-deployment

Docker Compose + nginx for the whole platform (PostgreSQL, one database per service, created by `initdb/`). Services build from sibling folders locally and pull from `ghcr.io/9itchi-pfe/*` in production.

```
cp .env.example .env   # fill the secrets
docker compose up --build
```

Public API is path-based: `/api/<service>/...` (e.g. `/api/account/auth/login`). `/internal/*` is blocked at nginx.

## Production (shared Ubuntu server)

Layout on the server, in `~/production/9itchi-pfe`: `docker-compose.yml`, `nginx/`, `.env.production`, `deploy.sh`, `certbot.sh`. Copy `docker-compose.yml` and `nginx/` from this repo when they change, then `docker compose --env-file .env.production up -d`. `.env.production` sets `HTTP_PORT=127.0.0.1:8180` and `HTTPS_PORT=127.0.0.1:8443`.

Traffic path: Cloudflare tunnel (`https://localhost:443`, origin server name `9itchi-pfe.com`) -> the shared edge proxy ([edge/](edge/), `~/production/edge`, owns `127.0.0.1:443`) -> by SNI, without decrypting -> the 9itchi nginx on `127.0.0.1:8443`, which terminates TLS -> services. Coachify's nginx sits on `127.0.0.1:9443` behind the same edge; either site can run alone.

Certificate: Let's Encrypt in `certbot/conf`, issued once with `./certbot.sh issue` (HTTP-01 through the tunnel). The `certbot` service renews it twice a day and nginx reloads every 12 h: no cron.

### Deploys

Each service repo's `build.yml` builds and pushes its image to ghcr, then sends a `service-built` event to this repo (using its `DISPATCH_TOKEN` secret). [.github/workflows/deploy.yml](.github/workflows/deploy.yml) then installs `cloudflared`, SSHes to `ssh.9itchi-pfe.com` through the tunnel and runs [server/deploy.sh](server/deploy.sh) with the service name. The script pulls that image (with retries), recreates the container, waits until it is healthy and reloads nginx. To redeploy by hand, run the workflow from the Actions tab and give the service name.

- `DISPATCH_TOKEN` (organization secret, set on every service repo): a token allowed to create repository dispatch events on this repo (fine-grained PAT with Contents read/write on it, or a classic PAT with `repo`). The service workflows dispatch to `<owner>/9itchi-deployment`, so this repo must live in the same GitHub organization as the services.
- `DEPLOY_SSH_KEY` (secret of this repo only): private key of a dedicated deploy key. Its public half is in the server's `~/.ssh/authorized_keys` as `restrict,command="$HOME/production/9itchi-pfe/deploy.sh" ssh-ed25519 ...`, so it can only run `deploy.sh`, which accepts only the known service names.
- `CF_ACCESS_CLIENT_ID` / `CF_ACCESS_CLIENT_SECRET` (this repo): only needed if a Cloudflare Access policy protects `ssh.9itchi-pfe.com`.
- The workflow pins the server's SSH host key; update it in `deploy.yml` if the host key changes.

## Watch and backups

### The watch (Gatus, `monitoring/gatus.yml`)

Checks, from inside the compose network:

| What | How | Every |
| --- | --- | --- |
| the site and the 11 services | `GET /health` (site: `/robots.txt`) answers 200 within 3 s | 1 min |
| PostgreSQL, RabbitMQ | TCP connection | 1 min |
| the backups container | answers on its health port | 5 min |
| the AI | ai-api `GET /internal/health/ai` (internal key): fewer than 3 failed calls in a row | 2 min |
| PFE book imports | job-api `GET /internal/health/books` (internal key): no reading failed in the last 24 h, none stuck | 10 min |

An email goes to `WATCH_ALERT_TO` after 3 failed checks in a row (1 for the AI and the book imports), and another when it is back (2 good checks). Set the `WATCH_*` values in `.env.production`; with them empty the page still works but sends nothing. The page is bound to the server's `127.0.0.1:${WATCH_PORT}` only: `ssh -L 8099:127.0.0.1:8099 <server>`, then open http://localhost:8099.

### Backups (`pg-backup`)

Every database is dumped at 03:15 (Tunis time) into `./backups` on the server: `last/` (latest of each), `daily/` (7 days), `weekly/` (4 weeks), `monthly/` (6 months). Check now and then that `backups/last/*-latest.sql.gz` have today's date.

Restore one database (example: `jobs`), with its service stopped:

```
docker compose --env-file .env.production stop job-api
docker compose --env-file .env.production exec postgres dropdb -U postgres jobs
docker compose --env-file .env.production exec postgres createdb -U postgres jobs
gunzip -c backups/last/jobs-latest.sql.gz | docker compose --env-file .env.production exec -T postgres psql -U postgres -d jobs
docker compose --env-file .env.production start job-api
```

The dumps stay on the same server as the database: copy `backups/` elsewhere as well (another machine, a drive) to survive the loss of the server.

`watch` and `pg-backup` are not built by the services: start them once with `docker compose --env-file .env.production up -d watch pg-backup` after copying `docker-compose.yml` and `monitoring/`.
