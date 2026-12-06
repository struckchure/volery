# Faster desktop build iteration

Optimize the development loop without changing production code generation or
the default 3D starter. The baseline is about 48 s for the starter with the
patched V; roughly 32 s is spent specializing generics and under 3 s in the
C compiler and linker.

1. Prove a local build receipt on macOS. Start with an explicit opt-in for
   vendored game projects; skip before setup only on a verified hit. Misses
   use the normal build flow, and cross builds are out of scope. Keep no-op
   reuse distinct from `run --no-build`, which deliberately skips validation.
   Use V's watched-file query with the same compile flags, rather than a
   hard-coded import graph or an `src/` timestamp. Hash the files, compiler,
   SDK identity, flags and output. Decline reuse for custom native inputs
   that the query cannot account for. Only write a receipt after a successful
   build with matching pre- and post-build snapshots.
2. Run isolated, single-build specialization experiments. Compare a title
   change and a new ECS component with the normal compiler. Test the existing
   compiler cache mechanisms before proposing a patch; leave experimental
   settings off unless correctness and memory usage are established.
3. Compare the existing 3D starter against a scratch build with optional
   rendering plugins removed. Keep the cube, camera, input, light and shadows
   in the comparison. Report the speed/memory tradeoff before editing the
   supported template or its production build.

No shared compiler or CLI install, default template change, remote push, or
Linux/Windows runtime claim is required for this experiment.

See the [results](../06-12-26-build-iteration-report.md) for measurements and
the remaining compiler work.
