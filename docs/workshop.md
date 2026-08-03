# Step-by-step workshop

This is the participant tutorial. Run the commands in order.

## 0. What you are building

```text
Developer laptop
      |
      | SSH
      v
Dev VM: Bazel + Rust  ---- HTTP :8080 ---->  Cache VM: bazel-remote
```

The Dev VM performs all compilation. The Cache VM stores and serves completed Bazel action results. This is remote caching, not remote execution.

The workshop uses two disposable VMs cloned from Proxmox template `4000`:

| Role | Default VM ID | Resources |
| --- | ---: | --- |
| Dev | 120 | 4 vCPU, 8 GiB RAM |
| Cache | 121 | 2 vCPU, 4 GiB RAM |

The IDs and lab addresses are checked again by the creation script. If either ID, name, or address is occupied, the script stops without changing anything.

## 1. Prepare your workstation

You need SSH access to the Proxmox host, Git, and GitHub access. The workshop repository is:

```bash
git clone https://github.com/gabepsilva/bazel-rust-remote-cache-demo.git
cd bazel-rust-remote-cache-demo
```

Find the workstation address on the Proxmox LAN. It is used only to keep SSH access to the Cache VM after its guest firewall is enabled:

```bash
export ADMIN_IP="$(ip -4 -o addr show scope global | awk '$4 ~ /^10\.10\.0\./ {sub("/.*", "", $4); print $4; exit}')"
echo "$ADMIN_IP"
```

## 2. Create the two VMs

The script runs on `chrysler` and is deliberately limited to VM IDs `120` and `121`:

```bash
ssh chrysler 'bash -s' < scripts/create-vms.sh
```

The script clones only template `4000`, uses `fast-safe-zvol`, assigns Dev `10.10.0.191` and Cache `10.10.0.198`, configures the two new guests, starts them, and writes `/root/bazel-demo-vms.env` on the Proxmox host. Override the addresses safely if needed:

```bash
ssh chrysler 'DEV_IP=10.10.0.191 CACHE_IP=10.10.0.198 bash -s' < scripts/create-vms.sh
```

Do not edit the Proxmox bridge, storage, template, or any existing VM for this workshop.

## 3. Discover guest IP addresses

Wait until the guests boot, then query the QEMU guest agent:

```bash
ssh chrysler 'for id in 120 121; do
  echo "--- VM $id ---"
  qm guest cmd "$id" network-get-interfaces
done'
```

The creation script configures static addresses, so the returned addresses should be:

```bash
export DEV_IP=10.10.0.191
export CACHE_IP=10.10.0.198
```

Check connectivity before continuing:

```bash
ssh ubuntu@"$DEV_IP" hostname
ssh ubuntu@"$CACHE_IP" hostname
```

If the guest agent is not ready, wait a few seconds and retry. The bootstrap scripts install and start the agent. The bootstrap scripts also regenerate the machine ID because the source cloud image may contain a duplicate identity.

## 4. Install the remote cache

Run the cache bootstrap on the Cache VM. The first argument is the only guest allowed to use the cache; the second is the workstation allowed to administer it over SSH:

```bash
ssh ubuntu@"$CACHE_IP" 'bash -s --' "$DEV_IP" "$ADMIN_IP" < scripts/bootstrap-cache.sh
```

Verify the service:

```bash
ssh ubuntu@"$CACHE_IP" 'systemctl --no-pager status bazel-remote'
ssh ubuntu@"$CACHE_IP" 'curl -fsS http://127.0.0.1:8080/status'
```

The service uses a 20 GiB disk-backed cache at `/var/lib/bazel-remote`. Authentication is disabled for this lab; network access is restricted by the guest firewall.

## 5. Install Bazel and Rust tooling

```bash
ssh ubuntu@"$DEV_IP" 'bash -s --' "$CACHE_IP" < scripts/bootstrap-dev.sh
```

This installs Bazelisk `1.29.0`, which selects Bazel `9.2.0` from `.bazelversion`, installs the QEMU guest agent, and writes a user Bazel configuration pointing to the Cache VM.

Verify:

```bash
ssh ubuntu@"$DEV_IP" 'bazel --version; cat ~/.bazelrc'
```

## 6. Copy the project to the Dev VM

For a workshop participant using the public repository:

```bash
ssh ubuntu@"$DEV_IP" 'rm -rf ~/bazel-demo && git clone https://github.com/gabepsilva/bazel-rust-remote-cache-demo.git ~/bazel-demo'
```

Inspect the important files:

```bash
ssh ubuntu@"$DEV_IP" 'cd ~/bazel-demo && sed -n "1,120p" MODULE.bazel && sed -n "1,160p" src/BUILD.bazel'
```

