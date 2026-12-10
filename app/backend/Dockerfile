# Layers are ordered from least to most often changed so code edits only
# rebuild the last few. Pin the base tags: the pip gdal package is compiled
# against the OS's libgdal, so the two must move together.

# Build stage: compilers and headers to build Python packages into a venv.
FROM python:3.11.18-trixie AS build

RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential libgdal-dev \
    && rm -rf /var/lib/apt/lists/*

RUN python3 -m venv /opt/venv
ENV PATH="/opt/venv/bin:${PATH}"

RUN pip install --no-cache-dir pip==26.3 'setuptools<58.0' debugpy==1.8.22 ptvsd==4.3.2

COPY requirements.txt /tmp/requirements.txt
RUN pip install --no-cache-dir -r /tmp/requirements.txt

# Runtime stage: only the shared libraries and the venv.
FROM python:3.11.18-slim-trixie

RUN apt-get update \
    && apt-get install -y --no-install-recommends gdal-bin postgresql-client \
    && rm -rf /var/lib/apt/lists/*

COPY --from=build /opt/venv /opt/venv
ENV PATH="/opt/venv/bin:${PATH}"

WORKDIR /app/backend

COPY --chown=1001:0 . /app/backend

RUN chmod -R g=u /app/backend && chmod -R +x /app/backend

RUN mkdir -p /app/backend/staticfiles && \
    chmod -R 777 /app/backend/staticfiles

EXPOSE 8000

USER 1001
