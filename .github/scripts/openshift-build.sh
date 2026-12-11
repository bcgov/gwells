#!/bin/bash
# Start an OpenShift build if its source changed, and follow it until it
# finishes. Used by .github/workflows/openshift-build.yaml; runs anywhere `oc`
# is logged in, from a git checkout.
#
#   openshift-build.sh IMAGE      IMAGE is one of:
#     deps       gwells-backend-deps  app/backend/Dockerfile.deps, requirements.txt
#     backend    gwells-backend       app/backend (waits for a running deps build)
#     frontend   gwells-frontend      app/frontend
#     database   gwells-pg14          app/database/Dockerfile, initdb.sh
#     minio      gwells-minio         openshift/docker/minio
#
# The git object ids of those paths at GIT_SHA are hashed and compared with the
# SOURCE_HASH of the BuildConfig's last complete build; the image is built only
# if they differ, so a failed or cancelled build is retried by the next push.
# A new build cancels any build of the same BuildConfig still in progress.
#
# Env: NAMESPACE (default 26e83e-tools); GIT_SHA (commit to build, default
# HEAD); FORCE: space-separated images to build even if unchanged, or "all".
# Writes result=built|up-to-date to $GITHUB_OUTPUT when set.
set -euo pipefail
cd "$(dirname "$0")/../.."

NAMESPACE="${NAMESPACE:-26e83e-tools}"
oc() { command oc -n "$NAMESPACE" "$@"; }

output() {
  echo "result: $1"
  if [ -n "${GITHUB_OUTPUT:-}" ]; then echo "result=$1" >> "$GITHUB_OUTPUT"; fi
}

in_progress() { # bc -> names of its builds that haven't finished
  oc get builds -l "buildconfig=$1" \
    -o jsonpath='{range .items[*]}{.metadata.name} {.status.phase}{"\n"}{end}' |
    awk '$2 == "New" || $2 == "Pending" || $2 == "Running" { print $1 }'
}

cancel_in_progress() { # bc
  local builds
  builds=$(in_progress "$1")
  if [ -n "$builds" ]; then
    # shellcheck disable=SC2086 # one build name per word
    echo "cancelling superseded $1 builds:" $builds
    # shellcheck disable=SC2086
    oc cancel-build $builds
  fi
}

source_hash() { # paths... -> hash of their git object ids at GIT_SHA
  local p
  for p; do echo "$p $(git rev-parse "${GIT_SHA:-HEAD}:$p")"; done | sha256sum | cut -d' ' -f1
}

last_hash() { # bc -> SOURCE_HASH of its newest complete build
  oc get builds -l "buildconfig=$1" \
    -o jsonpath='{range .items[?(@.status.phase=="Complete")]}{.metadata.creationTimestamp} {.spec.strategy.dockerStrategy.env[?(@.name=="SOURCE_HASH")].value}{"\n"}{end}' |
    sort | tail -1 | cut -s -d' ' -f2
}

image=${1:-}
case "$image" in
  deps)      bc=gwells-backend-deps; paths=(app/backend/Dockerfile.deps app/backend/requirements.txt) ;;
  backend)   bc=gwells-backend;      paths=(app/backend) ;;
  frontend)  bc=gwells-frontend;     paths=(app/frontend) ;;
  database)  bc=gwells-pg14;         paths=(app/database/Dockerfile app/database/initdb.sh) ;;
  minio)     bc=gwells-minio;        paths=(openshift/docker/minio) ;;
  *)
    echo "usage: $0 deps|backend|frontend|database|minio" >&2
    exit 2
    ;;
esac

hash=$(source_hash "${paths[@]}")
last=$(last_hash "$bc")
if [ "$hash" = "$last" ] && [[ " ${FORCE:-} " != *" $image "* && " ${FORCE:-} " != *" all "* ]]; then
  echo "$bc is up to date ($hash)"
  output up-to-date
  exit 0
fi
echo "$bc: building for $hash (last good build: ${last:-none})"

if [ "$image" = backend ]; then
  # The backend builds FROM the deps image, so let a deps build that is still
  # running (e.g. from an earlier push) land first.
  for _ in $(seq 1 90); do
    [ -z "$(in_progress gwells-backend-deps)" ] && break
    echo "waiting for gwells-backend-deps to finish..."
    sleep 10
  done
fi

if [ "$image" = database ] || [ "$image" = minio ]; then
  # Test and prod still run gwells-pg14:latest and gwells-minio:latest, so
  # these builds must only ever write :dev.
  to=$(oc get bc "$bc" -o jsonpath='{.spec.output.to.name}')
  if [ "$to" != "$bc:dev" ]; then
    echo "$bc writes $to, not $bc:dev; apply openshift/*.tools.bc.yaml first" >&2
    exit 1
  fi
fi

cancel_in_progress "$bc"
args=(-e "SOURCE_HASH=$hash")
if [ "$image" = deps ]; then
  # OpenShift rewrites Dockerfile.deps (adding ENV/LABEL lines) before building,
  # so the image can't fingerprint its own copy. Hash the committed files here.
  deps_hash=$(for p in "${paths[@]}"; do git show "${GIT_SHA:-HEAD}:$p"; done | sha256sum | cut -d' ' -f1)
  args+=(--build-arg "DEPS_HASH=$deps_hash")
fi
if [ -n "${GIT_SHA:-}" ]; then args+=("--commit=$GIT_SHA"); fi
oc start-build "$bc" "${args[@]}" --follow --wait
output built
