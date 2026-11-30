# 9itchi Deployment
Production stack for one VPS: `docker-compose.yml` + nginx + certbot. Images `ghcr.io/9itchi-pfe/9itchi-<svc>:${TAG:-latest}`. Domain `9itchi-pfe.com`. Remote: `Ibrahim25-ai/9itchi-deployment` (not the org).

## Contents
- Compose: `postgres:16-alpine` (volume `postgres-data`, `initdb/01-create-databases.sql` creates users, resumes, jobs, emails, tracking, notifications, chat, payments, statistics, schedule), `rabbitmq:3-management-alpine`, `nginx:1.27-alpine`, 11 `*-api` services + `client`. Service names have no `9itchi-` prefix.
- `nginx/nginx.conf`: `/api/<svc>/` -> service root (ports 8081-8091); `^/api/[a-z]+/internal/` -> 404; `/api/account/auth/` rate limited (10 r/s, burst 30); `/t/` -> tracker; `/` -> client:3000; ACME at `/.well-known/acme-challenge/`. TLS 1.2/1.3, `client_max_body_size 25m`, 32k buffers (large Auth.js cookies). Plain http (`$scheme`, or `CF-Visitor` behind Cloudflare) gets a 301 to `https://9itchi-pfe.com`, except the ACME challenge.
- `watch` (Gatus `twinproduction/gatus:v5.36.0`, `monitoring/gatus.yml`): `/health` of the site and 11 services, Postgres/RabbitMQ TCP, backups, ai-api `/internal/health/ai` and job-api `/internal/health/books` (internal key); emails `WATCH_ALERT_TO` over SMTP (`WATCH_*`; empty = no email). Page on `127.0.0.1:${WATCH_PORT:-8099}` only. `pg-backup` (`prodrigestivill/postgres-backup-local:16`): every DB at 03:15 Tunis into `./backups` (gitignored), 7 d / 4 w / 6 m; restore in README.
- `certbot.sh selfsigned|issue|renew` (`DOMAIN`, default `9itchi-pfe.com`; reloads nginx via `docker compose --env-file .env.production`). Renewal is the compose `certbot` service (every 12 h) + nginx reload every 12 h; no cron.
- `edge/`: shared nginx `stream` proxy (host network) on `127.0.0.1:443`, the tunnels' origin; routes by SNI to `127.0.0.1:8443` (9itchi nginx) or `127.0.0.1:9443` (Coachify nginx). Server: `~/production/edge`.
- Env template `.env.example` (names only; real `.env.production` never committed or printed).

## Rules
- Local dev stack is `9itchi-client/infra/docker-compose.yml` (builds from source, no nginx). This repo is prod only.
- Adding a service: compose entry, nginx upstream + location, DB in `initdb`, env names in `.env.example`.
- Confirm before running anything against the live server (see the `home-server` skill).

## Known gaps
- `redis` service is defined but unused (statistics uses Postgres): safe to remove.
- No LinkedIn vars in `.env.example`. README mentions `service-built` dispatch but there is no `.github/`; services' `build.yml` fail at dispatch without `DISPATCH_TOKEN`.
- Hosting not decided yet (Wibeb); until then the stack runs locally.
