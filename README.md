# Krb5 KDC — s6-overlay based Docker Image

MIT Kerberos v5 KDC container with **s6-overlay** process supervision.
Two base images available.

## Variants

| Tag | Base | Dockerfile |
|---|---|---|
| `dyrnq/krb5-server:latest` | `debian:trixie-slim` | `Dockerfile.debian` |
| `dyrnq/krb5-server:latest-debian` | `debian:trixie-slim` | `Dockerfile.debian` |
| `dyrnq/krb5-server:latest-alpine` | `alpine:3.22` | `Dockerfile.alpine` |

> `:latest` and `:latest-debian` are the same image.

## Quick Start

```bash
# Debian (default)
docker run -d --name krb5 \
  -e KRB5_REALM=EXAMPLE.COM \
  -e KRB5_KDC=localhost \
  -p 88:88 -p 749:749 \
  dyrnq/krb5-server:latest

# Alpine
docker run -d --name krb5 \
  -e KRB5_REALM=EXAMPLE.COM \
  -e KRB5_KDC=localhost \
  -p 88:88 -p 749:749 \
  dyrnq/krb5-server:latest-alpine
```

Or use docker compose:

```bash
# Alpine (default)
make build up

# Debian
make build-debian up-debian
```

The admin password is auto-generated on first run — check logs:

```bash
docker logs krb5 | grep KRB5_PASS
```

## Environment Variables

| Variable | Required | Default | Description |
|---|---|---|---|
| `KRB5_REALM` | yes | — | Realm name, uppercase DNS format (e.g. `EXAMPLE.COM`) |
| `KRB5_KDC` | yes | — | KDC hostname or address |
| `KRB5_ADMINSERVER` | no | `$KRB5_KDC` | Admin server address |
| `KRB5_PASS` | no | auto-generated | Master password and admin principal password |

## Ports

| Port | Service |
|---|---|
| 88 | Kerberos authentication (TCP/UDP) |
| 464 | Kerberos password change |
| 749 | Kerberos admin (kadmind) |

## Using with Clients

Create `/etc/krb5.conf` on your client:

```ini
[libdefaults]
    default_realm = EXAMPLE.COM
    udp_preference_limit = 1

[realms]
    EXAMPLE.COM = {
        kdc = tcp/<container-ip>:88
        admin_server = tcp/<container-ip>:749
    }
```

Then acquire a ticket:

```bash
kinit admin/admin@EXAMPLE.COM
klist
```

## Volume

The KDC database is stored at `/var/lib/krb5kdc`. Mount a named volume or bind
mount to persist across container restarts.

## Default ACL

- `*/admin@REALM` — full admin access (`*`)
- `*/service@REALM` — limited access (`aci`)

Create service principals via kadmin:

```bash
kadmin -p admin/admin -w <password> -q "addprinc -randkey myservice/myhost@EXAMPLE.COM"
```
