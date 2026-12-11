# OpenShift 4 Deployment

## Using Openshift Templates

For most deployments we have created templates, to use type this command in your cli with the approriate parameters and deployment template file name.

```
oc process -f <file name>.yaml -p PARAM1=VALUE1 -p PARAM2=VALUE2 | oc apply -f -
```

## Base images

### Python

The backend builds in two steps so pushes don't reinstall GDAL and the Python packages every time:

- `gwells-backend-deps` (`app/backend/Dockerfile.deps`): OS packages and the Python venv.
- `gwells-backend` (`app/backend/Dockerfile`): the code on top of it.

Both are in `gwells-backend.tools.bc.yaml`. The `openshift-build` GitHub Actions workflow starts them, like every image built in the tools namespace, on pushes to `main` that change their source (the deps image only when `Dockerfile.deps` or `requirements.txt` changed). It logs in as the service account in `github-actions.tools.rbac.yaml`. By hand: `oc -n 26e83e-tools start-build gwells-backend-deps`, then `gwells-backend`. See [DOCKER_CACHING.md](../DOCKER_CACHING.md#backend-dependency-image).

### PostgreSQL/PostGIS

GWELLS uses PostgreSQL with the PostGIS extension. Import the Crunchy Data PostGIS image with `oc import-image --from=crunchydata/crunchy-postgres-gis:centos7-12.5-3.0-4.5.1` (check the repository at <https://hub.docker.com/r/crunchydata/crunchy-postgres-gis/>
for an appropriate tag).

Use `oc tag -n 26e83e-tools crunchy-postgres-gis:centos7-12.5-3.0-4.5.1 26e83e-dev:crunchy-postgres-gis:centos7-12.5-3.0-4.5.1` to copy the image into the dev, test and prod namespaces (note the `26e83e-dev` image namespace in the second argument - repeat for dev, test and prod).  This procedure allows importing a new version of the database image into the tools namespace without affecting existing environments, and then progressively testing it on dev and test before making it available to production.

### Minio

Import the minio image into the tools repo using `oc import-image --from=minio/minio` (check <https://hub.docker.com/r/minio/minio/>). At this time the image need only be available in the tools namespace.

### pg_tileserv

Import the pg_tileserv image into the tools repo using `oc import-image --from=pramsey/pg_tileserv` (check <https://hub.docker.com/r/pramsey/pg_tileserv/> for the most up to date tag). At this time the image need only be available in the tools namespace.

## image-puller roles

The dev, test and prod namespace service accounts will need image pull roles.
Use `oc -n 26e83e-tools policy add-role-to-group system:image-puller system:serviceaccounts:26e83e-dev` (note namespace at end- repeat for test and prod).

## Secrets / ConfigMaps

The following secrets / configmaps need to be deployed to each environment namespace (dev/test/prod):
| name | kind |
| gwells-django-secrets| Secret |
| gwells-database-secrets | Secret |
| gwells-e-licensing-secrets| Secret |
| gwells-minio-secrets | Secret |
| gwells-global-config | ConfigMap |

These objects hold base/default config for each namespace.

## NetworkSecurityPolicies

We need to create NetworkSecurityPolicy objects to define the rules for external and internal network communication.

As a short term fix (for migration), there are NetworkSecurityPolicies that mimic the OCP3 cluster.

```
oc apply -f openshift/ocp4/jenkins/jenkins.nsp.yaml -p NAMESPACE=<namespace> | oc apply -n <namespace> -f -
```

## Backup jobs

Unlike OCP3, where an NFS storage volume had to be manually provisioned, we can self-provision backup storage using the storage class `netapp-file-backup`.  The Jenkinsfile has been updated to provision a volume for the minio and postgres backups to write to.
