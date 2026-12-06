# CLI releases

Download your platform's CLI archive from [GitHub Releases](https://github.com/struckchure/volery/releases).
The archives contain `volery` (or `volery.exe`). Extract it into a directory
on PATH and run `volery --version`. Compare the SHA-256 digest of your
download with the corresponding entry in `SHA256SUMS`. You still need
[vvm and the target's development tools](../README.md#setup) to build a game.

Every release contains an `ENGINE_COMMIT` file and a
`volery-source.tar.gz` snapshot of that commit, including the template,
`.v-version`, and `.v-patches/`. The released CLI uses **the same commit**
when you run `volery new`, even after `main` advances. It fetches the
commit through Git so the project can retain a pinned submodule and
initialize the engine's own submodules. The downloadable source archive
does not include Git metadata or submodule contents; use a Git checkout at
`ENGINE_COMMIT` if you want to [bootstrap by hand](start-a-game.md#without-the-cli).

## Preview or publish

Run **Volery CLI release** manually from the Actions tab to validate a
revision. Download the combined `volery-release` workflow artifact to try
the binaries and inspect the snapshot. Manual runs do not publish.

To publish, push a new `vMAJOR.MINOR.PATCH` tag at the commit to release.
The workflow builds for macOS (Apple silicon and Intel), Linux x64, and
Windows x64. It checks that every binary has the correct engine pin and
publishes only after all four builds and the source archive are ready.
