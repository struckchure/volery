# Faster desktop build iteration

- [x] **BI1:** Implement verified, opt-in no-op reuse for macOS dev builds.
  Test changed/missing inputs, toolchain/profile changes, missing or modified
  output, failed builds, and the actual `volery build` / `volery run` flow.
- [x] **BI2:** Measure specialization reuse for a title edit and a new ECS
  component. Record timing, cache hit/miss, validation of the edited output,
  and peak memory. Use a private toolchain if a compiler experiment needs a
  change; do not enable it globally.
- [x] **BI3:** Measure a lean variant against the unmodified starter on the
  same compiler/settings. Check that it still renders and exits normally.
  Record what was removed, the result and whether to keep the current default.
