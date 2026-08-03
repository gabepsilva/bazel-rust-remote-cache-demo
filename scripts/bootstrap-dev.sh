#!/usr/bin/env bash
set -euo pipefail

CACHE_IP="${1:?usage: bootstrap-dev.sh CACHE_IP}"
BAZELISK_VERSION="1.29.0"
sudo apt-get update
sudo apt-get install -y ca-certificates curl git build-essential qemu-guest-agent
sudo rm -f /etc/machine-id
sudo systemd-machine-id-setup
sudo systemctl enable --now qemu-guest-agent
curl -fsSL "https://github.com/bazelbuild/bazelisk/releases/download/v${BAZELISK_VERSION}/bazelisk-linux-amd64" -o /tmp/bazelisk
sudo install -o root -g root -m 0755 /tmp/bazelisk /usr/local/bin/bazel
sudo ln -sf /usr/local/bin/bazel /usr/local/bin/bazelisk
mkdir -p "$HOME/bin"
cat > "$HOME/.bazelrc" <<EOF
build --remote_cache=http://${CACHE_IP}:8080
build --remote_upload_local_results=true
build --remote_download_outputs=toplevel
EOF
echo "Configured remote cache: ${CACHE_IP}:8080"
bazel --version
