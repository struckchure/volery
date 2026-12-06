# Prepare missing prerequisites during `volery build`

Tasks: [06-12-26-volery-build-setup-todo.md](06-12-26-volery-build-setup-todo.md).

Let build and run prepare a discovered engine using vvm, `deps.vsh`
and `shaders.vsh`. Keep preparation checks and explicit setup on the same
code paths. Do not replace a stale project pin, install system packages,
or change anything during a dry run or `run --no-build`.

The dependency check is target-specific. Preparing shader tables or
precompiled web shaders also needs the host shader compiler libraries.

Also handle a partially initialized engine checkout in the default
`deps.vsh` command, which can occur when a revision introduces a library
submodule such as `vendor/zstd`.
