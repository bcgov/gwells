# pg_tileserv

GWELLS uses pg_tileserv to render vector tiles for displaying aquifers and wells (currently only for Aquifer search and details pages, not for all GWELLS pages).

https://github.com/CrunchyData/pg_tileserv

## Prerequisites

The pg_tileserv config in pg_tileserv.dc.yaml requires a read only database user. This user should have limited access only to data that can be rendered on the map. In GWELLS, the read only user only has usage and select privileges in the `postgis_ftw` schema, where views can be created to be made available as vector layers. For more info, see openshift/database.deploy.yml and the GWELLS Django migrations where views are created.

### nginx (basic tile cache)

nginx has been deployed as a basic tile cache. Its image, `nginx-tilecache`, is `Dockerfile` here (UBI nginx with `nginx.conf`), built by `nginx-tilecache.tools.bc.yaml`. The `openshift-build` GitHub Actions workflow rebuilds it on pushes to `main` that change `Dockerfile` or `nginx.conf`; by hand: `oc start-build nginx-tilecache -n 26e83e-tools`. The deployment has an image trigger on `nginx-tilecache:${IMAGE_TAG}` (template parameter, default `latest`), so it redeploys when that tag changes.

To update the image, update the image stream then use the template `pg_tileserv.dc.yaml` with cli `oc process -f openshift/pg_tileserv/pg_tileserv.deployment.yaml -p NAME_SUFFIX=-<production, development, or staging> | oc apply -f -`

