# Docker image layer caching

How the gwells images are layered for caching, and further work that has been
proposed but not done yet.

## How the images are layered now

Each Dockerfile orders its layers from least to most often changed, so editing
code only rebuilds the last few layers:

```
pinned base image → OS packages → pinned Python/npm tooling
  → dependency manifest → dependency install → app code
```

- **Backend** (`app/backend/Dockerfile`): two stages.
  - The `build` stage (`python:3.11.18-trixie`) has the compilers and `libgdal-dev`, and installs `requirements.txt` into `/opt/venv`.
  - The runtime stage (`python:3.11.18-slim-trixie`) copies only that venv plus runtime `gdal-bin` and `postgresql-client`, then the code.
  - A code edit rebuilds in a few seconds.
- **Frontend** (`app/frontend/Dockerfile`): `package*.json` is copied and `npm ci` run before the source is copied, so only `npm run build` reruns on a code edit.
- **`.dockerignore`** in `app/backend` and `app/frontend` keeps host-only files (`.venv`, `staticfiles`, `__pycache__`, `node_modules`, `dist`) out of the build. Otherwise they would bloat the image and break the cache whenever they change.

Rules to keep it that way:

- **Pin base images and tool versions.**
  - A floating tag (`python:3.11`, `:latest`) changes under you: local caches go stale while fresh builders pick up something new.
  - The pip `gdal` version in `requirements.txt` must match the `libgdal` that ships with the base image's Debian release (trixie has 3.10.3), so bump the base tag and `gdal==` together.
- **Copy only what a step needs before it runs.** Copy dependency manifests first, the code last.
- **Clean up in the same `RUN` that creates the files** (e.g. `rm -rf /var/lib/apt/lists/*`); deleting them in a later layer doesn't shrink the image.
- **Pick up base image security updates on purpose:** `podman compose build --pull --no-cache`.

## Proposed: cache mounts (BuildKit / buildah)

Let a dependency change reuse already-downloaded or built packages instead of fetching everything again; this matters most for GDAL, which compiles from source:

```dockerfile
RUN --mount=type=cache,target=/root/.cache/pip pip install -r /tmp/requirements.txt
RUN --mount=type=cache,target=/root/.npm npm ci
```

And fold the permission fix into the copy, removing the `chmod -R` layer that duplicates the code layer:

```dockerfile
COPY --chown=1001:0 --chmod=775 . /app/backend
```

**Before adopting:** both need a newer Dockerfile syntax. Podman and Docker (BuildKit) handle it, but the OpenShift `Docker` strategy builds in `openshift/*.bc.yaml` must be checked first. An older buildah fails the build rather than ignoring the flag.

## Proposed: dependency base images for OpenShift/CI

OpenShift starts every build from scratch with no layer cache, so every PR build reinstalls the OS packages and all Python/npm dependencies.

- Build `gwells-backend-deps` and `gwells-frontend-deps` only when `requirements.txt` or `package-lock.json` changes, tagged with a hash of that file, and push them to the ImageStream.
- The app Dockerfiles then start `FROM gwells-backend-deps:<hash>` and only copy code.
- Payoff: CI builds go from minutes to seconds.
- Cost: changes to `Jenkinsfile.ocp4` and the BuildConfigs, plus pruning old `-deps` tags.

## Proposed: live reload in local containers

`podman compose up --build` rebuilds images once at start; it does not watch files.

- **Frontend:** already reloads live. The source is bind-mounted and Vite polls it (`VITE_USE_POLLING`).
- **Backend:** code is copied into the image and Django runs with `--noreload` (for debugpy), so edits need `./STARTUP.sh` again.
- Options:
  - **`develop.watch` in `docker-compose.yml` with `podman compose watch`:** use `action: sync+restart` for `app/backend` and `action: rebuild` for `requirements.txt`. Restarts keep the debugger port stable.
  - **Bind-mount `app/backend` and drop `--noreload`:** simplest, but the debugger loses its session on every reload, and the mount hides the image's `staticfiles` unless that gets its own volume.
