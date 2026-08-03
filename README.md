# Bazel + Rust Remote Cache Workshop

This workshop demonstrates Bazel building Rust code with a shared remote cache on two Proxmox VMs:

- **Dev VM**: runs Bazel and the Rust build.
- **Cache VM**: runs `bazel-remote`.

This is a remote-cache demonstration, not remote execution. Bazel actions still execute on the Dev VM.

## Workshop tutorial

The complete participant-facing walkthrough is in [docs/workshop.md](docs/workshop.md). It includes the exact commands to provision the guests, install the cache, run the Bazel experiments, inspect results, troubleshoot, and clean up.

The underlying concepts are explained in [docs/theory.md](docs/theory.md).

## Planned flow

1. Clone two disposable VMs from Proxmox template `4000`.
2. Bootstrap Bazel, Rust, and `bazel-remote`.
3. Run a cold build and inspect cache misses.
4. Repeat the build and inspect remote cache hits.
5. Change one Rust source file and observe selective invalidation.
6. Delete local outputs and recover them from the remote cache.
7. Destroy only the two VMs recorded by the provisioning manifest.

See [the live results](docs/demo-results.md) and [the companion blog post](docs/blog/bazel-rust-remote-cache-on-proxmox.md).

## Safety boundary

Provisioning is limited to VM IDs `120` and `121`, after a live collision check. It must not modify template `4000`, existing guests, bridges, storage definitions, or other Proxmox configuration.

The current live run uses Dev `10.10.0.191` and Cache `10.10.0.198`. The tutorial uses explicit manual commands and does not depend on provisioning scripts.

## Current live result

The first cold build passed one Rust test with 130 total Bazel actions. A repeat build after clearing local outputs passed with 7 remote action-cache hits and a cached test result. The sample is intentionally small, so the workshop focuses on cache-hit evidence and invalidation rather than claiming a large wall-clock speedup.
