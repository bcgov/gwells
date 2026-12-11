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

- **Backend**: two images (see [Backend dependency image](#backend-dependency-image)).
  - `app/backend/Dockerfile.deps` builds the OS packages and the Python venv. Its `build` stage (`python:3.11.18-trixie`) has the compilers and `libgdal-dev` and installs `requirements.txt` into `/opt/venv`. Its runtime stage (`python:3.11.18-slim-trixie`) keeps only that venv plus `gdal-bin` and `postgresql-client`.
  - `app/backend/Dockerfile` adds the code on top of it. A code edit rebuilds in a few seconds.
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
| Backend dependency image (`Dockerfile.deps`) | 169-177 s, once per `requirements.txt` change |
| Backend app image on top of it, after a code change | 15-26 s |
| Backend app image when the deps files no longer match | fails after 14 s, "Rebuild it" |
| Frontend, current Dockerfile (`npm ci`) | 59 s |

The backend image is 337 MB (compressed). OpenShift reuses no layers between builds, so a layer order only saves time locally; the dependency image is what makes OpenShift code builds fast.

## Backend dependency image

The slow part of the backend build (OS packages, compiling the Python packages) lives in its own image, so code-only builds skip it everywhere, including on OpenShift.

```mermaid
flowchart TB
  subgraph src["app/backend"]
    depsfiles["Dockerfile.deps<br/>requirements.txt"]
    code["Dockerfile<br/>code"]
  end

  subgraph local["Locally: ./STARTUP.sh"]
    hash{"gwells-backend-deps:&lt;hash&gt;<br/>exists?"}
    depsbuild["podman compose --profile build<br/>build backend-deps"]
    depsimg[("gwells-backend-deps:&lt;hash&gt;<br/>+ :latest")]
    appbuild["podman compose up --build<br/>FROM deps image + code"]
    appimg[("gwells-backend")]
    hash -- no --> depsbuild --> depsimg
    hash -- yes --> depsimg
    depsimg --> appbuild --> appimg
  end

  subgraph gha["GitHub Actions: openshift-build.yaml, on push to main"]
    depsjob{"backend-deps job:<br/>source changed since<br/>last good build?"}
    appjob{"backend job: app/backend changed<br/>or deps rebuilt? waits for<br/>any running deps build"}
    otherjobs{"frontend, database,<br/>minio jobs: source changed<br/>since last good build?"}
    report["report job:<br/>comment on the merged PR"]
    depsjob --> appjob
    appjob --> report
    otherjobs --> report
    depsjob --> report
  end

  subgraph ocp["OpenShift: 26e83e-tools"]
    depsbc["BuildConfig gwells-backend-deps<br/>Dockerfile.deps, ~3 min"]
    depsist[("gwells-backend-deps:latest")]
    appbc["BuildConfig gwells-backend<br/>dockerStrategy.from = deps, ~20 s"]
    appist[("gwells-backend:latest")]
    otherbc["BuildConfigs gwells-frontend,<br/>gwells-pg14, gwells-minio"]
    otherist[("gwells-frontend:latest,<br/>pg14 and minio :dev")]
    deploy["Deployments"]
    depsbc --> depsist -- from --> appbc --> appist --> deploy
    otherbc --> otherist --> deploy
  end

  depsfiles -. hashed .-> hash
  depsfiles -. hashed .-> depsjob
  code -.-> appbuild
  depsjob -- "yes: oc start-build" --> depsbc
  appjob -- "yes: oc start-build" --> appbc
  otherjobs -- "yes: oc start-build" --> otherbc
```

- **`app/backend/Dockerfile.deps`:** OS packages and `/opt/venv`, no code. It records the sha256 of `Dockerfile.deps` + `requirements.txt` in `/opt/venv/deps.sha256`.
  - OpenShift rewrites `Dockerfile.deps` (adding `ENV`/`LABEL` lines) before it builds, so on OpenShift the workflow script hashes the committed files and passes `--build-arg DEPS_HASH`. Local builds hash their own copy.
- **`app/backend/Dockerfile`:** `ARG DEPS_IMAGE` / `FROM ${DEPS_IMAGE}`, then the code, permissions and `USER 1001`.
  - Its first step hashes its own `Dockerfile.deps` + `requirements.txt` and fails with "Rebuild it: ..." if that doesn't match the deps image, so a stale deps image can't ship.

**Locally** (`./STARTUP.sh`):
- It tags the deps image with a hash of `Dockerfile.deps` + `requirements.txt` (`gwells-backend-deps:<hash>`) and builds it only if that tag doesn't exist yet (`podman compose --profile build build backend-deps`).
- It also tags the image `gwells-backend-deps:latest` so plain `podman compose up --build backend` works.
- Because the tag is content-addressed, every checkout on the machine shares one deps image.
- Old tags pile up; remove them with `podman image prune` or `podman rmi gwells-backend-deps:<old-hash>`.

**On OpenShift**, every image is built the same way: the `openshift-build` GitHub Actions workflow (`.github/workflows/openshift-build.yaml`, logic in `.github/scripts/openshift-build.sh`) runs on each push to `main` and builds an image only when its source changed. The BuildConfigs have no triggers of their own: GitHub webhooks can't filter by path, and a ConfigChange build would record no source hash.

| Job | BuildConfig (file) | Source that triggers a build |
|---|---|---|
| `backend-deps` | `gwells-backend-deps` (`gwells-backend.tools.bc.yaml`) | `app/backend/Dockerfile.deps`, `requirements.txt` |
| `backend` | `gwells-backend` (`gwells-backend.tools.bc.yaml`) | `app/backend`, or a deps rebuild |
| `frontend` | `gwells-frontend` (`gwells-frontend.tools.bc.yaml`) | `app/frontend` |
| `database` | `gwells-pg14` (`pg14.tools.bc.yaml`) | `app/database/Dockerfile`, `initdb.sh` |
| `minio` | `gwells-minio` (`gwells-minio.tools.bc.yaml`) | `openshift/docker/minio` |

The tile cache (`nginx-tilecache`) is not in the workflow. Its BuildConfig keeps its own image trigger, so it rebuilds `nginx-tilecache:latest` (from `nginx.conf` on `main`) whenever the `openshift/nginx:1.24-ubi9` base image gets a security patch, and dev, test and prod all run `:latest`.

- **Change check:** the script hashes the git object ids of those paths at the pushed commit and compares that with the `SOURCE_HASH` of the BuildConfig's last complete build. It builds only if they differ (`oc start-build <bc> -e SOURCE_HASH=<hash> --commit=<sha>`). Because it compares with the last good build rather than the previous commit, a failed or cancelled build is redone by the next push. This matters most for images that redeploy something stateful: the dev database restarts only when `gwells-pg14` really changes.
- **Forcing:** a manual run from the Actions tab takes `force`, a space-separated list of images to rebuild anyway (`deps backend ...`) or `all`.
- **Backend:** runs after `backend-deps`, is forced when deps was rebuilt, and waits for any deps build still running. `dockerStrategy.from` points at `gwells-backend-deps:latest` (OpenShift replaces the `FROM` with it).
- **Superseded builds:** each job is in its own concurrency group, so a newer push cancels the running job of the same image, and the script cancels that BuildConfig's OpenShift builds still in progress before starting a new one.
- **Reporting:** a last job comments on the pull request that was merged with each image's result (built, up-to-date, skipped, failed) and a link to the build logs. Superseded runs don't comment.
- **Access:** the `github-actions` service account (`openshift/github-actions.tools.rbac.yaml`) may only start, follow and cancel those six builds. Its token and the API URL are the `OPENSHIFT_TOKEN` and `OPENSHIFT_SERVER` repository secrets. The job steps are shared in `.github/actions/openshift-build`.
- **First run:** builds made before this workflow have no `SOURCE_HASH`, so the first push after it is set up builds every image once.
- Tried in `aaf06a-test` (for the deps and backend builds) with that Role and token: a first deps build, "up to date" on the same hash, a forced rebuild, a newer backend build cancelling the older one, and the backend waiting for a running deps build.

The same split would work for the frontend's `node_modules`, but `npm ci` already takes only about 5 s of its 59 s build, so it isn't worth it.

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

## Live reload in local containers

`podman compose up --build` rebuilds images once at start; after that, edits reach the running containers through bind mounts.

- **Frontend:** the source is bind-mounted and Vite polls it (`VITE_USE_POLLING`).
- **Backend:** `app/backend` is bind-mounted over the image's copy, and `runserver` keeps Django's reloader. The reloader polls files (`StatReloader`), so macOS file events not reaching the podman VM doesn't matter.
  - `/app/backend/staticfiles` gets its own anonymous volume, so the mount doesn't hide the image's writable directory.
  - debugpy runs the reloader process and attaches itself to each server process it starts. VS Code receives a new child session on every reload, and breakpoints carry over. A reloaded process is debuggable about 2 s after the save.
  - The image still contains the code, so OpenShift and plain `podman run` are unaffected.
  - Changes to `requirements.txt` or `Dockerfile.deps` still need `./STARTUP.sh` (see above).
- `./STARTUP.sh local backend` reloads the same way, without a mount.
