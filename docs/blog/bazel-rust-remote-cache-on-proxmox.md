# Building Rust with Bazel and a Remote Cache on Proxmox

> Workshop companion article. Measurements below come from the live two-VM run.

## Why remote caching?

Large builds repeatedly perform the same work across branches, clean checkouts, and developer machines. A remote cache lets trusted machines reuse those action results without turning the cache host into a build worker.

## The two-VM design

The demo uses one disposable Ubuntu Dev VM and one disposable Cache VM. Both are cloned from the existing Proxmox cloud-image template. The Dev VM runs Bazel and Rust; the Cache VM runs `bazel-remote`.

This separation makes the central idea visible: remote caching changes where artifacts are stored and retrieved, while compilation still occurs on the developer machine.

## The experiment

The workshop records a cold build, a warm build, a selective source change, and a rebuild after deleting local outputs.

The finalized manual run passed one Rust test with 130 Bazel actions. The fresh cold build took 42.61 seconds. After clearing local outputs while retaining the cache, the repeat build took 9.57 seconds, reported 7 remote action-cache hits, and used a cached test result. Changing the Rust library and its explicit test dependency took 10.22 seconds, rebuilt the dependent Rust action, retained 3 remote cache hits, and printed the new `v2` message.

When the cache service was stopped, Bazel reported `Remote Cache: Connection refused` and completed the test locally in 11.29 seconds. That is an important operational property: a cache is an acceleration service, not necessarily a build availability dependency.

The project is deliberately small, so these numbers demonstrate the mechanism without pretending that a tiny example predicts production savings.

## Tradeoffs and next steps

The cache is restricted to the demo network and is not presented as a production multi-tenant service. Cargo-through-Bazel and object-storage-backed caching are useful follow-up experiments. Remote execution is a larger architectural step and should be treated as a separate workshop.
