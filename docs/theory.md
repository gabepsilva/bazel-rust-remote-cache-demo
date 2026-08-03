# Theory for the workshop

## Bazel actions and cache keys

Bazel turns a build graph into actions. An action has declared inputs, a command/toolchain, and outputs. The remote cache stores the result under a digest derived from those inputs and the command environment. When the same action is requested again, Bazel can download the output instead of executing it.

That is why the Rust source change invalidates the library-dependent actions but does not require rebuilding unrelated toolchain preparation work.

## Remote cache versus remote execution

In this workshop, the Dev VM executes Rust compilation. The Cache VM only answers requests such as “do you have the output for this action?” and stores uploaded results.

Remote execution would send actions to worker machines. That requires an execution service, compatible worker images, platform/toolchain declarations, authentication, scheduling, and a different failure model. It is intentionally out of scope here.

## Why hermetic Rust matters

If the compiler, target triple, linker, environment variables, or dependency inputs vary outside Bazel’s declared graph, a cache hit can be incorrect or unavailable. `rules_rust`, a pinned Bazel version, and a pinned Rust toolchain make those inputs explicit.

## Why the cache is restricted

An unauthenticated shared cache on a normal LAN can expose build artifacts and permit cache poisoning. This lab limits port `8080` to the Dev VM with the guest firewall. Production deployments should add authentication, tenant isolation, artifact retention, and integrity controls.

## Why the example is small

The example is designed to make the action graph understandable. Its wall-clock numbers are not a production benchmark: toolchain setup and Bazel analysis dominate a tiny project. The meaningful evidence is the change from executed actions to remote cache hits and cached test results.

