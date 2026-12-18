#!/usr/bin/env bash
# Naaksu server: one-time setup on a fresh Ubuntu 22.04/24.04 VM (Oracle Cloud ARM or any VPS).
#
# Upload this folder (with the built naaksu-server binary inside) and run:
#   sudo bash install.sh naaksu.duckdns.org
#
# Re-running is safe: it updates the binary and configs and restarts services.
set -euo pipefail

DOMAIN="${1:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"
[[ $EUID -eq 0 ]] || { echo "Run with sudo."; exit 1; }
[[ -n "$DOMAIN" ]] || { echo "Usage: sudo bash install.sh <domain>   e.g. naaksu.duckdns.org"; exit 1; }
[[ -x "$HERE/naaksu-server" ]] || { echo "naaksu-server binary not found next to install.sh (run deploy/build.ps1 first)."; exit 1; }

say() { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }

say "Packages (Caddy, coturn, firewall tools)"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -y -q caddy coturn iptables-persistent curl

say "User and folders"
id naaksu &>/dev/null || useradd --system --home /var/lib/naaksu --shell /usr/sbin/nologin naaksu
install -d -o naaksu -g naaksu -m 700 /var/lib/naaksu
install -d -o root -g root -m 755 /etc/naaksu

say "Server binary"
install -o root -g root -m 755 "$HERE/naaksu-server" /usr/local/bin/naaksu-server

if [[ ! -f /etc/naaksu/naaksu.env ]]; then
  install -o root -g root -m 600 "$HERE/naaksu.env.example" /etc/naaksu/naaksu.env
  echo
  echo "Secrets file created: /etc/naaksu/naaksu.env"
  echo "Fill it in (sudo nano /etc/naaksu/naaksu.env), then run this script again."
  exit 0
fi
chmod 600 /etc/naaksu/naaksu.env

# Firebase service-account key (push notifications): put it next to this script
# as fcm.json. Readable by the server only.
if [[ -f "$HERE/fcm.json" ]]; then
  install -o root -g naaksu -m 640 "$HERE/fcm.json" /etc/naaksu/fcm.json
fi

say "systemd service"
install -m 644 "$HERE/naaksu.service" /etc/systemd/system/naaksu.service
systemctl daemon-reload
systemctl enable naaksu
systemctl restart naaksu

say "Caddy (HTTPS) for $DOMAIN"
install -m 644 "$HERE/Caddyfile" /etc/caddy/Caddyfile
install -d /etc/systemd/system/caddy.service.d
printf '[Service]\nEnvironment=NAAKSU_DOMAIN=%s\n' "$DOMAIN" > /etc/systemd/system/caddy.service.d/naaksu.conf
systemctl daemon-reload
systemctl enable caddy
systemctl restart caddy

say "TURN relay for calls (coturn)"
PUBLIC_IP="$(curl -fsS4 https://api.ipify.org || true)"
PRIVATE_IP="$(hostname -I | awk '{print $1}')"
if [[ -f /etc/naaksu/turn.cred ]]; then
  source /etc/naaksu/turn.cred
else
  TURN_USER="naaksu"
  TURN_PASS="$(head -c 24 /dev/urandom | base64 | tr -d '/+=')"
  printf 'TURN_USER=%s\nTURN_PASS=%s\n' "$TURN_USER" "$TURN_PASS" > /etc/naaksu/turn.cred
  chmod 600 /etc/naaksu/turn.cred
fi
sed -e "s|__TURN_USER__|$TURN_USER|" -e "s|__TURN_PASS__|$TURN_PASS|" \
    -e "s|__DOMAIN__|$DOMAIN|" -e "s|__PUBLIC_IP__|$PUBLIC_IP|" -e "s|__PRIVATE_IP__|$PRIVATE_IP|" \
    "$HERE/turnserver.conf" > /etc/turnserver.conf
chmod 640 /etc/turnserver.conf
chgrp turnserver /etc/turnserver.conf 2>/dev/null || true
sed -i 's/^#\?TURNSERVER_ENABLED=.*/TURNSERVER_ENABLED=1/' /etc/default/coturn 2>/dev/null || true
systemctl enable coturn
systemctl restart coturn

say "Firewall (this VM)"
# Oracle's Ubuntu images block everything except SSH with iptables.
open_port() { iptables -C INPUT -p "$1" --dport "$2" -j ACCEPT 2>/dev/null || iptables -I INPUT 1 -p "$1" --dport "$2" -j ACCEPT; }
open_port tcp 80
open_port tcp 443
open_port tcp 3478
open_port udp 3478
open_port udp 49160:49200
netfilter-persistent save

if [[ -f /etc/naaksu/duckdns.token ]]; then
  say "DuckDNS: keep $DOMAIN pointing at this server"
  SUB="${DOMAIN%%.duckdns.org}"
  cat > /etc/cron.d/naaksu-duckdns <<EOF
*/5 * * * * root curl -fsS "https://www.duckdns.org/update?domains=$SUB&token=\$(cat /etc/naaksu/duckdns.token)&ip=" -o /dev/null
EOF
  curl -fsS "https://www.duckdns.org/update?domains=$SUB&token=$(cat /etc/naaksu/duckdns.token)&ip=" -o /dev/null && echo "DuckDNS updated."
fi

say "Checks"
for _ in $(seq 1 30); do curl -fsS http://127.0.0.1:8080/healthz >/dev/null 2>&1 && break; sleep 0.5; done
systemctl --no-pager --lines=5 status naaksu || true
if curl -fsS http://127.0.0.1:8080/healthz; then
  echo "  <- server OK"
else
  echo "Server did not start. Reason:"; journalctl -u naaksu -n 20 --no-pager; exit 1
fi

cat <<EOF

Done.
  API:     https://$DOMAIN   (privacy: https://$DOMAIN/privacy)
  Logs:    sudo journalctl -u naaksu -f
  Public IP of this VM: $PUBLIC_IP

Build the app with:
  --dart-define SERVER=https://$DOMAIN
  --dart-define TURN_URL=turn:$DOMAIN:3478
  --dart-define TURN_USER=$TURN_USER
  --dart-define TURN_PASS=(see /etc/naaksu/turn.cred)

Also open the same ports in the Oracle Cloud console:
  Networking > Virtual cloud networks > your VCN > Security Lists > Default > Add Ingress Rules
  TCP 80, 443, 3478 and UDP 3478, 49160-49200 from 0.0.0.0/0
EOF
