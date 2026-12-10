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

## Measured on OpenShift

Tried in `aaf06a-test` (Silver, OpenShift 4.18, Docker-strategy binary builds, 500m CPU) on 2026-12-09:

| Build | Time |
|---|---|
| Backend, current Dockerfile | 132 s |
| Backend again after a one-line code change | 153 s (no cached layers) |
| Backend with cache mounts, run twice | 129 s / 130 s (same 139 pip downloads both times) |
| Backend dependency image (Tier 3) | 177 s, once per `requirements.txt` change |
| Backend app image on top of it, after a code change | 19-20 s |
| Frontend, current Dockerfile (`npm ci`) | 59 s |

The current backend image is 337 MB (compressed). OpenShift reuses no layers between builds, so a layer order only saves time locally.

## Proposed: cache mounts (BuildKit / buildah)

Let a dependency change reuse already-downloaded or built packages instead of fetching everything again:

```dockerfile
RUN --mount=type=cache,target=/root/.cache/pip pip install -r /tmp/requirements.txt
RUN --mount=type=cache,target=/root/.npm npm ci
```

- **Locally (podman/Docker):** this helps.
- **On OpenShift:** the builder accepts the syntax but each build pod starts empty, so it gains nothing there.

**Don't** replace the `chmod -R` layer with `COPY --chown=1001:0 --chmod=775`.
- It builds, but `--chmod` only applies to the copied files, so `/app/backend` itself stays `drwxr-xr-x` because `WORKDIR` created it.
- OpenShift's random user (group 0) then can't create files there.

## Proposed: dependency base images (biggest win on OpenShift)

Split the backend into two images:

- **`Dockerfile.deps`:** today's build stage plus the runtime OS packages and `/opt/venv`, and nothing else.
  - Its build context is only `requirements.txt`.
  - Tag it with a hash of `Dockerfile.deps` + `requirements.txt` (e.g. `gwells-backend-deps:c2a2717a39a4`).
  - Build it only when that tag doesn't exist yet.
- **`Dockerfile`:** `ARG DEPS_IMAGE` / `FROM ${DEPS_IMAGE}`, then copy the code, set permissions, `USER 1001`.
  - In a BuildConfig, set `dockerStrategy.from` to the deps `ImageStreamTag`; OpenShift replaces the `FROM` with it.
  - Locally, pass `--build-arg DEPS_IMAGE=...`.

Measured result: code-only backend builds drop from about 150 s to about 20 s. The same split would work for the frontend's `node_modules`, but `npm ci` already takes only about 5 s of its 59 s build, so it isn't worth it.

Cost:
- Whatever runs the builds has to compute the hash, build the deps image when it's missing, and prune old deps tags.
- Two Dockerfiles to keep in sync for the backend.

## Proposed: live reload in local containers

`podman compose up --build` rebuilds images once at start; it does not watch files.

- **Frontend:** already reloads live. The source is bind-mounted and Vite polls it (`VITE_USE_POLLING`).
- **Backend:** code is copied into the image and Django runs with `--noreload` (for debugpy), so edits need `./STARTUP.sh` again.
- Options:
  - **`develop.watch` in `docker-compose.yml` with `podman compose watch`:** use `action: sync+restart` for `app/backend` and `action: rebuild` for `requirements.txt`. Restarts keep the debugger port stable.
  - **Bind-mount `app/backend` and drop `--noreload`:** simplest, but the debugger loses its session on every reload, and the mount hides the image's `staticfiles` unless that gets its own volume.
