# Step-by-step workshop: manually building Rust with a Bazel remote cache

This tutorial intentionally uses direct commands. There are no provisioning or bootstrap scripts. Every Proxmox, guest, cache, and Bazel operation is shown explicitly.

## Architecture and theory

```text
Your workstation --SSH--> Dev VM: Bazel + Rust --HTTP :8080--> Cache VM: bazel-remote
```

The Dev VM executes compilation. The Cache VM stores and serves completed Bazel action results. This is remote caching, not remote execution.

Bazel computes action keys from declared inputs, tools, command lines, and relevant configuration. If the same action is requested again, Bazel can download its result instead of executing it. A source change should invalidate dependent actions without invalidating unrelated toolchain or dependency actions.

The demo uses:

| Role | VM ID | Address | Resources |
| --- | ---: | ---: | --- |
| Dev | 120 | `10.10.0.191` | 4 vCPU, 8 GiB RAM |
| Cache | 121 | `10.10.0.198` | 2 vCPU, 4 GiB RAM |

The addresses are specific to this lab. Choose unused addresses in the same subnet if reproducing elsewhere.

## 1. Verify the Proxmox template and IDs

Run these read-only checks before making changes:

```bash
ssh chrysler 'qm config 4000 | grep -E "^(name|template|net0|scsi0):"'
ssh chrysler 'qm status 120 2>&1 || true'
ssh chrysler 'qm status 121 2>&1 || true'
```

Expected template output:

```text
name: ubuntu-cloud-resolute
net0: virtio=...,bridge=vmbr0
scsi0: fast-safe-zvol:base-4000-disk-0,size=16G
template: 1
```

Do not modify template `4000`, the bridge, storage definitions, or any other VM.

## 2. Clone the Dev VM manually

```bash
ssh chrysler 'qm clone 4000 120 --full 1 --name bazel-demo-dev --target chrysler --storage fast-safe-zvol'
```

Important output:

```text
create full clone of drive ide2 (fast-safe-zvol:vm-4000-cloudinit)
create full clone of drive scsi0 (fast-safe-zvol:base-4000-disk-0)
transferred 16.0 GiB of 16.0 GiB (100.00%)
```

## 3. Clone the Cache VM manually

```bash
ssh chrysler 'qm clone 4000 121 --full 1 --name bazel-demo-cache --target chrysler --storage fast-safe-zvol'
```

The clone should finish with:

```text
transferred 16.0 GiB of 16.0 GiB (100.00%)
```

## 4. Configure both new VMs manually

Only the two new VM configurations are changed:

```bash
ssh chrysler 'qm set 120 --cores 4 --memory 8192 --agent enabled=1 --ipconfig0 ip=10.10.0.191/20,gw=10.10.0.1'
ssh chrysler 'qm set 121 --cores 2 --memory 4096 --agent enabled=1 --ipconfig0 ip=10.10.0.198/20,gw=10.10.0.1'
```

Expected output:

```text
update VM 120: -agent enabled=1 -cores 4 -ipconfig0 ip=10.10.0.191/20,gw=10.10.0.1 -memory 8192
update VM 121: -agent enabled=1 -cores 2 -ipconfig0 ip=10.10.0.198/20,gw=10.10.0.1 -memory 4096
```

Static addresses are used here because the cloud image can carry a duplicate DHCP client identity. In the first run, both clones initially received the same DHCP address.

## 5. Start both VMs manually

```bash
ssh chrysler 'qm start 120'
ssh chrysler 'qm start 121'
```

Expected output:

```text
generating cloud-init ISO
```

Wait for SSH to become available:

```bash
ssh ubuntu@10.10.0.191 hostname
ssh ubuntu@10.10.0.198 hostname
```

Expected:

```text
bazel-demo-dev
bazel-demo-cache
```

## 6. Repair cloned machine identities

Cloud images may preserve the same `/etc/machine-id`. Check both guests:

```bash
ssh ubuntu@10.10.0.191 'cat /etc/machine-id'
ssh ubuntu@10.10.0.198 'cat /etc/machine-id'
```

Regenerate them manually:

