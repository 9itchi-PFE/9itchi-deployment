# 9itchi-deployment

Docker Compose + nginx for the whole platform (PostgreSQL, one database per service, created by `initdb/`). Services build from sibling folders locally and pull from `ghcr.io/9itchi-pfe/*` in production.

```
cp .env.example .env   # fill the secrets
docker compose up --build
```

Public API is path-based: `/api/<service>/...` (e.g. `/api/account/auth/login`). `/internal/*` is blocked at nginx. Image-build workflows dispatch `service-built` events to this repo.
