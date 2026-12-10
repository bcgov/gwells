FROM python:3.11

RUN apt -y update && apt -y install git build-essential gdal-bin libgdal-dev postgresql-client

ENV PATH="/usr/bin/python3:${PATH}"

WORKDIR /app/backend

RUN python3 -m pip install --upgrade pip
RUN python3 -m pip install ptvsd debugpy
RUN python3 -m pip install 'setuptools<58.0'

# Dependencies first, so code edits reuse this cached layer.
COPY requirements.txt /app/backend/requirements.txt
RUN python3 -m pip install -r requirements.txt

COPY --chown=1001:0 . /app/backend

RUN chmod -R g=u /app/backend && chmod -R +x /app/backend

RUN mkdir -p /app/backend/staticfiles && \
    chmod -R 777 /app/backend/staticfiles

EXPOSE 8000

USER 1001
