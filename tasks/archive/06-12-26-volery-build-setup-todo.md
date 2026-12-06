# Prepare missing prerequisites during `volery build`: tasks

Plan: [06-12-26-volery-build-setup-plan.md](06-12-26-volery-build-setup-plan.md).

- [x] **CLI18:** Prepare V, engine dependencies and shader tables for build
  and run, with an opt-out and explicit troubleshooting instructions.
- [x] **CLI19:** Validate ready and missing prerequisites and document both
  CLI and direct-V runs in the starter README. A fixture with missing
  `vendor/zstd`, its native library, and shader tables built on the first
  `volery build`. The next run reused setup, `--no-build` just launched,
  and `--no-setup` skipped preparation. Also verified
  `v run volery/tools/deps.vsh` with an uninitialized zstd submodule and
  checked that `volery new` writes both README options. Focused V tests passed.
