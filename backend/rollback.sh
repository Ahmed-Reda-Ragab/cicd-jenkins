#!/usr/bin/env bash
set -euo pipefail

previous_image_file="${WORKSPACE}/.previous-backend-image.txt"
if [[ ! -s "$previous_image_file" ]]; then
  echo "Rollback skipped: no previous backend image" >&2
  exit 0
fi

export BACKEND_IMAGE="$(cat "$previous_image_file")"
trap 'docker logout "$REGISTRY" || true' EXIT
echo "$NEXUS_CREDS_PSW" | docker login "$REGISTRY" -u "$NEXUS_CREDS_USR" --password-stdin
docker compose -f backend/compose.yml pull backend
docker compose -f backend/compose.yml up -d backend
