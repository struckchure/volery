# The `volery` CLI and game projects

Task list: [06-12-26-volery-cli-todo.md](06-12-26-volery-cli-todo.md). Commits: `CLI<n>: …`.

## Goal

A game is its own project, outside this repository, with the engine vendored
and V built with the engine's compiler patches. Anyone can set one up by hand
with git and vvm; the `volery` CLI (Bevy CLI's `bevy new/build/run`) automates
it and builds and runs on every platform.

## A game project

```
mygame/
  .v-version   # the engine's V pin and vc lines, plus
               #   patch volery/.v-patches/<file>   (one line per patch file)
  src/main.v   # a cube moved on a ground plane, third-person camera, no assets
  volery/      # this repository, vendored (git submodule by default, or a clone)
  .gitignore   # build/
  README.md    # the steps by hand
```

The engine directory must be called `volery` (module lookup by directory name,
docs/modules.md); no symlinks. vvm applies `patch <path>` lines from
`.v-version`, so the project's V is the engine's patched V. `volery sync`
rewrites those lines after the vendored engine moves.

The game's sources are in `src/`, not beside `volery/`: V gives the engine's
modules a different identity when the main module's directory holds the
`volery/` directory (CLI0: `ecs.Pair[Q]` resolved as `curve.Pair[A, B]`, then
a V3 panic in `qualify_type_name`; a `v.mod` does not help, and V no longer
searches `modules/`). Bevy's `src/main.rs` has the same shape.

By hand, from the project root (vvm picks the V by the working directory, so
always run from there, never inside `volery/`): `git submodule add <url>
volery`; write `.v-version`; `vvm install`; `v run volery/tools/deps.vsh`;
`v run volery/tools/shaders.vsh`; `v run src`.

## The CLI

Source in `cmd/volery/` (a `main` module, vlib only; the template in
`cmd/volery/template/`, embedded). Installed with
`v -prod -o ~/.local/bin/volery cmd/volery` or `volery install`.

It works in a game project (program `.` by default; engine tools from
`volery/tools/`; output in `<project>/build/`) and in this repository
(examples and demos by name). It runs `v`, `tools/platform.vsh`,
`tools/deps.vsh`, `tools/shaders.vsh`, vvm and the platform tools; no build
logic of its own. `--dry-run` prints the commands.

| Command | What |
|---|---|
| `new <name> [--volery <url\|path>] [--ref <commit>] [--clone]` | Project layout above; then toolchain, deps, shaders |
| `sync` | Re-copy the pin, vc and patch lines from `volery/` |
| `toolchain [install]` | Pin, patches, whether this project's V is built and clean; `vvm install` |
| `doctor [--target T]` | What each target needs, what is missing, how to fix it |
| `deps [--target T] [--with …]` | The right deps.vsh flags per target, then shaders.vsh |
| `build [<program>] --target T` | Desktop: `v`; web, ios, android: platform.vsh |
| `run [<program>] --target T` | Build, then launch (below) |
| `serve [<program>\|<dir>]` | Static HTTP server for a web build |
| `list` | Examples and demos (in this repository) |
| `clean [<program>] [--target T]` | Remove build output (keeps the Android debug keystore) |

Targets: `macos`, `linux`, `windows`, `web`, `ios`, `android` (default: the
host). Flags: `--release`, `--debug`, `--gl`, `--env K=V`, `--timeout <s>`,
`--no-build`, `-- <args>`, and platform.vsh's own (`--device`, `--landscape`,
`--bundle-id`, `--package`, `--precompiled-shaders`, `--shader-keys`,
`--closure-pool`).

Run: desktop runs the binary; web serves, opens the browser with `--env` as
the URL query, stops the server on exit (`--headless`: headless Chrome,
screenshot, exit); iOS installs and launches on a booted (or booted-for-you)
simulator with `SIMCTL_CHILD_*` env, or `--device --udid <id>` with devicectl;
Android installs and launches on a booted arm64 emulator or connected device
and follows logcat. Android launch env goes through `adb run-as` to a
one-shot file in the APK's private files directory, not public activity
intent extras. The build tool writes a JSON manifest with the artifact path
and target ID; the CLI doesn't infer bundle names or package defaults.

Not now: `.ipa`/`.aab` packaging, store signing, watch/hot reload, x86_64
Android, cross-building Linux/Windows from macOS (dry-run tests only; runs in
tasks/30-11-26-non-macos-verification-todo.md), templates other than the cube.

## Risks (CLI0 spike)

- V resolving `volery.pkg.*` from `mygame/volery/` without v.mod or symlinks.
- `internal/*` `#flag`s (`@DIR/../../vendor/bin/…`) from the vendored copy.
- Shader tables and asset roots with the working directory at `mygame/`.
- platform.vsh for a program outside the checkout: output directory, assets
  (the program's own `assets/` or none, not the checkout's).
