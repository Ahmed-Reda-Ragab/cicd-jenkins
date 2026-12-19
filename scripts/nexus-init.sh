#!/usr/bin/env bash
# Configures a fresh Nexus 3 through its REST API:
#   1. sets a new admin password (read from the environment, never stored in the repo)
#   2. enables the "Docker Bearer Token" realm
#   3. creates the hosted Docker repository "docker-hosted" with an HTTP connector on port 5000
#   4. creates a least-privilege user for Jenkins (can only use docker-hosted)
#
# Required environment variables (put them in a local .env, which is git-ignored):
#   NEXUS_NEW_ADMIN_PASSWORD   new password for the "admin" user
#   NEXUS_CI_PASSWORD          password for the new "jenkins-ci" user
# Optional:
#   NEXUS_URL (default http://localhost:8081)   NEXUS_CONTAINER (default nexus)
#
# NOTE: you can do the same steps by hand in the Nexus UI (see docs/GUIDE_AR.md, step 5).
set -euo pipefail

NEXUS_URL="${NEXUS_URL:-http://localhost:8081}"
NEXUS_CONTAINER="${NEXUS_CONTAINER:-nexus}"
: "${NEXUS_NEW_ADMIN_PASSWORD:?Set NEXUS_NEW_ADMIN_PASSWORD}"
: "${NEXUS_CI_PASSWORD:?Set NEXUS_CI_PASSWORD}"

echo "Waiting for Nexus at $NEXUS_URL (first start takes 2-3 minutes)..."
for _ in $(seq 1 60); do
  if curl -fsS "$NEXUS_URL/service/rest/v1/status" >/dev/null 2>&1; then break; fi
  sleep 5
done
curl -fsS "$NEXUS_URL/service/rest/v1/status" >/dev/null || { echo "Nexus did not become ready" >&2; exit 1; }

# Current admin password: the generated one on first run, otherwise the one we already set.
if INITIAL_PASS="$(docker exec "$NEXUS_CONTAINER" cat /nexus-data/admin.password 2>/dev/null)"; then
  echo "First run detected: changing the initial admin password"
  curl -fsS -u "admin:${INITIAL_PASS}" -X PUT \
    -H 'Content-Type: text/plain' --data "$NEXUS_NEW_ADMIN_PASSWORD" \
    "$NEXUS_URL/service/rest/v1/security/users/admin/change-password"
fi
AUTH="admin:${NEXUS_NEW_ADMIN_PASSWORD}"

echo "Enabling Docker Bearer Token realm"
CURRENT_REALMS="$(curl -fsS -u "$AUTH" "$NEXUS_URL/service/rest/v1/security/realms/active")"
NEW_REALMS="$(CURRENT_REALMS="$CURRENT_REALMS" python3 -c '
import json, os
realms = json.loads(os.environ["CURRENT_REALMS"])
if "DockerToken" not in realms:
    realms.append("DockerToken")
print(json.dumps(realms))
')"
curl -fsS -u "$AUTH" -X PUT -H 'Content-Type: application/json' \
  --data "$NEW_REALMS" "$NEXUS_URL/service/rest/v1/security/realms/active"

echo "Creating docker-hosted repository (HTTP port 5000)"
STATUS="$(curl -s -o /dev/null -w '%{http_code}' -u "$AUTH" "$NEXUS_URL/service/rest/v1/repositories/docker-hosted")"
if [[ "$STATUS" == "200" ]]; then
  echo "  already exists, skipping"
else
  curl -fsS -u "$AUTH" -X POST -H 'Content-Type: application/json' \
    "$NEXUS_URL/service/rest/v1/repositories/docker/hosted" --data '{
      "name": "docker-hosted",
      "online": true,
      "storage": { "blobStoreName": "default", "strictContentTypeValidation": true, "writePolicy": "allow" },
      "docker": { "v1Enabled": false, "forceBasicAuth": true, "httpPort": 5000 }
    }'
fi

echo "Creating role + user for Jenkins"
if [[ "$(curl -s -o /dev/null -w '%{http_code}' -u "$AUTH" "$NEXUS_URL/service/rest/v1/security/roles/docker-pusher")" != "200" ]]; then
  curl -fsS -u "$AUTH" -X POST -H 'Content-Type: application/json' \
    "$NEXUS_URL/service/rest/v1/security/roles" --data '{
      "id": "docker-pusher",
      "name": "docker-pusher",
      "description": "Push/pull images in docker-hosted",
      "privileges": ["nx-repository-view-docker-docker-hosted-*"],
      "roles": []
    }'
fi
if curl -fsS -u "$AUTH" "$NEXUS_URL/service/rest/v1/security/users?userId=jenkins-ci" | grep -q '"userId"'; then
  echo "  user jenkins-ci already exists, skipping"
else
  PAYLOAD="$(NEXUS_CI_PASSWORD="$NEXUS_CI_PASSWORD" python3 -c '
import json, os
print(json.dumps({
  "userId": "jenkins-ci", "firstName": "Jenkins", "lastName": "CI",
  "emailAddress": "jenkins-ci@example.com", "password": os.environ["NEXUS_CI_PASSWORD"],
  "status": "active", "roles": ["docker-pusher"]
}))')"
  curl -fsS -u "$AUTH" -X POST -H 'Content-Type: application/json' \
    "$NEXUS_URL/service/rest/v1/security/users" --data "$PAYLOAD"
fi

echo
echo "Done. Docker registry: localhost:5000   Jenkins credential user: jenkins-ci"