The project pins Bazel, `rules_rust`, and the Rust toolchain so those inputs participate in reproducible action keys.

## 7. Establish a cold-cache baseline

For a clean demonstration, clear only the Cache VM’s demo cache directory:

```bash
ssh ubuntu@"$CACHE_IP" 'sudo systemctl stop bazel-remote && sudo find /var/lib/bazel-remote -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + && sudo systemctl start bazel-remote'
```

On the Dev VM, clear local Bazel outputs and run the first build:

```bash
ssh ubuntu@"$DEV_IP" 'cd ~/bazel-demo && bazel clean --expunge && bazel test //src:all --show_timestamps'
```

Observe that Bazel analyzes the project, prepares the pinned Rust toolchain, compiles the library and binary, and runs `greeting_test`. The initial build should populate the Cache VM.

## 8. Demonstrate a warm remote-cache build

Remove local outputs but retain the Cache VM contents:

```bash
ssh ubuntu@"$DEV_IP" 'cd ~/bazel-demo && bazel clean --expunge && bazel test //src:all --show_timestamps'
```

Look for output such as:

```text
INFO: ... remote cache hit ...
//src:greeting_test PASSED (cached)
```

The exact count varies with Bazel version and toolchain setup. The important evidence is that action results and/or the test result are retrieved remotely, while no build worker is involved.

## 9. Demonstrate selective invalidation

Change the library message and its explicit test expectation on the Dev VM:

```bash
ssh ubuntu@"$DEV_IP" 'cd ~/bazel-demo && sed -i "s/remote-cache workshop/remote-cache workshop v2/g" src/lib.rs src/test.rs'
```

Run the build again:

```bash
ssh ubuntu@"$DEV_IP" 'cd ~/bazel-demo && bazel test //src:all --show_timestamps'
```

The library action must rebuild because its source changed. Unchanged toolchain and dependency actions can still be reused. This is the central Bazel lesson: cache keys describe action inputs, so a source change does not invalidate unrelated work.

## 9a. What the run looked like

The clean run on 2026-08-03 produced these key lines:

```text
INFO: 130 processes: 124 internal, 7 processwrapper-sandbox.
//src:greeting_test PASSED in 0.0s
WALL_SECONDS=14.79

INFO: 130 processes: 7 remote cache hit, 124 internal.
//src:greeting_test (cached) PASSED in 0.0s
WALL_SECONDS=10.47

[125 / 129] Compiling Rust bin greeting_test (1 file); 0s remote-cache
INFO: 130 processes: 3 remote cache hit, 124 internal, 4 processwrapper-sandbox.
//src:greeting_test PASSED in 0.0s
WALL_SECONDS=9.99
Hello, remote cache from the Bazel remote-cache workshop v2
```

The cold build is slower because Bazel downloads and prepares the pinned Rust toolchain. The warm build is faster because action results are fetched from `bazel-remote`. The source-change run recompiles the dependent Rust test while reusing unrelated actions.

## 10. Inspect cache health and firewall behavior

From the Dev VM, the cache status endpoint should work:

```bash
ssh ubuntu@"$DEV_IP" "curl -fsS http://${CACHE_IP}:8080/status"
```

From the workstation, the same endpoint should not be treated as an administrative interface. The cache is intentionally reachable by the Dev VM, not exposed as an open public service.

To demonstrate failure handling, stop the cache service and run a build:

```bash
ssh ubuntu@"$CACHE_IP" 'sudo systemctl stop bazel-remote'
ssh ubuntu@"$DEV_IP" 'cd ~/bazel-demo && bazel test //src:all --show_timestamps'
ssh ubuntu@"$CACHE_IP" 'sudo systemctl start bazel-remote'
```

Discuss whether cache unavailability should fail builds or allow local fallback in a production policy.

## 11. Discussion checkpoints

Ask these questions during the demo:

1. Which action inputs are included in a Bazel cache key?
2. Why does changing the compiler or target platform affect cache correctness?
3. Why is this not remote execution?
4. What would prevent an untrusted user from poisoning a shared cache?
5. When would cache lookup latency be slower than rebuilding locally?
6. What would change if the cache used object storage instead of local disk?

## 12. Clean up

When the workshop is finished, destroy only the two manifest-listed demo VMs:

```bash
ssh chrysler 'bash -s /root/bazel-demo-vms.env' < scripts/destroy-vms.sh
```

The cleanup script verifies the manifest, VM IDs, and expected names before destroying anything. It must not be changed to accept arbitrary IDs.
