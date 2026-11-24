#!/usr/bin/env bash
set -Eeuo pipefail

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

API_CTN="docker-delivery-delivery-api-1"
PROXY_CTN="docker-delivery-proxy-1"
DB_CTN="docker-delivery-postgres-1"

for c in "$API_CTN" "$PROXY_CTN" "$DB_CTN"; do
  status="$(docker inspect --format '{{.State.Health.Status}}' "$c" 2>/dev/null || true)"
  [[ "$status" == "healthy" ]] || fail "$c is not healthy (got: ${status:-missing})"
done

# 1. Aucun port publié pour API et DB ; loopback uniquement pour le proxy
api_ports="$(docker inspect --format '{{json .HostConfig.PortBindings}}' "$API_CTN")"
db_ports="$(docker inspect --format '{{json .HostConfig.PortBindings}}' "$DB_CTN")"
[[ "$api_ports" == "{}" || "$api_ports" == "null" ]] || fail "API publishes host ports: $api_ports"
[[ "$db_ports" == "{}" || "$db_ports" == "null" ]] || fail "DB publishes host ports: $db_ports"

proxy_ip="$(docker inspect --format '{{(index .HostConfig.PortBindings "8080/tcp" 0).HostIp}}' "$PROXY_CTN")"
[[ "$proxy_ip" == "127.0.0.1" ]] || fail "Proxy must bind to 127.0.0.1 (got: $proxy_ip)"

# 2. Utilisateurs non-root et rootfs en lecture seule
api_user="$(docker inspect --format '{{.Config.User}}' "$API_CTN")"
proxy_user="$(docker inspect --format '{{.Config.User}}' "$PROXY_CTN")"
[[ "$api_user" != "" && "$api_user" != "0" && "$api_user" != "root" ]] || fail "API runs as root"
[[ "$proxy_user" != "" && "$proxy_user" != "0" && "$proxy_user" != "root" ]] || fail "Proxy runs as root"

[[ "$(docker inspect --format '{{.HostConfig.ReadonlyRootfs}}' "$API_CTN")" == "true" ]] || fail "API rootfs is not read-only"
[[ "$(docker inspect --format '{{.HostConfig.ReadonlyRootfs}}' "$PROXY_CTN")" == "true" ]] || fail "Proxy rootfs is not read-only"

# 3. Capacités supprimées et ressources bornées
[[ "$(docker inspect --format '{{json .HostConfig.CapDrop}}' "$API_CTN")" == '["ALL"]' ]] || fail "API must drop ALL capabilities"
[[ "$(docker inspect --format '{{json .HostConfig.CapDrop}}' "$PROXY_CTN")" == '["ALL"]' ]] || fail "Proxy must drop ALL capabilities"

for c in "$API_CTN" "$PROXY_CTN" "$DB_CTN"; do
  mem="$(docker inspect --format '{{.HostConfig.Memory}}' "$c")"
  [[ "$mem" -gt 0 ]] || fail "$c has unbounded memory"
done

printf 'PASS: runtime contract verified (isolation, non-root, read-only, cap_drop, bounded resources)\n'
