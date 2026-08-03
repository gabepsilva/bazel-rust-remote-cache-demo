#!/usr/bin/env bash
set -euo pipefail

VERSION="2.6.2"
DEV_IP="${1:?usage: bootstrap-cache.sh DEV_IP ADMIN_IP}"
ADMIN_IP="${2:?usage: bootstrap-cache.sh DEV_IP ADMIN_IP}"
sudo apt-get update
sudo apt-get install -y ca-certificates curl ufw qemu-guest-agent
sudo rm -f /etc/machine-id
sudo systemd-machine-id-setup
sudo systemctl enable --now qemu-guest-agent
sudo install -d -o ubuntu -g ubuntu /var/lib/bazel-remote
curl -fsSL "https://github.com/buchgr/bazel-remote/releases/download/v${VERSION}/bazel-remote-${VERSION}-linux-amd64" -o /tmp/bazel-remote
sudo install -o root -g root -m 0755 /tmp/bazel-remote /usr/local/bin/bazel-remote
sudo tee /etc/systemd/system/bazel-remote.service >/dev/null <<'EOF'
[Unit]
Description=Bazel remote cache
After=network-online.target
Wants=network-online.target

[Service]
User=ubuntu
ExecStart=/usr/local/bin/bazel-remote --dir=/var/lib/bazel-remote --max_size=20
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
sudo ufw default deny incoming
sudo ufw allow from "$DEV_IP" to any port 22 proto tcp
sudo ufw allow from "$ADMIN_IP" to any port 22 proto tcp
sudo ufw allow from "$DEV_IP" to any port 8080 proto tcp
sudo ufw --force enable
sudo systemctl daemon-reload
sudo systemctl enable --now bazel-remote
for attempt in $(seq 1 30); do
  curl -fsS http://127.0.0.1:8080/status && exit 0
  sleep 1
done
echo "bazel-remote did not become healthy" >&2
exit 1
