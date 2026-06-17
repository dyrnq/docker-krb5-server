#!/usr/bin/env bash
# Smoke test: client-server Kerberos auth with separate containers.
# Container A = KDC server  (krb5kdc + kadmind)
# Container B = pure client (kinit only)
set -euo pipefail

IMAGE="${1:-}"
if [ -z "$IMAGE" ]; then
    echo "Usage: $0 <docker-image>"
    exit 1
fi

NET="krb5-smoke-net-$$"
SERVER="krb5-smoke-server-$$"
CLIENT="krb5-smoke-client-$$"
REALM="SMOKE.TEST"
HOST="smoke.test"
ADMIN_PRINC="admin/admin@${REALM}"
SVC_PRINC="HTTP/${HOST}@${REALM}"
KEYTAB="/tmp/svc.keytab"

cleanup() {
    docker rm -f "$SERVER" "$CLIENT" 2>/dev/null || true
    docker network rm "$NET" 2>/dev/null || true
}
trap cleanup EXIT

echo "=== Creating docker network ==="
docker network create "$NET"

# ===================================================================
# Server: start KDC
# ===================================================================
echo "=== Starting KDC server ==="
docker run -d --name "$SERVER" \
    --network "$NET" \
    --hostname "$HOST" \
    -e KRB5_REALM="$REALM" \
    -e KRB5_KDC="$HOST" \
    "$IMAGE"

echo "=== Waiting for KDC (port 88) ==="
for i in $(seq 1 30); do
    if docker exec "$SERVER" netstat -tlnp 2>/dev/null | grep -q ':88 '; then
        echo "=== KDC is ready ==="
        break
    fi
    sleep 2
done

echo "=== Port checks ==="
docker exec "$SERVER" netstat -tlnp 2>/dev/null | grep -E ':88 |:749 |:464 '

echo "=== kadmin.local listprincs ==="
docker exec "$SERVER" kadmin.local -q "listprincs" 2>&1

# Extract admin password from server logs
ADMIN_PASS=$(docker logs "$SERVER" 2>&1 | grep 'KRB5_PASS not set; generated:' | tail -1 | sed 's/.*generated: //')

# Create service principal + keytab on server
echo "=== Creating service principal: $SVC_PRINC ==="
docker exec "$SERVER" kadmin.local -q "addprinc -randkey $SVC_PRINC" 2>&1
docker exec "$SERVER" kadmin.local -q "ktadd -k $KEYTAB $SVC_PRINC" 2>&1

# ===================================================================
# Client: separate container, no KDC services
# ===================================================================
echo "=== Starting Kerberos client ==="
docker run -d --name "$CLIENT" \
    --network "$NET" \
    --hostname "client.test" \
    --entrypoint /bin/bash \
    "$IMAGE" \
    -c 'sleep 300'

# Copy keytab from server to client (via docker cp)
docker cp "${SERVER}:${KEYTAB}" /tmp/client-keytab-$$.keytab
docker cp /tmp/client-keytab-$$.keytab "${CLIENT}:${KEYTAB}"
rm -f /tmp/client-keytab-$$.keytab

# Write krb5.conf on client pointing to server
echo "=== Configuring client krb5.conf ==="
docker exec "$CLIENT" bash -c '
cat > /etc/krb5.conf << EOF
[libdefaults]
    default_realm = SMOKE.TEST
    udp_preference_limit = 1
[realms]
    SMOKE.TEST = {
        kdc = smoke.test:88
        admin_server = smoke.test:749
    }
EOF
'

# --- Client test 1: kinit with password (admin/admin) ---
echo "=== [Client] kinit admin/admin with password ==="
docker exec "$CLIENT" bash -c "
printf '%s\n' '${ADMIN_PASS}' | kinit ${ADMIN_PRINC}
" 2>&1

echo "=== [Client] klist ==="
docker exec "$CLIENT" klist 2>&1

docker exec "$CLIENT" kdestroy -A 2>/dev/null || true

# --- Client test 2: kinit with keytab (service principal) ---
echo "=== [Client] kinit with keytab ($SVC_PRINC) ==="
docker exec "$CLIENT" kinit -kt "$KEYTAB" "$SVC_PRINC" 2>&1

echo "=== [Client] klist ==="
docker exec "$CLIENT" klist 2>&1

docker exec "$CLIENT" kdestroy -A 2>/dev/null || true

# --- Cleanup ---
echo "=== SMOKE TEST PASSED ==="