```bash
ssh ubuntu@10.10.0.191 'sudo rm -f /etc/machine-id && sudo systemd-machine-id-setup && cat /etc/machine-id'
ssh ubuntu@10.10.0.198 'sudo rm -f /etc/machine-id && sudo systemd-machine-id-setup && cat /etc/machine-id'
```

The two resulting IDs must differ. In the clean run they were:

```text
972dd58cb9f54b03a0b068951e8833ce
80b1a0ded97441a7ae5af58fdd06e47b
```

## 7. Install the Cache VM packages manually

Run:

```bash
ssh ubuntu@10.10.0.198 'sudo apt-get update && sudo apt-get install -y ca-certificates curl ufw qemu-guest-agent && sudo systemctl start qemu-guest-agent'
```

On a fresh cloud image, this may initially fail with:

```text
E: Could not get lock /var/lib/dpkg/lock-frontend.
```

Wait for the first-boot package process to finish, then rerun the same command.

Install the cache binary:

```bash
ssh ubuntu@10.10.0.198 'sudo install -d -o ubuntu -g ubuntu /var/lib/bazel-remote && curl -fsSL https://github.com/buchgr/bazel-remote/releases/download/v2.6.2/bazel-remote-2.6.2-linux-amd64 -o /tmp/bazel-remote && sudo install -o root -g root -m 0755 /tmp/bazel-remote /usr/local/bin/bazel-remote'
```

Create the systemd service and guest firewall:

```bash
ssh ubuntu@10.10.0.198 "sudo tee /etc/systemd/system/bazel-remote.service >/dev/null <<'EOF'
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
sudo ufw allow from 10.10.0.191 to any port 22 proto tcp
sudo ufw allow from 10.10.0.193 to any port 22 proto tcp
sudo ufw allow from 10.10.0.191 to any port 8080 proto tcp
sudo ufw --force enable
sudo systemctl daemon-reload
sudo systemctl enable --now bazel-remote"
```

Check the cache:

```bash
ssh ubuntu@10.10.0.198 'curl -fsS http://127.0.0.1:8080/status'
```

The clean run returned `GitTags: v2.6.2`, `NumFiles: 0`, and `MaxSize: 21474836480`.

## 8. Install Dev VM build tools manually

```bash
ssh ubuntu@10.10.0.191 'sudo apt-get update && sudo apt-get install -y ca-certificates curl git build-essential qemu-guest-agent && sudo systemctl start qemu-guest-agent'
```

Install Bazelisk and expose it as `bazel`:

```bash
ssh ubuntu@10.10.0.191 'curl -fsSL https://github.com/bazelbuild/bazelisk/releases/download/v1.29.0/bazelisk-linux-amd64 -o /tmp/bazelisk && sudo install -o root -g root -m 0755 /tmp/bazelisk /usr/local/bin/bazel && sudo ln -sf /usr/local/bin/bazel /usr/local/bin/bazelisk && bazel --version'
```

Expected output:

```text
bazel 9.2.0
```

Configure the remote cache manually:

```bash
ssh ubuntu@10.10.0.191 "cat > ~/.bazelrc <<'EOF'
build --remote_cache=http://10.10.0.198:8080
build --remote_upload_local_results=true
build --remote_download_outputs=toplevel
EOF
cat ~/.bazelrc"
```

## 9. Clone the workshop project onto the Dev VM

```bash
ssh ubuntu@10.10.0.191 'rm -rf ~/bazel-demo && git clone https://github.com/gabepsilva/bazel-rust-remote-cache-demo.git ~/bazel-demo'
```

Inspect the pinned build configuration:

```bash
ssh ubuntu@10.10.0.191 'cd ~/bazel-demo && sed -n "1,120p" MODULE.bazel && sed -n "1,160p" src/BUILD.bazel'
```

The Rust code is in `src/lib.rs`, `src/main.rs`, and `src/test.rs`. `rules_rust` creates a library, binary, and explicit test target.

## 10. Cold build

Clear only the Cache VM’s demo data:

```bash
ssh ubuntu@10.10.0.198 'sudo systemctl stop bazel-remote && sudo find /var/lib/bazel-remote -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + && sudo systemctl start bazel-remote'
```

