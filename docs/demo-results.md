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

- Fresh manual cold build: one Rust test passed; 130 total Bazel actions; 42.61 seconds wall time.
- Manual warm build after clearing local outputs: one test passed from the remote cache; 7 remote action-cache hits; 9.57 seconds wall time.
- Manual source-change build: the Rust library action rebuilt, 3 remote action-cache hits remained, one test passed, and the binary printed the new `v2` message; 10.22 seconds wall time.
- Manual cache outage build: Bazel warned `Remote Cache: Connection refused`, then completed locally with the test passing in 11.29 seconds.

The example is intentionally small. Bazel analysis, toolchain preparation, and repository setup dominate wall-clock time, so the workshop uses action-cache counts as the primary proof rather than presenting these timings as a production benchmark.

The clean recreation exposed that template `4000` can carry a duplicate machine ID and that DHCP can assign both clones the same client identity. The manual tutorial now assigns distinct guest IPs and regenerates each guest machine ID explicitly.
