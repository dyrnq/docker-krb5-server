#!/usr/bin/env bash
# Smoke test: start krb5 container, verify services + end-to-end auth.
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
    --hostname smoke.test \
    "$IMAGE"

# --- Wait for KDC ---
echo "=== Waiting for KDC (port 88) ==="
for i in $(seq 1 30); do
    if docker exec "$CONTAINER" netstat -tlnp 2>/dev/null | grep -q ':88 '; then
        echo "=== KDC is ready ==="
        break
    fi
    sleep 2
done

# --- Service health ---
echo "=== Port checks ==="
docker exec "$CONTAINER" netstat -tlnp 2>/dev/null | grep -E ':88 |:749 |:464 '

echo "=== kadmin.local listprincs ==="
docker exec "$CONTAINER" kadmin.local -q "listprincs" 2>&1

# --- Create a test service principal + keytab ---
SVC="HTTP/smoke.test"
echo "=== Creating service principal: $SVC ==="
docker exec "$CONTAINER" kadmin.local -q "addprinc -randkey $SVC@SMOKE.TEST" 2>&1
docker exec "$CONTAINER" kadmin.local -q "ktadd -k /tmp/svc.keytab $SVC@SMOKE.TEST" 2>&1

# --- Server-side auth: kinit with keytab ---
echo "=== kinit with keytab (server-side) ==="
docker exec "$CONTAINER" kinit -kt /tmp/svc.keytab "$SVC@SMOKE.TEST" 2>&1

echo "=== klist (verify ticket) ==="
docker exec "$CONTAINER" klist 2>&1

# --- Client-side auth: kinit admin/admin with password ---
echo "=== kinit admin/admin with password (client-side) ==="
ADMIN_PASS=$(docker exec "$CONTAINER" kadmin.local -q "getprinc admin/admin@SMOKE.TEST" 2>&1 | head -1 || true)
docker exec "$CONTAINER" bash -c 'printf "%s\n" "$1" | kinit admin/admin@SMOKE.TEST' _ "$(docker logs "$CONTAINER" 2>&1 | grep 'KRB5_PASS not set; generated:' | tail -1 | sed 's/.*generated: //')" 2>&1

echo "=== klist (verify admin ticket) ==="
docker exec "$CONTAINER" klist 2>&1

# --- Cleanup keytab ---
docker exec "$CONTAINER" rm -f /tmp/svc.keytab
docker exec "$CONTAINER" kdestroy -A 2>/dev/null || true

echo "=== SMOKE TEST PASSED ==="
