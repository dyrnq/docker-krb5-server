#!/bin/sh
set -e

if [ -z "${KRB5_REALM}" ]; then
    echo "ERROR: KRB5_REALM is required. Exiting."
    exit 1
fi

if [ -z "${KRB5_KDC}" ]; then
    echo "ERROR: KRB5_KDC is required. Exiting."
    exit 1
fi

if [ -z "${KRB5_ADMINSERVER}" ]; then
    echo "INFO: KRB5_ADMINSERVER not set; defaulting to KRB5_KDC (${KRB5_KDC})"
    KRB5_ADMINSERVER="${KRB5_KDC}"
fi

echo "=== Creating /etc/krb5.conf ==="
cat <<EOT > /etc/krb5.conf
[libdefaults]
    dns_lookup_realm = false
    ticket_lifetime = 24h
    renew_lifetime = 7d
    forwardable = true
    rdns = false
    udp_preference_limit = 1
    default_realm = ${KRB5_REALM}

[realms]
    ${KRB5_REALM} = {
        kdc = ${KRB5_KDC}
        admin_server = ${KRB5_ADMINSERVER}
    }
EOT

if [ ! -f "/var/lib/krb5kdc/principal" ]; then
    echo "=== No KDC database found; creating one ==="

    if [ -z "${KRB5_PASS}" ]; then
        KRB5_PASS=$(tr -dc '_A-Z-a-z-0-9' < /dev/urandom | head -c32)
        echo "INFO: KRB5_PASS not set; generated: ${KRB5_PASS}"
    fi

    echo "=== Creating /etc/krb5kdc/kdc.conf ==="
    mkdir -p /etc/krb5kdc /var/log/krb5
    cat <<EOT > /etc/krb5kdc/kdc.conf
[kdcdefaults]
    kdc_listen = 88
    kdc_tcp_listen = 88

[realms]
    ${KRB5_REALM} = {
        kadmin_port = 749
        max_life = 12h 0m 0s
        max_renewable_life = 7d 0h 0m 0s
        master_key_type = aes256-cts
        supported_enctypes = aes256-cts:normal aes128-cts:normal
        default_principal_flags = +preauth
    }

[logging]
    kdc = FILE:/var/log/krb5/krb5kdc.log
    admin_server = FILE:/var/log/krb5/kadmin.log
    default = FILE:/var/log/krb5/krb5lib.log
EOT

    # Symlink for Alpine (expects kdc.conf under /var/lib/krb5kdc)
    if [ ! -f /var/lib/krb5kdc/kdc.conf ]; then
        ln -s /etc/krb5kdc/kdc.conf /var/lib/krb5kdc/kdc.conf
    fi

    echo "=== Creating kadm5.acl ==="
    echo "*/admin@${KRB5_REALM} *" > /etc/krb5kdc/kadm5.acl
    echo "*/service@${KRB5_REALM} aci" >> /etc/krb5kdc/kadm5.acl
    # Symlink for Alpine
    if [ ! -f /var/lib/krb5kdc/kadm5.acl ]; then
        ln -s /etc/krb5kdc/kadm5.acl /var/lib/krb5kdc/kadm5.acl
    fi

    echo "=== Initializing KDC database ==="
    KRB5_TMP=$(mktemp)
    printf "%s\n%s\n" "${KRB5_PASS}" "${KRB5_PASS}" > "${KRB5_TMP}"
    kdb5_util create -r "${KRB5_REALM}" -s < "${KRB5_TMP}"
    rm -f "${KRB5_TMP}"

    echo "=== Creating admin/admin principal ==="
    KRB5_TMP=$(mktemp)
    printf "addprinc -pw %s admin/admin@%s\n" "${KRB5_PASS}" "${KRB5_REALM}" > "${KRB5_TMP}"
    kadmin.local < "${KRB5_TMP}"
    rm -f "${KRB5_TMP}"
fi

echo "=== Starting s6-overlay ==="
exec /init
