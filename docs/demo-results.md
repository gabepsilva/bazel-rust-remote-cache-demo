# Live Demo Results

Date: 2026-08-03

## Environment

- Proxmox node: `chrysler`, Proxmox VE `8.4.0`
- Dev VM: `120`, `10.10.0.191`, 4 vCPU, 8 GiB RAM
- Cache VM: `121`, `10.10.0.198`, 2 vCPU, 4 GiB RAM
- Bazelisk/Bazel: `1.29.0` / Bazel `9.2.0`
- `rules_rust`: `0.71.3`
- Rust toolchain: `1.93.1`
- Cache: `bazel-remote` `2.6.2`

## Observations

- Cold build: one Rust test passed; 130 total Bazel actions; 11.74 seconds wall time.
- Warm build after clearing local outputs: one test passed from the remote cache; 7 remote action-cache hits; 10.19 seconds wall time.
- Source-change build: the Rust library action rebuilt while 1 remote action-cache hit remained; one test passed.

The example is intentionally small. Bazel analysis, toolchain preparation, and repository setup dominate wall-clock time, so the workshop uses action-cache counts as the primary proof rather than presenting these timings as a production benchmark.

