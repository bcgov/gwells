---
name: update
description: Prepares a new worktree of gwells (Django backend, Vue/Vite frontend, PostGIS, pg_tileserv, MinIO) to run beside another checkout on podman.
---

# Prepare a new gwells worktree

1. If `git merge-base --is-ancestor tags/cw-setup HEAD` fails, bring the setup in:
   `git cherry-pick $(git merge-base HEAD tags/cw-setup)..tags/cw-setup`
   (`git cherry-pick --skip` for a commit that is already in).
2. `cw ports --assign` gives this checkout its own ports and a `COMPOSE_PROJECT_NAME`;
   `cw ports` shows them. All ports are env vars in `docker-compose.yml` (API_PORT,
   API_DEBUG_PORT, WEB_PORT, DB_PORT, TILESERV_PORT, MINIO_*_PORT, PGADMIN_PORT, KEYCLOAK_PORT).
3. Values built from ports follow by themselves (`VITE_AXIOS_BASE_URL`,
   `VITE_FRONTEND_TILE_URL`, `DATABASE_URL` are in `cw.json`'s `local`). Nothing else
   needs editing. `data-public/` and `data-private/` (MinIO data, git-ignored) are
   created per checkout.
4. A new worktree lacks `app/frontend/node_modules` (only needed for
   `./STARTUP.sh local frontend`: run `npm install` in `app/frontend`). The database
   is created and filled by the backend container on start (migrate + fixtures).
   No `.env` file is needed.
5. Check: `./STARTUP.sh`, `./STARTUP.sh status`, `curl localhost:$API_PORT/gwells/api/v2/config`,
   `curl localhost:$TILESERV_PORT/`, `curl localhost:$WEB_PORT/`, then the
   "django unit" suite from `cw.json`.
6. `cw debug check` until every target is ready. By hand: `podman compose exec backend ls /app/backend`
   (the debugpy `remoteRoot`), and `podman top` shows `debugpy --listen 127.0.0.1:5679` behind `debugpy_gate.py` on 5678
   (the gate drops clients that send nothing, because debugpy stops accepting clients after one
   such connection, e.g. a port check). Frontend `webRoot` is `app/frontend` (Vite serves `/src/...`).
   Backend on this machine (`./STARTUP.sh local backend`, debug target `backend local`):
   needs `brew install gdal` once, `./STARTUP.sh setup-backend` once per worktree (builds
   `app/backend/.venv`; git-ignored), and `./STARTUP.sh` first so the database is filled.
7. `cw env -- psql "$DATABASE_URL" -c 'select 1'`. `cw env` lists no unset names.
   Sign-in uses the local Keycloak (realm `standard`, client `gwells-4121`, from
   `.cw/keycloak/realm.json`, on `$KEYCLOAK_PORT`). The backend takes its public key
   from `SSO_PUBKEY` (defaults to the dev realm key in `docker-compose.yml`), and the
   browser gets the Keycloak address from `/gwells/api/v2/keycloak` (`SSO_AUTH_HOST`).
   Test users (password `password`): `idir\viewer`, `idir\editor`, `idir\admin`. Check:
   `curl -d grant_type=password -d client_id=gwells-4121 --data-urlencode 'username=idir\admin' -d password=password localhost:$KEYCLOAK_PORT/realms/standard/protocol/openid-connect/token`,
   then `POST localhost:$API_PORT/gwells/api/v2/bulk/well-aquifer-correlation` with
   `Authorization: JWT <access_token>` (admin 202, viewer 403, none 401).
   To use the shared BC Gov test SSO instead, set `SSO_AUTH_HOST` and `SSO_PUBKEY`.
8. Optional services (not started by `./STARTUP.sh`): `podman compose up -d pgadmin`
   and `podman compose --profile caddy up -d --build caddy` (the built frontend behind
   Caddy on `$WEB_PORT`: stop the `frontend` service first or set another `WEB_PORT`).
9. When done: `cw stop` (stops these too).

Note: if podman fails with `docker-credential-desktop` not found, run with
`DOCKER_CONFIG` pointing at a folder holding `{}` as `config.json`.
