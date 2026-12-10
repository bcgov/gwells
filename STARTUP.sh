#!/bin/sh
# Start gwells in podman containers. See cw.json for ports and local values.
#   ./STARTUP.sh                  start everything in containers
#   ./STARTUP.sh local frontend   run the frontend on this machine
#   ./STARTUP.sh stop             stop this checkout's containers (data stays)
#   ./STARTUP.sh status           show what is running
set -e
cd "$(dirname "$0")"

if command -v cw >/dev/null 2>&1; then
  eval "$(cw env)"
fi

export COMPOSE_PROJECT_NAME="${COMPOSE_PROJECT_NAME:-gwells}"
export API_PORT="${API_PORT:-8000}"
export API_DEBUG_PORT="${API_DEBUG_PORT:-5678}"
export WEB_PORT="${WEB_PORT:-8080}"
export DB_PORT="${DB_PORT:-5432}"
export TILESERV_PORT="${TILESERV_PORT:-7800}"
export MINIO_PUBLIC_PORT="${MINIO_PUBLIC_PORT:-9000}"
export MINIO_PUBLIC_CONSOLE_PORT="${MINIO_PUBLIC_CONSOLE_PORT:-9001}"
export MINIO_PRIVATE_PORT="${MINIO_PRIVATE_PORT:-9100}"
export MINIO_PRIVATE_CONSOLE_PORT="${MINIO_PRIVATE_CONSOLE_PORT:-9101}"
export PGADMIN_PORT="${PGADMIN_PORT:-5050}"
export KEYCLOAK_PORT="${KEYCLOAK_PORT:-8081}"
export DATABASE_USER="${DATABASE_USER:-gwells}"
export DATABASE_PASSWORD="${DATABASE_PASSWORD:-gwells}"
export MINIO_ROOT_USER="${MINIO_ROOT_USER:-minioadmin}"
export MINIO_ROOT_PASSWORD="${MINIO_ROOT_PASSWORD:-minioadmin}"
export PGADMIN_DEFAULT_PASSWORD="${PGADMIN_DEFAULT_PASSWORD:-admin}"
export VITE_AXIOS_BASE_URL="${VITE_AXIOS_BASE_URL:-http://localhost:$API_PORT/gwells/api/v2/}"
export VITE_FRONTEND_TILE_URL="${VITE_FRONTEND_TILE_URL:-http://localhost:$TILESERV_PORT}"

# Services started by default; pgadmin and caddy are not needed to run the app.
SERVICES="db minio-public minio-private tileserv keycloak backend frontend"

wait_for() { # name url
  printf 'waiting for %s ' "$1"
  i=0
  until curl -fsS -o /dev/null "$2" 2>/dev/null; do
    i=$((i + 1))
    if [ "$i" -gt 180 ]; then echo "timed out"; return 1; fi
    printf '.'
    sleep 5
  done
  echo " up"
}

case "${1:-start}" in
  start)
    # shellcheck disable=SC2086
    podman compose up -d --build $SERVICES
    wait_for backend "http://localhost:$API_PORT/gwells/api/v2/config"
    wait_for tileserv "http://localhost:$TILESERV_PORT/"
    wait_for keycloak "http://localhost:$KEYCLOAK_PORT/realms/standard"
    wait_for frontend "http://localhost:$WEB_PORT/"
    ;;
  local)
    case "${2:-}" in
      frontend)
        podman compose stop frontend >/dev/null 2>&1 || true
        cd app/frontend
        [ -d node_modules ] || { echo "run 'npm install' in app/frontend first" >&2; exit 1; }
        export VITE_PORT="$WEB_PORT"
        exec npm run dev
        ;;
      *)
        echo "usage: $0 local frontend (the backend needs GDAL and runs in its container only)" >&2
        exit 2
        ;;
    esac
    ;;
  stop)
    # all profiles, so one-off and optional services (caddy, pgadmin) stop too
    podman compose --profile "*" down --remove-orphans
    ;;
  status)
    podman compose --profile "*" ps
    ;;
  *)
    echo "usage: $0 [local <service>|stop|status]" >&2
    exit 2
    ;;
esac
