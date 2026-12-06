# Volery CLI releases

Task list: [06-12-26-volery-cli-release-todo.md](06-12-26-volery-cli-release-todo.md).

Release via GitHub Actions on a `vMAJOR.MINOR.PATCH` tag. Manual runs
build the same downloads for inspection without publishing. Use the
repository's patched V; build native CLI binaries on Linux x64, Windows
x64, and both Mac architectures. Build steps only need read access.

Build the CLI and archive the tracked engine source from the same Git
commit. Embed that commit (not a moving branch or tag) in each release
binary. New games created by it use that snapshot as a Git submodule, so
dependency scripts can still check and initialize the engine's pinned
submodules. The standalone source archive is for browsing the snapshot;
like a GitHub source download, it omits submodule contents and Git metadata.

Validate the binary identity and template pin before packaging. Publish
only after all builds and packaging finish and the tag still resolves to
the packaged commit; provide SHA-256 checksums for user downloads.
