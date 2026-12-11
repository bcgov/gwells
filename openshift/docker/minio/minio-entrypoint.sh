#!/bin/sh
#    Licensed under the Apache License, Version 2.0 (the "License");
#    you may not use this file except in compliance with the License.
#    You may obtain a copy of the License at
#
#        http://www.apache.org/licenses/LICENSE-2.0
#
#    Unless required by applicable law or agreed to in writing, software
#    distributed under the License is distributed on an "AS IS" BASIS,
#    WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
#    See the License for the specific language governing permissions and
#    limitations under the License.

# This script is used in the gwells-minio DC

# Volumes created by the old MinIO (2020) use the legacy "fs" format, which
# current servers refuse to start on. If the volume holds no objects, move the
# old metadata aside so the server can start fresh; never touch real data.
FORMAT_FILE="$MINIO_DATA_DIR/.minio.sys/format.json"

# The base image has no grep/find, so walk the tree with shell builtins only.
has_files() {
  for entry in "$1"/* "$1"/.[!.]*; do
    case "$entry" in "$MINIO_DATA_DIR"/.minio.sys*) continue ;; esac
    if [ -f "$entry" ]; then return 0; fi
    if [ -d "$entry" ] && has_files "$entry"; then return 0; fi
  done
  return 1
}

if [ -f "$FORMAT_FILE" ]; then
  FORMAT_JSON=$(head -c 4096 "$FORMAT_FILE")
  case "$FORMAT_JSON" in
    *'"format":"fs"'*)
      if has_files "$MINIO_DATA_DIR"; then
        echo "Legacy MinIO fs-format data with objects found in $MINIO_DATA_DIR; migrate it by hand (mc mirror) before starting this image." >&2
        exit 1
      fi
      LEGACY_DIR="$MINIO_DATA_DIR/.minio.sys.legacy-fs-$(date +%Y%m%d%H%M%S)"
      echo "Moving empty legacy fs-format metadata to $LEGACY_DIR"
      mv "$MINIO_DATA_DIR/.minio.sys" "$LEGACY_DIR"
      ;;
  esac
fi

mkdir -p $MINIO_DATA_DIR/aquifer-docs
mkdir -p $MINIO_DATA_DIR/driller-docs
mkdir -p $MINIO_DATA_DIR/gwells
mkdir -p $MINIO_DATA_DIR/well-docs
mkdir -p $MINIO_DATA_DIR/gwells-docs

/usr/bin/docker-entrypoint.sh $@
