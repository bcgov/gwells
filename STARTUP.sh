#!/bin/sh
# Start gwells in podman containers. Ports and local values come from env vars with defaults in docker-compose.yml.
#   ./STARTUP.sh                  start everything in containers
#   ./STARTUP.sh local frontend   run the frontend on this machine
#   ./STARTUP.sh setup-backend    once: the backend's Python environment (macOS, needs brew gdal)
#   ./STARTUP.sh local backend    run the backend on this machine, debugger listening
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
# The official postgis image is amd64 only. ARM machines (Apple silicon) use imresamu's
# multi-arch build of it. Set DB_BASE_IMAGE to override.
case "$(podman info --format '{{.Host.Arch}}' 2>/dev/null || uname -m)" in
  arm64|aarch64) DB_BASE_IMAGE="${DB_BASE_IMAGE:-imresamu/postgis:14-3.5-alpine}" ;;
  *) DB_BASE_IMAGE="${DB_BASE_IMAGE:-postgis/postgis:14-3.5-alpine}" ;;
esac
export DB_BASE_IMAGE

# Services started by default; pgadmin and caddy are not needed to run the app.
SERVICES="db minio-public minio-private tileserv keycloak backend frontend"

# The backend's dependency image (app/backend/Dockerfile.deps) is tagged with a
# hash of the files it is built from, so it is rebuilt only when they change and
# can be shared by every checkout on this machine.
BACKEND_DEPS_TAG="$(cat app/backend/Dockerfile.deps app/backend/requirements.txt | shasum -a 256 | cut -c1-12)"
export BACKEND_DEPS_TAG

build_backend_deps() {
  if ! podman image exists "gwells-backend-deps:$BACKEND_DEPS_TAG"; then
    echo "building backend dependency image gwells-backend-deps:$BACKEND_DEPS_TAG"
    podman compose --profile build build backend-deps
  fi
  # For podman compose commands run without this script (no BACKEND_DEPS_TAG).
  podman tag "gwells-backend-deps:$BACKEND_DEPS_TAG" gwells-backend-deps:latest
}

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
    build_backend_deps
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
      backend)
        # needs GDAL (brew install gdal) and the venv from ./STARTUP.sh setup-backend;
        # the database and MinIO run in containers, filled by an earlier ./STARTUP.sh
        podman compose stop backend >/dev/null 2>&1 || true
        cd app/backend
        [ -x .venv/bin/python ] || { echo "run ./STARTUP.sh setup-backend first" >&2; exit 1; }
        LIBS="$(dirname "$(dirname "$(command -v gdal-config)")")/lib"
        export CUSTOM_GDAL_GEOS=True
        export GDAL_LIBRARY_PATH="$LIBS/libgdal.dylib"
        export GEOS_LIBRARY_PATH="$LIBS/libgeos_c.dylib"
        export ENVIRONMENT=local APP_CONTEXT_ROOT=gwells CSRF_COOKIE_SECURE=false SESSION_COOKIE_SECURE=false
        export DJANGO_ADMIN_URL=admin DJANGO_DEBUG=True DJANGO_SECRET_KEY=secret PYTHONUNBUFFERED=1
        export ENABLE_ADDITIONAL_DOCUMENTS=True ENABLE_AQUIFERS_SEARCH=True LOCAL=true
        export DATABASE_NAME=gwells DATABASE_SERVICE_NAME=localhost DATABASE_PORT="$DB_PORT"
        export SSO_AUDIENCE=gwells-4121 SSO_CLIENT=gwells-4121 SSO_REALM=standard SSO_PORT=0
        export SSO_TEST_AUDIENCE=gwells-api-tests-4820 SSO_TEST_CLIENT=gwells-api-tests-4820
        export SSO_IDP_HINT=undefined
        export SSO_AUTH_HOST="${SSO_AUTH_HOST:-http://localhost:$KEYCLOAK_PORT}"
        export SSO_PUBKEY="${SSO_PUBKEY:-$(sed -n 's/.*SSO_PUBKEY: "\${SSO_PUBKEY:-\(.*\)}"/\1/p' ../../docker-compose.yml)}"
        export S3_HOST="localhost:$MINIO_PUBLIC_PORT" S3_PRIVATE_HOST="localhost:$MINIO_PRIVATE_CONSOLE_PORT"
        export S3_PRIVATE_BUCKET=gwells S3_PRIVATE_ROOT_BUCKET=gwells S3_PRIVATE_WELL_BUCKET=well-docs
        export S3_PRIVATE_AQUIFER_BUCKET=aquifer-docs S3_PRIVATE_REGISTRANT_BUCKET=driller-docs
        export S3_PUBLIC_ACCESS_KEY="$MINIO_ROOT_USER" S3_PUBLIC_SECRET_KEY="$MINIO_ROOT_PASSWORD"
        export S3_AQUIFER_BUCKET=aquifer-docs S3_REGISTRANT_BUCKET=driller-docs S3_ROOT_BUCKET=gwells
        export S3_WELL_BUCKET=well-docs S3_WELL_EXPORT_BUCKET=gwells S3_USE_SECURE=0
        export EMAIL_NOTIFICATION_RECIPIENT=sustainment.team@gov.bc.ca
        export GEOCODER_ADDRESS_API_BASE='https://geocoder.api.gov.bc.ca/addresses.json?'
        # debugpy stops accepting clients after a connection that sends nothing, so a
        # gate on the debug port hides it from port checks (see app/backend/debugpy_gate.py)
        .venv/bin/python debugpy_gate.py "$API_DEBUG_PORT" "$((API_DEBUG_PORT + 1000))" &
        trap 'kill $! 2>/dev/null' EXIT
        .venv/bin/python -m debugpy --listen "127.0.0.1:$((API_DEBUG_PORT + 1000))" \
          manage.py runserver "0.0.0.0:$API_PORT"
        ;;
      *)
        echo "usage: $0 local frontend|backend" >&2
        exit 2
        ;;
    esac
    ;;
  setup-backend)
    # the backend's Python environment on this machine: needs GDAL (brew install gdal)
    command -v gdal-config >/dev/null || { echo "install GDAL first: brew install gdal" >&2; exit 1; }
    cd app/backend
    uv venv --python cpython-3.11-macos-aarch64 --managed-python .venv
    grep -vi '^gdal==' requirements.txt > .venv/requirements-nogdal.txt
    uv pip install --python .venv/bin/python -r .venv/requirements-nogdal.txt debugpy "setuptools<70" wheel numpy
    SDK="$(xcrun --show-sdk-path)"
    GDAL_CONFIG="$(command -v gdal-config)" CXXFLAGS="-isysroot $SDK -stdlib=libc++ -std=c++17" \
      CPLUS_INCLUDE_PATH="$SDK/usr/include/c++/v1" \
      uv pip install --python .venv/bin/python --no-build-isolation "gdal==$(gdal-config --version)"
    .venv/bin/python -c "from osgeo import ogr; print('backend environment ready')"
    ;;
  stop)
    # all profiles, so one-off and optional services (caddy, pgadmin) stop too
    podman compose --profile "*" down --remove-orphans
    ;;
  status)
    podman compose --profile "*" ps
    ;;
  *)
    echo "usage: $0 [local <service>|setup-backend|stop|status]" >&2
    exit 2
    ;;
esac
