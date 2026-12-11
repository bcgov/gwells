# Groundwater Wells and Aquifers (GWELLS)

[![img](https://img.shields.io/badge/Lifecycle-Stable-97ca00)](https://github.com/bcgov/repomountie/blob/master/doc/lifecycle-badges.md)

<https://apps.nrs.gov.bc.ca/gwells/>

## Introduction

The Ministry of Environment receives and processes groundwater data and information related to the construction, alteration and decommissioning of groundwater wells. Well construction and reporting requirements are regulated under the Water Sustainability Act and Groundwater Protection Regulation. The information collected and stored is used by government and other users to help inform decisions related to the management of the groundwater resource in B.C.

GWELLS, the new groundwater data repository, aims to improve the user experience when submitting and searching for well information, to improve the quality of the data being submitted, and to improve the overall functionality of the system to meet user and regulatory requirements.

The application is being developed as an open source solution.

## Table of Contents

1. [Using the GWELLS API](#using-the-gwells-api)
1. [DataBC Export](#databc-export)
1. [Developing GWELLS](#developing-gwells)
   - [Setup Prerequisites](#setup-prerequisites)
   - [Running the GWELLS application locally](#running-the-gwells-application-locally)
   - [Authentication](#authentication)
   - [Running tests](#running-tests)
   - [Making pull requests](#making-pull-requests)
1. [Architecture](#architecture)
1. [Contributing](#contributing)
   - [Code With Us](#code-with-us)
1. [License](#license)

## Using the GWELLS API

GWELLS maintains a REST API where public data relating to wells is made available for other applications and services.

Our Swagger documentation is available at <https://apps.nrs.gov.bc.ca/gwells/api/>. Some examples of GWELLS endpoints:

Wells:

```sh
# all wells (paginated)
curl https://apps.nrs.gov.bc.ca/gwells/api/v1/wells

# all wells in an area bounded by sw_lat, sw_long, ne_lat, and ne_long
curl https://apps.nrs.gov.bc.ca/gwells/api/v1/wells?sw_lat=51.599253&sw_long=-128.220340&ne_lat=52.108192&ne_long=-127.150547
```

Aquifers:

```sh
# all aquifers
curl https://apps.nrs.gov.bc.ca/gwells/api/v1/aquifers
```

See the [Swagger documentation](https://apps.nrs.gov.bc.ca/gwells/api/) for more examples.

## DataBC Export

GWELLS Api is used by DataBC to export model information and provide well information on the DataBC website.

The command located in app/backend/gwells/management/commands/export_databc.py is used to pull data from the gwells database and export it for consumption in DataBC.

If a new field(s) are needed for export, this export_databc.py has raw sql queries that need to be updated with the required fields. Descriptions are also needed for the swagger documentation that are pulled from the db_comment fields in the django models. Both the raw sql queries and the db_comment field on the model need to be updated for new fields.

## Developing GWELLS

### Setup Prerequisites

**Software Requirements**

- Docker Desktop
- Node

**Actions to take**:

- [Connecting to Minio](#connecting-to-minio)
- [CSSO Authentication](#authentication)

### Connecting to Minio

For gwells to interact with your local instance of Min.IO, add the following settings to your local machines `HOSTS` file:

```bash
127.0.0.2 minio-public
127.0.0.3 minio-private
```

Then add 127.0.0.2 and 127.0.0.3 as loopback aliases. On Mac, the commands are:

```bash
sudo ifconfig lo0 alias 127.0.0.2 up
sudo ifconfig lo0 alias 127.0.0.3 up
```

This temporarily adds the address (until the computer is shutdown). The loopback aliases can be added on startup using a LaunchDaemon; many tutorials are available online.

### Authentication

Some GWELLS pages (submitting new well reports, adding or editing aquifers, or adding or editing qualified well drillers to the registry) require authentication. Authentication uses the Province's Single Sign-On system. A GWELLS team member can request access for collaborators if needed.

### Running the GWELLS application locally

1. Clone the [GWELLS repository](https://help.github.com/en/articles/cloning-a-repository)
2. In the root folder copy .env.template and create .env with the variables from OpenShift
3. Then, run the application with Docker `docker-compose up -d`

### Running GWELLS locally with a connection to Staging's Database

To have a more complete dataset while running locally, you can opt to point the backend at GWELLS' staging database **while using the BC Government VPN**. This will provide a more robust dataset for debugging or feature testing.

1. Duplicate `.env.template` and rename the new file as `.env.test`

2. Using the database secrets from GWELLS' staging namespace on OpenShift, replace the variables in your new `.env.test` file. You'll need to change `ENVIRONMENT` to 'test' as well.

   Note: to get the `GWELLS_SERVICE_HOST` and `GWELLS_SERVICE_PORT`, use the `oc` CLI and login to GWELLS' test namespace; run the following command to view the `TransportServer` for the staging database:

   ```bash
   oc project 26e83e-test

   oc -n 26e83e-test get ts
   ```

   This should print out a `VIRTUALSERVERADDRESS` (the `GWELLS_SERVICE_HOST`) and a `VIRTUALSERVERPORT` (the `GWELLS_SERVICE_PORT`)

   ```bash
   NAME              VIRTUALSERVERADDRESS   VIRTUALSERVERPORT   POOL          POOLPORT   IPAMLABEL   IPAMVSADDRESS   STATUS   AGE
   yourservice-tsc   142.34.194.68          65555               yourservice   8000                   None            Ok       21d
   ```

   Your `.env.test` file should look something like this:

   ```bash
   # .env for test environment
   ENVIRONMENT=test
   DATABASE_USER=<db-user>
   DATABASE_PASSWORD=<db-password>
   GWELLS_SERVICE_HOST=142.34.194.68
   GWELLS_SERVICE_PORT=<port-number>
   ```

3. Once `.env.test` has the proper environment variables, run the `docker-compose up` command with the `--env-file` flag:

   ```bash
   docker-compose --env-file ./.env.test up
   ```

You should now have a local build with a backend that points to staging's database. **Be mindful when saving or changing data to the staging database**.

If you're encountering any issues with the build, ensure that your VPN is connected and working properly.

> Minio doesn't download while connected using the VPN. This is a known issue.

### Running GWELLS in Debug Mode

The backend container runs Django under [debugpy](https://github.com/microsoft/debugpy), listening on `localhost:5678` (`API_DEBUG_PORT`). `.vscode/launch.json` has ready-made configurations; VS Code will offer the recommended Python/debugpy extensions from `.vscode/extensions.json`.

1. Start the stack: `./STARTUP.sh`
2. In VS Code, open **Run and Debug** and pick one:
   - **Backend: attach (container)**: breakpoints in `app/backend` while the backend runs in its container.
   - **Backend: attach (./STARTUP.sh local backend)**: the same, when the backend runs on your machine instead (`./STARTUP.sh setup-backend` once, then `./STARTUP.sh local backend`).
   - **Frontend: Chrome**: opens `http://localhost:8080/gwells/` with breakpoints in `app/frontend/src`.
   - **Full stack**: the container backend and Chrome together.
3. Press `F5`.

Backend and frontend edits reload on save. `app/backend` is mounted into the backend container, and Django's reloader restarts on edits. The debugger stays attached across reloads (debugpy follows the restarted process), and breakpoints keep working. Changes to `requirements.txt` still need `./STARTUP.sh`. Frontend edits hot-reload through Vite.

If you changed `API_DEBUG_PORT` or `WEB_PORT`, update the ports in `launch.json` to match. [More about debugging in VS Code.](https://code.visualstudio.com/docs/editor/debugging)

### Connecting to PGAdmin

> Information in this section reflects docker-compose as of `Nov 8th, 2023`

PG Admin is setup in the `docker-compose up` and requires no additional installations

Steps:

1. Connect to Pgadmin through [localhost](http://localhost:5050)
1. Login using username: `admin@gwells.com`, password: `admin`
1. Right click `Server` -> `Register` -> `Server`
1. Enter any meaningful name in `Name`
1. Under the `Connection` tab supply the following values

| Field               | Value     |
| ------------------- | --------  |
| Host name / address | `db`      |
| Port                | `5432`    |
| Username            | `gwells`  |
| Password            | see .env  |

Visit the following links to browse the API and frontend applications:

- Django REST API development server: <http://localhost:8000/gwells/api/>
- Vite frontend development server: <http://localhost:8080/>

### Import a Shapefile

Single shapefile, with aquifer ID specified in CLI.

```bash
docker-compose exec backend python manage.py import_shapefile 2 aquifers/fixtures/shp/shapefile.zip
```

Bulk import, requires the AQ_NUMBER attribute on each polygon. Requires a folder with shapefiles to be prepared and passed in (zipped or not). Note: if DEBUG=True, all geometries will be uploaded to a random aquifer instead of the one matching its' number, so we can test locally with a development database.

```bash
mkdir app/backend/bulk
mv DATABC_EXPORT_FILE.zip app/backend/bulk/

docker-compose exec backend python manage.py import_bulk_shapefile bulk
```

### Importing Licences

To download new licence data from DataBC and merge it into your DB, do

```bash
docker-compose exec backend python manage.py import_licences
```

There is a cronjob on OpenShift which pulls in license data from the Water Rights Licences dataset in the BC Data Catologue every morning. Import_licences.py then empties and rebuilds the well_licences table in the db.

## Architecture

GWELLS uses PostgreSQL (with PostGIS), Django REST Framework, and Vue.js. We also use both AWS S3 and a self-hosted Minio service for storing documents.

Our production and staging environments run on an OpenShift container platform cluster. OpenShift templates for services are located in the `openshift/` folder, along with more information about dev and staging environments on our cluster.

![GWELLS container diagram](pics/container_diagram.png)

### Local containers

What `docker-compose.yml` runs. `./STARTUP.sh` starts everything except the optional `caddy` and `pgadmin`.

```mermaid
flowchart LR
  browser([Browser])

  subgraph gwells-network
    frontend["frontend<br/>Vite dev server, bind-mounts app/frontend<br/>:8080"]
    caddy["caddy (optional, profile caddy)<br/>production build of the Vue app<br/>:8080"]
    backend["backend<br/>Django REST API + admin, debugpy<br/>:8000, debug :5678"]
    db[("db<br/>PostgreSQL 14 + PostGIS<br/>:5432")]
    tileserv["tileserv<br/>pg_tileserv vector map tiles<br/>:7800"]
    minioPub[("minio-public<br/>public documents (S3)<br/>:9000, console :9001")]
    minioPriv[("minio-private<br/>private documents (S3)<br/>:9100, console :9101")]
    keycloak["keycloak<br/>local sign-in, realm standard<br/>:8081"]
    pgadmin["pgadmin (optional)<br/>:5050"]
  end

  browser -->|app| frontend
  browser -.->|app| caddy
  browser -->|/gwells/api/v2| backend
  browser -->|map tiles| tileserv
  browser -->|sign in| keycloak

  caddy -.->|proxies API| backend
  caddy -.->|proxies tiles| tileserv
  backend -->|Django ORM| db
  backend -->|documents| minioPub
  backend -->|documents| minioPriv
  backend -.->|realm public key at startup| keycloak
  tileserv -->|ftw_reader| db
  pgadmin --> db
```

## Contributing

Government employees, the public and members of the private sector are encouraged to contribute. Please read and follow our [Code of Conduct](https://github.com/bcgov/gwells/blob/master/CODE_OF_CONDUCT.md).

All contributors retain original copyright, but are granting a world-wide, royalty-free, perpetual, irrevocable, non-exclusive, transferable license to all users. This project is covered by an [Apache v2.0 license](https://github.com/bcgov/gwells/blob/master/LICENSE).

### Code With Us

Many of our features have been developed by members of the community. Check the [BC Developer Exchange website](https://bcdevexchange.org/), where paid opportunities to build features for GWELLS and other applications are posted.

## License

Code released under the [Apache License, Version 2.0](https://github.com/bcgov/gwells/blob/master/LICENSE).

## Additional Documentation

More documentation for the repository can be found in the following places

- [Frontend](/app/frontend/README.md)
- [OpenShift](/openshift/README.md)
- [Docker image layer caching](/DOCKER_CACHING.md)

## New pipeline deployment instructions

### Dev Environment

A push to `main` (a merged PR) builds the images in the tools namespace, and dev redeploys from them. The `openshift-build` GitHub Actions workflow (`.github/workflows/openshift-build.yaml`) starts the OpenShift builds for `gwells-backend-deps`, `gwells-backend`, `gwells-frontend`, `gwells-pg14` and `gwells-minio`, each only when its source changed since its last good build (so the dev database restarts only when `app/database` changes). A newer push cancels builds of the same image still in progress, and the results are posted as a comment on the merged PR. Run it by hand from the Actions tab, with `force` listing images to rebuild anyway (or `all`). See [DOCKER_CACHING.md](/DOCKER_CACHING.md#backend-dependency-image).

#### Setup

1. In the tools namespace: `oc apply -f openshift/github-actions.tools.rbac.yaml` (a service account that may only start, follow and cancel those builds).
2. Add repository secrets (Settings → Secrets and variables → Actions):
   - `OPENSHIFT_SERVER`: `https://api.silver.devops.gov.bc.ca:6443`
   - `OPENSHIFT_TOKEN`: `oc -n 26e83e-tools get secret github-actions-token -o jsonpath='{.data.token}' | base64 -d`
3. Apply the BuildConfigs, which no longer have webhook or ConfigChange triggers: `openshift/gwells-backend.tools.bc.yaml`, `gwells-frontend.tools.bc.yaml`, `pg14.tools.bc.yaml`, and `gwells-minio.tools.bc.yaml`. The first workflow run afterwards builds every image once.
4. Delete the old OpenShift build webhooks in the GitHub repository settings (Settings → Webhooks, URLs like `https://api.silver.devops.gov.bc.ca:6443/apis/build.openshift.io/v1/namespaces/26e83e-tools/buildconfigs/gwells-frontend/webhooks/<<SECRET KEY>>/github`), and the `github-build-webhook` secret in the tools namespace, which no BuildConfig uses any more.

### Deploy to TEST/PROD

Builds only write tags that dev follows: `gwells-backend:latest` and `gwells-frontend:latest`, and `:dev` for `gwells-pg14` and `gwells-minio`. Test and prod follow `:test` and `:prod` for the backend and frontend (prod's frontend still follows `gwells-application:prod`). For pg14 and MinIO, test and prod still follow `:latest`, which no builds write to any more. The tile cache is the exception: its BuildConfig (not in the workflow) rebuilds `nginx-tilecache:latest` on nginx base image security patches, and every environment runs `:latest`. They are to move to `:test` and `:prod`, and those tags already point at the images test runs. An image reaches test or prod only when its tag is moved, by a promotion pipeline or by hand, for example `oc tag -n 26e83e-tools gwells-minio:dev gwells-minio:test`. The deployment templates in `openshift/` take a required `IMAGE_TAG` parameter for this.

#### Steps to promote the current release in DEV to TEST:

1. Login to OpenShift

2. Navigate to '26e83e-tools' in projects
   ![alt text](pics/image.png)

3. Make sure you are in the administrator view
   ![alt text](pics/image-1.png)

4. Once the frontend and backend builds are complete navigate to Pipelines -> Pipelines
   ![alt text](pics/image-11.png)

5. Then select 'promote-to-test'
   ![alt text](pics/image-12.png)

6. Finally Select Actions -> Start
   ![alt text](pics/image-13.png)

7. The frontend and backend will then deploy to the test environment

#### Steps to promote the current TEST into PROD:

1. Login to OpenShift

2. Navigate to '26e83e-tools' in projects
   ![alt text](pics/image.png)

3. Make sure you are in the administrator view
   ![alt text](pics/image-1.png)

4. Once the frontend and backend builds are complete navigate to Pipelines -> Pipelines
   ![alt text](pics/image-11.png)

5. Then select 'promote-to-prod'
   ![alt text](pics/image-15.png)

6. Finally Select Actions -> Start
   ![alt text](pics/image-13.png)

7. The frontend and backend will then deploy to the prod environment

#### Steps to generate the well export files:

Local:

1. Start the application locally with Docker.

2. Open the terminal of the gwells-backend container.

3. Run `python3 manage.py export`.

OpenShift:

1. Copy the login command to your terminal and switch to the test or prod project.

2. On the OpenShift website, find the name of the running gwells-backend pod.

3. In your terminal, run `oc debug [pod]`. This creates a new debug pod running the same code. If you try to export from the initial pod, it runs out of memory and crashes.

4. Run `python3 manage.py export`.

5. When the export finishes, run `exit` to terminate the debug pod.
