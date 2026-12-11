# App image: the code on top of the dependency image built from
# Dockerfile.deps. Locally ./STARTUP.sh builds that image and passes its tag;
# on OpenShift the BuildConfig's dockerStrategy.from replaces this FROM.
ARG DEPS_IMAGE=gwells-backend-deps:latest
FROM ${DEPS_IMAGE}

# Fail fast if the dependency image was built from another Dockerfile.deps or
# requirements.txt.
COPY Dockerfile.deps requirements.txt /tmp/deps/
RUN [ "$(cat /tmp/deps/Dockerfile.deps /tmp/deps/requirements.txt | sha256sum | cut -d' ' -f1)" = "$(cat /opt/venv/deps.sha256)" ] || { \
      echo "Dockerfile.deps or requirements.txt differs from the dependency image." >&2; \
      echo "Rebuild it: ./STARTUP.sh locally; on OpenShift the openshift-build workflow" >&2; \
      echo "builds it first (or: oc start-build gwells-backend-deps)." >&2; \
      exit 1; }

COPY --chown=1001:0 . /app/backend

RUN chmod -R g=u /app/backend && chmod -R +x /app/backend

RUN mkdir -p /app/backend/staticfiles && \
    chmod -R 777 /app/backend/staticfiles

EXPOSE 8000

USER 1001
