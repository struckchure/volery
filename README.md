# Volery

A port of the [Bevy](https://bevyengine.org) game engine (0.20) to pure [V](https://vlang.io), rendering through [sokol_gfx](https://github.com/floooh/sokol) (Metal, D3D11, GL) with windows and input from SDL3. The design follows Bevy's architecture (ECS, schedules, plugins, render sub-app, materials); see [spec.md](spec.md), [roadmap.md](roadmap.md) and the phase specs in [docs/phases](docs/phases).

## Status

**Overall: 100%** (15 of 15 roadmap phases done; 2026-12-05). [roadmap.md](roadmap.md) has the per-phase table; "done" means finished and verified on macOS.

| Platform | Backend | Status |
|---|---|---|
| macOS | Metal | Supported: every phase is verified here, with screenshot references |
| macOS | GL 4.1 | Supported: verified, used as the GLES3 / WebGL2 tier |
| Linux (X11, Wayland) | GL | Implemented, not yet verified (runs owed in CI) |
| Windows | D3D11 | Implemented, not yet verified (runs owed in CI) |
| iOS | Metal | Runs on the simulator and on an iPad (`demos/fps`, user-tested 2026-12-06; compiler patch L makes closures work on devices) |
| Android | GLES3 | Runs on the emulator and on a phone (`demos/fps`, user-tested 2026-12-06) |
| Web | WebGL2 | Supported: verified in headless Chrome and by the user's browser test (`volery run <program> --target web`); `demos/fps` runs at the default 256 closures per type |

The Linux and Windows runs are listed in [tasks/30-11-26-non-macos-verification-todo.md](tasks/30-11-26-non-macos-verification-todo.md). [demos/fps](demos/fps/README.md) has build and run steps for the web, iOS and Android.

## Volery and Bevy

TL;DR, from 10 examples both engines have, on an Apple M4 (macOS, Metal), optimised builds against Bevy 0.20.1:

- **Frame time:** Volery is faster in 7 of 10 examples, often 1.5–4 times (`3d_scene` 2.6 against 4.1 ms, `lighting` 1.6 against 6.8 ms). Bevy is faster in `volumetric_fog` (10.7 against 16.3 ms) and `tilemap_chunk` (3.1 against 5.7 ms); `2d_shapes` is a tie.
- **Memory:** Volery uses less in 9 of 10, usually 30–60 % less.
- **CPU time:** Volery uses 2–4 times less in most examples, because it runs one main thread where Bevy keeps a multi-threaded executor and a render thread busy.
- **Builds:** a first Volery build takes about 4 s against Bevy's 2 minutes, and a development rebuild 2.8 s against Bevy's 2.9 s. Optimised rebuilds go the other way: 16–20 s for Volery, 2–5 s for Bevy.

[docs/benchmark.md](docs/benchmark.md) has the full numbers, how they were measured and how to run them yourself.

## Setup

Install the system tools below, then build the `volery` CLI. For a game that vendors this engine, see [Start a game](docs/start-a-game.md), which also shows how to bootstrap without the CLI.

### 0. System tools

**macOS** (Apple silicon or Intel):

```sh
xcode-select --install     # Clang, Git and the Metal SDK
brew install cmake         # builds the C and C++ libraries (ninja is optional: brew install ninja)
```

Add `export V_MACOS_V3_NO_FALLBACK=1` to your shell profile. Without it, V's driver silently retries a failed build with an older bundled compiler.

**Linux** (Ubuntu or Debian; other distributions need the same packages under their own names):

```sh
sudo apt-get update
sudo apt-get install -y git build-essential cmake ninja-build pkg-config \
  libgl-dev libegl-dev libgl1-mesa-dri libglx-mesa0 mesa-utils \
  libx11-dev libxext-dev libxrandr-dev libxcursor-dev libxfixes-dev \
  libxi-dev libxss-dev libxtst-dev libxkbcommon-dev \
  libwayland-dev wayland-protocols libasound2-dev libpulse-dev
```

The submodules hold the libraries' source, so Linux needs a compiler and CMake to build them, plus the `-dev` packages for the system interfaces SDL3 links against: X11 and Wayland windows, GL and EGL, and ALSA and PulseAudio sound (macOS and Windows ship those in their SDKs, so `deps.vsh` downloads a prebuilt SDL3 there). `ninja-build` is optional; `deps.vsh` uses it when present. Rendering is GL; on Wayland, `SDL_VIDEO_DRIVER=wayland` selects it.

**Windows** (10 or 11, x64):

1. Install [Git for Windows](https://git-scm.com/download/win) (it brings Git Bash), [CMake](https://cmake.org/download/) and [MSYS2](https://www.msys2.org/).
2. In the MSYS2 UCRT64 shell: `pacman -S mingw-w64-ucrt-x86_64-gcc` (add `mingw-w64-ucrt-x86_64-ninja` for faster library builds).
3. Put MSYS2's `ucrt64\bin` (for example `C:\msys64\ucrt64\bin`) on `PATH`, so `gcc --version` works in Git Bash.
4. The CLI builds desktop programs with GCC. When using plain `v` instead, pass `-cc gcc` (or set `VFLAGS='-cc gcc'` in Git Bash).

Run the steps below in Git Bash. Rendering is D3D11 (OpenGL with `--gl`).

**Additional target tools:**

| Target | Install |
|---|---|
| Web | Emscripten (`emcc`, `em++`, `emcmake`) on PATH. Optional: Chrome or Chromium for `--headless`, or set `VOLERY_CHROME` to the browser executable. |
| iOS | Full Xcode on macOS, selected by `xcode-select`. Install an iOS runtime and create an arm64 simulator. Physical devices also need Developer Mode, a development signing identity and a matching provisioning profile. |
| Android | Build on macOS or Linux. Install JDK 17 or newer, SDK platform 36, build-tools 36.0.0, NDK 29.0.14206865 and platform-tools (`adb`). Set `ANDROID_HOME` (or `ANDROID_SDK_ROOT`), and set `ANDROID_NDK_HOME` if the NDK is outside the SDK. Boot an arm64 AVD or connect a phone with USB debugging. |

The native library builds also use Python 3. The cross-platform scripts need `rsync`, and Android packaging needs `zip`.

### 1. Check out as `volery`

There is no `v.mod` at the root, so V finds the `volery.*` modules through the directory name. The checkout must be called `volery` ([docs/modules.md](docs/modules.md)):

```sh
git clone --recurse-submodules https://github.com/struckchure/volery.git volery
cd volery
```

`--recurse-submodules` fetches vendor source, including `vendor/sokol`. In an existing clone, run `git submodule update --init --recursive`. `vendor/SDL` is skipped on purpose; `volery deps` checks it out when needed for Linux, web or Android.

### 2. Install V at the pinned commit

Volery is pinned to one V commit, in [.v-version](.v-version), plus the compiler patch in [.v-patches/](.v-patches) ([PATCHES.md](PATCHES.md) says why). [vvm](https://github.com/struckchure/vvm) builds exactly that, for this checkout only, on macOS, Linux and Windows:

```sh
curl -fsSL https://raw.githubusercontent.com/struckchure/vvm/main/install.sh | sh
eval "$(vvm shellenv)"   # in your shell profile: `v` is then the project V inside volery
vvm install              # build the pinned, patched V (~/.vvm/projects/volery-<hash>)
```

In PowerShell, use `vvm shellenv | Out-String | Invoke-Expression` instead. vvm needs Git and a C compiler. What `.v-version` may declare is in vvm's [`.v-version` reference](https://github.com/struckchure/vvm/blob/main/docs/v-version.md). Every V command in this README then uses the patched compiler, and `vvm which` prints its path. The first `vvm install` builds V from source and takes a few minutes.

### 3. Install `volery` and fetch dependencies

Download the CLI for your OS from [GitHub Releases](https://github.com/struckchure/volery/releases),
or build it from this checkout as shown below. Released binaries pin new
projects to the engine commit shipped with that release. See
[CLI releases](docs/cli-releases.md) for the downloads and release workflow.

```sh
v run cmd/volery install              # ~/.local/bin, or pass --prefix <bin-dir>
volery doctor                         # shows what's missing, with fixes
volery deps                           # optionally prepare desktop libraries now
volery deps --with texcomp,basis,exr    # optional extras used by some examples
volery deps --target web               # or ios / android, only as needed
```

Add the installation directory to PATH, or use `v run cmd/volery <command>` without installing. On Windows, run the CLI bootstrap with `v -cc gcc run cmd/volery install`.

`volery build` and `volery run` prepare the pinned compiler, missing engine submodules, native libraries and shader tables automatically. The first build can take a while. Use `--no-setup` to skip the CLI's setup checks, or `volery deps` to prepare dependencies ahead of time. System tools such as vvm and SDKs still need to be installed separately; `volery doctor` helps find what is missing.

`volery deps` runs `tools/deps.vsh` (native libraries in `vendor/bin/`) and `tools/shaders.vsh` (V shader tables). For setup without the CLI, run those scripts with `v run`. For the optional extras, also run `v run tools/deps.vsh --texcomp --basis --exr`.

Shaders are compiled at run time, the first time a program uses a variant, and kept in `shaders/gen/cache/` (and `assets/shaders/gen/cache/`) for later runs; changed `.glsl` files are picked up automatically. `v run tools/shaders.vsh --warm` compiles every variant listed in `variants.manifest` ahead of time.

**SDL3.** Only the window, input and render examples need it; headless examples and most tests do not.

| Platform | Where it comes from |
|---|---|
| macOS | `tools/deps.vsh` downloads the official SDL3 3.4.20 release into `vendor/bin/sdl3/3.4.20/macos/SDL3.framework`. Programs find it at run time through an rpath. Nothing to install. |
| Windows | `tools/deps.vsh` downloads the official mingw build into `vendor/bin/sdl3/3.4.20/windows`. The CLI copies `bin/SDL3.dll` next to its executables. If using plain `v`, copy it yourself or put that directory on PATH. |
| Linux | `tools/deps.vsh` builds the `vendor/SDL` submodule with CMake into `vendor/bin/sdl3/3.4.20/linux`. That needs CMake, a C compiler and SDL's build dependencies (X11 and/or Wayland development packages; see the [CI job](.github/workflows/ci.yml)). Pass extra CMake options in `SDL3_CMAKE_ARGS`. |

To use an installed SDL3 on macOS or Windows instead, build with `-d volery_system_sdl3`. That uses pkg-config on macOS (for Homebrew, `export PKG_CONFIG_PATH=/opt/homebrew/lib/pkgconfig`) and the release archive at `$SDL3_DIR` on Windows (the VC zip for MSVC).

## Running the examples

```sh
volery list
volery run hello_world
volery run examples/window/clear_color.v --env VOLERY_INTERACTIVE=1
volery run clear_color --target web               # print a localhost URL; Ctrl-C stops serving
volery run clear_color --target web --headless    # prints the screenshot path
volery run touch_input --target ios               # one booted iOS simulator
volery run touch_input --target android           # one online arm64 emulator or device
```

Use `volery build` to skip launch, `volery run --no-build` to reuse a build, and `volery serve` to serve an existing web build. Desktop defaults to the host backend and V's default build profile; `--release` selects `-prod`, `--debug` adds symbols, and `--gl` selects OpenGL. Web and mobile builds default to `-O2`; `--debug` selects `-O0 -g`. `--timeout <seconds>` stops the running app or server (exit 124 on timeout). Use `--dry-run` to see commands without executing them.

Explicit `--release`, `--debug`, and desktop `--gl` builds write to separate
directories. Use the same flags with `volery run --no-build` to select the
build you want to launch.

Inside the engine checkout, use a path or an unambiguous example/demo name. [examples/README.md](examples/README.md) describes their options and whether they exit on their own. In a game project, `volery run` defaults to `src/`. See [Start a game](docs/start-a-game.md) for mobile device selection, environment options and the manual bootstrap.

## Production builds

Run these from your game project's root. The CLI prepares missing dependencies
and shader tables, then prints the output path under `build/<target>/`.

```sh
volery build --release                           # optimized desktop executable for this OS
volery build --release --target web              # optimized WebAssembly and its web files
volery build --release --target android          # optimized APK
volery build --release --target ios --device     # iPhone/iPad .app; configure signing first
```

On desktop, `--release` selects V's `-prod` mode. Build each desktop target
on its own OS. Web and mobile already default to `-O2`, so `--release` is
optional for those targets. Use `volery run --release` to try the optimized
desktop build locally.

- **Web:** Upload `index.html` and its matching `.js`, `.wasm`, and `.data`
  files to the same directory on a static host. Serve `.wasm` as
  `application/wasm`. Veb is for local previews; deployment needs neither
  Veb nor Python.
- **Desktop:** An optimized executable isn't a complete distribution
  package. Include the assets, shader sources, and SDL3 runtime your game
  needs, and test the package outside your development checkout.
- **Mobile:** Android produces an APK that's debug-signed by default;
  iOS produces a `.app` and needs signing for a physical device. These
  commands don't produce store-ready packages. See
  [mobile setup and signing](docs/start-a-game.md#other-targets).

## Screenshot tests

`tools/screenshots.vsh` builds each example that has a config in [examples/ci](examples/ci). It runs each one with a real window and compares the screenshot with `examples/ci/reference/<name>.png`:

```sh
v run tools/screenshots.vsh                  # all examples; exit 1 on a mismatch
v run tools/screenshots.vsh clear_color      # only the named examples
v run tools/screenshots.vsh --backend gl     # GL instead of the platform default
v run tools/screenshots.vsh --update NAME    # rewrite a reference (review the PNG before committing it)
```

The references are Metal output. D3D11 and GL are compared within a tolerance, in CI.

## Checks and tests

```sh
v run tools/check.vsh            # full gate: V pin, layout, shaders, imports, fmt, vet, related example builds, tests
v -W test pkg/ecs                    # one module's tests
v -W test pkg/render/phase_test.v    # one test file
```

Commits don't wait for `tools/check.vsh`. Run the focused tests and examples of what you changed ([AGENTS.md](AGENTS.md)). The full check takes a while: it builds the examples related to your changes (not every one; examples are not run) and runs every test.

## Layout

| Path | What |
|---|---|
| `pkg/<module>` (`ecs`, `app`, `render`, `pbr`, `math`, …) | The engine: one V module per Bevy crate, imported as `volery.pkg.<module>` ([docs/modules.md](docs/modules.md)) |
| `internal/` | V bindings to C libraries (`internal/sokol_gfx`, `internal/sdl3`), imported as `volery.internal.<name>` |
| `vendor/` | The C libraries: git submodules, plus downloaded and built binaries in the git-ignored `vendor/bin/` ([vendor/README.md](vendor/README.md)) |
| `shaders/`, `assets/shaders/` | Engine GLSL and example program shaders, with their variant manifests |
| `examples/` | Examples ([examples/README.md](examples/README.md)), CI configs and reference screenshots |
| `cmd/volery/` | The `volery` CLI and starter game |
| `tools/` | Check, shader build, screenshot, dependency and toolchain scripts |
| `docs/` | Design notes, phase specs and module map |
| `tasks/` | Per-phase plans and task lists |
| `benchmark.md` | Deferred benchmarks, CI-only tests and open issues |
