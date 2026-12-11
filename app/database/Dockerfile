# OpenShift and Intel machines build from postgis/postgis, which is amd64 only. On ARM
# (Apple silicon), STARTUP.sh passes imresamu/postgis: the same PostgreSQL 14 and
# PostGIS 3.5, built for arm64 as well.
ARG BASE_IMAGE=postgis/postgis:14-3.5-alpine
FROM ${BASE_IMAGE}

COPY ./initdb.sh /docker-entrypoint-initdb.d/init-user-db.sh
RUN chmod +x /docker-entrypoint-initdb.d/init-user-db.sh