Clear local Bazel outputs and build:

```bash
ssh ubuntu@10.10.0.191 'cd ~/bazel-demo && bazel clean --expunge && /usr/bin/time -f "WALL_SECONDS=%e" bazel test //src:all --show_timestamps'
```

Observed result:

```text
INFO: 130 processes: 124 internal, 7 processwrapper-sandbox.
//src:greeting_test PASSED in 0.0s
WALL_SECONDS=42.61
```

The first build spends time downloading and preparing Bazel’s pinned Rust toolchain. It populates the remote cache.

## 11. Warm remote-cache build

Keep the Cache VM running and clear only local outputs:

```bash
ssh ubuntu@10.10.0.191 'cd ~/bazel-demo && bazel clean --expunge && /usr/bin/time -f "WALL_SECONDS=%e" bazel test //src:all --show_timestamps'
```

Observed result:

```text
INFO: 130 processes: 7 remote cache hit, 124 internal.
//src:greeting_test (cached) PASSED in 0.0s
WALL_SECONDS=9.57
```

The Cache VM did not compile anything. It served action results to Bazel on the Dev VM.

## 12. Selective invalidation

Change the library and its test expectation:

```bash
ssh ubuntu@10.10.0.191 'cd ~/bazel-demo && sed -i "s/remote-cache workshop/remote-cache workshop v2/g" src/lib.rs src/test.rs'
```

Clear local outputs and rebuild:

```bash
ssh ubuntu@10.10.0.191 'cd ~/bazel-demo && bazel clean --expunge && /usr/bin/time -f "WALL_SECONDS=%e" bazel test //src:all --show_timestamps && bazel run //src:hello --show_timestamps'
```

Observed result:

```text
[124 / 129] Compiling Rust rlib greeting (1 file); 0s remote-cache
INFO: 130 processes: 3 remote cache hit, 124 internal, 4 processwrapper-sandbox.
//src:greeting_test PASSED in 0.0s
WALL_SECONDS=10.22
Hello, remote cache from the Bazel remote-cache workshop v2
```

The changed Rust library rebuilt; unrelated actions remained reusable.

## 13. Cache outage behavior

Stop only the cache service:

```bash
ssh ubuntu@10.10.0.198 'sudo systemctl stop bazel-remote'
```

Build locally on the Dev VM:

```bash
ssh ubuntu@10.10.0.191 'cd ~/bazel-demo && bazel clean --expunge && /usr/bin/time -f "WALL_SECONDS=%e" bazel test //src:all --show_timestamps'
```

Observed output included:

```text
WARNING: Remote Cache: Connection refused: /10.10.0.198:8080
//src:greeting_test PASSED in 0.0s
WALL_SECONDS=11.29
```

Restore the service:

```bash
ssh ubuntu@10.10.0.198 'sudo systemctl start bazel-remote'
ssh ubuntu@10.10.0.198 'curl -fsS http://127.0.0.1:8080/status >/dev/null && echo cache-restored'
```

This demonstrates that cache availability can be an optimization rather than a build availability dependency.

## 14. Manual cleanup

When finished, stop and destroy only the two demo VMs:

```bash
ssh chrysler 'qm stop 120 --skiplock 1'
ssh chrysler 'qm destroy 120 --purge 1'
ssh chrysler 'qm stop 121 --skiplock 1'
ssh chrysler 'qm destroy 121 --purge 1'
```

Verify that both are gone and template `4000` remains:

```bash
ssh chrysler 'qm status 120 2>&1 || true'
ssh chrysler 'qm status 121 2>&1 || true'
ssh chrysler 'qm config 4000 | grep -E "^(name|template|net0|scsi0):"'
```

## Discussion questions

1. Which inputs belong in a Bazel action key?
2. Why do compiler, target, linker, and environment changes affect cache correctness?
3. Why is this remote caching instead of remote execution?
4. How could an attacker poison an unauthenticated shared cache?
5. When would cache lookup latency exceed local rebuild cost?
6. What changes if the cache uses object storage?
