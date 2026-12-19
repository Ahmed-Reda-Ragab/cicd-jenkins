#!/usr/bin/env bash
set -euo pipefail

previous_image_file="${WORKSPACE}/.previous-frontend-image.txt"
if [[ ! -s "$previous_image_file" ]]; then
  echo "Rollback skipped: no previous frontend image" >&2
  exit 0
fi

export FRONTEND_IMAGE="$(cat "$previous_image_file")"
trap 'docker logout "$REGISTRY" || true' EXIT
echo "$NEXUS_CREDS_PSW" | docker login "$REGISTRY" -u "$NEXUS_CREDS_USR" --password-stdin
docker compose -f frontend/compose.yml pull frontend
docker compose -f frontend/compose.yml up -d frontend
