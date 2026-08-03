# Architecture

The Proxmox host has one usable bridge, `vmbr0`, on the `10.10.0.0/20` LAN. No new bridge or Proxmox firewall configuration is part of this demo.

The cache service will be restricted at the guest level and reachable only from the Dev VM. The cache VM stores Bazel artifacts on local disk using `bazel-remote`.

## What the demo proves

- A first build populates the remote action cache.
- A repeat build reuses cached action results.
- Input changes invalidate only actions whose inputs changed.
- Recreating local Bazel output does not require rebuilding every action.

## What it does not prove

Remote caching does not move compilation to the Cache VM. Remote execution would require a separate execution backend, worker toolchains, platform declarations, authentication, and a different failure model.

