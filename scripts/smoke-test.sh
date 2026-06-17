#!/usr/bin/env bash
# Smoke test: start krb5 container, verify services are running.
set -euo pipefail

IMAGE="${1:-}"
if [ -z "$IMAGE" ]; then
    echo "Usage: $0 <docker-image>"
    exit 1
fi

CONTAINER="krb5-smoke-$$"
cleanup() { docker rm -f "$CONTAINER" 2>/dev/null || true; }
trap cleanup EXIT

echo "=== Starting container: $IMAGE ==="
docker run -d --name "$CONTAINER" \
    -e KRB5_REALM=SMOKE.TEST \
    -e KRB5_KDC=localhost \
    -p 10088:88 -p 10749:749 \
    "$IMAGE"

# Wait for krb5kdc + kadmind to come up
for i in $(seq 1 20); do
    if docker exec "$CONTAINER" sh -c 'netstat -tlnp 2>/dev/null | grep -q ":88 "' 2>/dev/null; then
        echo "=== KDC is ready ==="
        break
    fi
    sleep 2
done

echo "=== Checking services ==="
docker exec "$CONTAINER" sh -c 'netstat -tlnp 2>/dev/null || ss -tlnp 2>/dev/null || cat /proc/net/tcp'

echo "=== Testing kadmin.local ==="
docker exec "$CONTAINER" kadmin.local -q "listprincs" 2>&1

echo "=== SMOKE TEST PASSED ==="
