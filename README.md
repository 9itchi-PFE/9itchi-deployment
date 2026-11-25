# 9itchi-deployment

Docker Compose + nginx for the whole platform (PostgreSQL, one database per service, created by `initdb/`). Services build from sibling folders locally and pull from `ghcr.io/9itchi-pfe/*` in production.

```
cp .env.example .env   # fill the secrets
docker compose up --build
```

Public API is path-based: `/api/<service>/...` (e.g. `/api/account/auth/login`). `/internal/*` is blocked at nginx.

## Production (shared Ubuntu server)

Layout on the server, in `~/production/9itchi-pfe`: `docker-compose.yml`, `nginx/`, `.env.production`, `deploy.sh`, `renew-cert.sh`. Copy `docker-compose.yml` and `nginx/` from this repo when they change, then `docker compose --env-file .env.production up -d`.

Traffic path: Cloudflare tunnel (`https://localhost:443`, origin server name `9itchi-pfe.com`) -> Coachify's nginx, which terminates TLS for `9itchi-pfe.com` using [server/coachify-vhost-9itchi.conf](server/coachify-vhost-9itchi.conf) -> the 9itchi nginx on `172.18.0.1:8180` -> services. The certificate is renewed weekly by cron running [server/renew-cert.sh](server/renew-cert.sh).

### Deploys

Each service repo's `build.yml` builds and pushes its image to ghcr, then sends a `service-built` event to this repo (using its `DISPATCH_TOKEN` secret). [.github/workflows/deploy.yml](.github/workflows/deploy.yml) then installs `cloudflared`, SSHes to `ssh.9itchi-pfe.com` through the tunnel and runs [server/deploy.sh](server/deploy.sh) with the service name. The script pulls that image (with retries), recreates the container, waits until it is healthy and reloads nginx. To redeploy by hand, run the workflow from the Actions tab and give the service name.

- `DISPATCH_TOKEN` (organization secret, set on every service repo): a token allowed to create repository dispatch events on this repo (fine-grained PAT with Contents read/write on it, or a classic PAT with `repo`). The service workflows dispatch to `<owner>/9itchi-deployment`, so this repo must live in the same GitHub organization as the services.
- `DEPLOY_SSH_KEY` (secret of this repo only): private key of a dedicated deploy key. Its public half is in the server's `~/.ssh/authorized_keys` as `restrict,command="$HOME/production/9itchi-pfe/deploy.sh" ssh-ed25519 ...`, so it can only run `deploy.sh`, which accepts only the known service names.
- `CF_ACCESS_CLIENT_ID` / `CF_ACCESS_CLIENT_SECRET` (this repo): only needed if a Cloudflare Access policy protects `ssh.9itchi-pfe.com`.
- The workflow pins the server's SSH host key; update it in `deploy.yml` if the host key changes.
