# Start a Volery game

After installing `volery` and the [system tools](../README.md#setup):

```sh
volery new mygame
cd mygame
volery run
```

[`src/main.v`](../cmd/volery/template/main.v) configures the app,
[`src/scene.v`](../cmd/volery/template/scene.v) creates the scene,
[`src/player.v`](../cmd/volery/template/player.v) handles input and movement,
and [`src/follow_camera.v`](../cmd/volery/template/follow_camera.v) handles
the third-person camera. Move the cube with WASD or the arrow keys, hold Shift
to run, and drag the mouse or press Q/E to orbit the camera. No game assets
are needed.

Use `volery new <dir> --no-setup` to generate the project and fetch the
engine without downloading its vendor submodules or preparing the
toolchain, libraries or shaders. You can also use `volery new .` in an
empty directory. Run `volery build` later to finish setup.

If setup times out, keep the project: `src/` and completed checkouts are
still there. Run `volery deps` from the project root to resume missing
checkouts. If the CLI reports a mismatch, inspect
`git -C volery submodule status --recursive` and the affected checkout
before retrying. An interrupted clone can leave a submodule at a different
commit with no files checked out. The CLI does not force checkouts over
possible local work.

`new` pins the engine as a Git submodule at `volery/`. A released CLI
defaults to the exact engine commit shown by `volery --version`; a CLI
built from source without a release stamp uses the remote default branch.
Use `--ref <commit>` to select a revision, `--volery <url-or-checkout>` to change the source,
or `--no-setup` to defer setup. `--clone`
uses a plain clone instead of a submodule; you then manage its revision
yourself. Commit `.v-version` and, for a submodule, `.gitmodules` and the
`volery` gitlink alongside the game source. Don't commit `build/`.

The project `.v-version` references the vendored engine's patches in order.
Both dev and release builds use that pin through vvm, which keeps a separate
compiler for each project checkout. After updating the engine, run
`volery sync` (rewrites `.v-version` from the engine), then
`volery toolchain install` and `volery deps` for the targets you use. Always
run plain V or vvm commands from the project root, not inside `volery/`.

## Without the CLI

This Git Bash/POSIX shell recipe makes the same layout. Install vvm and
activate its shell integration first (see the [engine setup](../README.md#2-install-v-at-the-pinned-commit)).

```sh
mkdir mygame
cd mygame
git init
git submodule add https://github.com/struckchure/volery.git volery
git submodule update --init --recursive
mkdir src
cp volery/cmd/volery/template/*.v src/
sed 's|^[[:space:]]*patch[[:space:]][[:space:]]*|patch volery/|' volery/.v-version > .v-version
for patch in volery/.v-patches/*.patch; do
    [ ! -f "$patch" ] || printf 'patch %s\n' "$patch" >> .v-version
done
printf '/build/\n/screenshot-*.png\n' > .gitignore
vvm install --strict
v run volery/tools/deps.vsh
v run volery/tools/shaders.vsh
v run src
```

The engine directory must be named `volery`; keep game sources under `src/`.
Putting `main.v` beside `volery/` changes module resolution in this V pin.
No `v.mod`, global Volery install or symlinks are needed. For Windows, use
`-cc gcc` and the SDL3 DLL directory on PATH with plain V (see the README).

## Other targets

`volery build` and `volery run` prepare the pinned V, missing native
dependencies, engine submodules and shader tables for the requested target.
They create a missing project `.v-version` from the vendored engine, but
won't replace an existing, mismatched pin; use `volery sync` after updating
the engine. Setup initializes missing submodules without switching existing
ones to a different revision. Use `volery doctor --target <target>` to
check system tools without installing V, or `volery deps --target <target>`
to prepare dependencies ahead of time. `--no-setup`
skips automatic dependency and shader preparation; `run --no-build` only
launches an existing artifact. A build writes to `build/<target>/<program>-<source-id>/`;
the ID distinguishes programs with the same name. Explicit profiles and
desktop OpenGL append `-release`, `-debug`, or `-gl` to the directory name.
Pass the same flags to `run --no-build` (or `serve` for web) to select that
build. Rebuild once before reusing an artifact from the old layout.
`volery clean [<program>] --target <target>` removes the output for that
target (it keeps Android's debug keystore).

- **Web:** `volery run --target web --env KEY=value` prints a localhost URL
  with the query `?KEY=value`. The built-in Veb server needs no Python and
  runs until Ctrl-C or `--timeout`. Open the URL yourself, pass `--open`
  to launch your default browser, or use `--headless` to capture
  `screenshot.png` with Chrome and exit. `volery serve
  [<program-or-build-dir>] --port 8000` serves an existing build;
  an explicit build directory works without a Volery checkout.
  To ship already-recorded shader keys without launching the game during
  the build, use `--precompiled-shaders --shader-keys keys.txt --shader-keys-only`.
  URL query values are visible in the browser; don't pass secrets this way.
- **iOS:** `volery run --target ios` uses a single booted simulator. Use
  `--simulator <name-or-UDID>` to choose one. If the CLI boots it, the CLI
  shuts it down after the run; simulators already booted are left alone.
  For a physical device, set `VOLERY_IOS_SIGN_IDENTITY` and
  `VOLERY_IOS_PROFILE`, then use `--device --udid <id>` (from
  `xcrun devicectl list devices`). `--bundle-id` overrides the generated ID.
- **Android:** Build on macOS or Linux; Windows-host Android builds are not
  supported. With an arm64 emulator booted or a phone connected,
  `volery run --target android --serial <id>` installs the APK, launches the
  activity and follows its log. Omit `--serial` if exactly one device is
  online. `--package` overrides the generated package name. The APK is
  debug-signed by default, even with an optimized build. The CLI doesn't
  start or stop the emulator itself. If a previous install used another
  signing key, use that same keystore or choose a different `--package`;
  the CLI won't uninstall the existing app and erase its data.
  If Android cannot confirm a clean exit, the CLI reports failure rather
  than treating a missing process or a lost connection as success.

`--env KEY=value` is repeatable. On desktop it sets the child environment;
on iOS it uses the launcher environment; on Android it uses the debug APK's
private files directory via `adb run-as`. Game projects can ship an
`assets/` directory alongside `src/`; the engine shader sources ship
separately. The starter game's input is keyboard and mouse — use
`volery run touch_input --target ios` or `--target android` in the engine
checkout to try touch.

Without the CLI, use `v run volery/tools/deps.vsh --web` (or `--ios`,
`--android`) from the game root; initialize `volery/vendor/SDL` for web or
Android (`git -C volery submodule update --init --checkout vendor/SDL`).
Then `v run volery/tools/platform.vsh <target> src --project --name mygame --out build/<target>/mygame`.
The script prints the commands to serve, install or launch the result.

No cross-compiling desktop binaries, store packaging, hot reload or
automatic emulator provisioning yet. Native Linux and Windows CLI runs
remain [to be verified](../tasks/30-11-26-non-macos-verification-todo.md).

## Faster repeat builds on macOS

By default, `volery build` and `volery run` reuse an unchanged macOS
development executable in game projects with a vendored engine. The first
build compiles with system Clang and records its inputs. Later builds recheck
those inputs and the executable before skipping compilation. A source,
dependency or toolchain change still triggers a build.

Pass `--nocache` to skip executable reuse and build normally. This does
not clear caches or change V's own compiler-cache settings. Reuse is not
incremental compilation and does not apply to `--debug`, `--release`,
or other platforms. Custom build flags, SDK overrides and other inputs
that cannot be verified also fall back to a normal build.
`run --no-build` instead launches an existing executable without checking
whether it is current; it cannot be combined with `--nocache`.

## Build a loose V file

For a desktop program outside a game project, keep a separate engine
checkout named `volery`. For example, clone the release into V's default
module directory:

```sh
git clone --branch v0.1.0 --recurse-submodules https://github.com/struckchure/volery.git ~/.vmodules/volery
```

Then run these from your program's directory:

```sh
volery build main.v
```

The CLI uses the engine checkout's patched V and writes output to your
local `build/`. You can reuse the same checkout across projects; `volery
deps` keeps its native libraries in that checkout. Set `VOLERY_ROOT` if
you keep the checkout elsewhere, or use V's `VMODULES` setting. This flow
requires a CLI with installed-engine discovery; it is not in `v0.1.0`.
`v install --git <url>` is not supported yet: VPM requires a root `v.mod`,
and that layout trips module-resolution and compiler bugs at Volery's V pin.
