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
| Web | WebGL2 | Supported: verified in headless Chrome and by the user's browser test (`v run tools/platform.vsh web <prog.v or dir>`, optional `--precompiled-shaders`); `demos/fps` runs at the default 256 closures per type |

The Linux and Windows runs are listed in [tasks/30-11-26-non-macos-verification-todo.md](tasks/30-11-26-non-macos-verification-todo.md). [demos/fps](demos/fps/README.md) has build and run steps for the web, iOS and Android.

## Setup

The steps are the same on every desktop platform once the system tools are in place; section 0 lists them per platform. Linux and Windows are implemented but not yet verified (see Status), so reports of what works and what fails there are welcome.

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
4. Build with GCC, as CI does: `export VFLAGS='-cc gcc'` in Git Bash (or pass `-cc gcc` to each `v` command).

Run the steps below in Git Bash. Rendering is D3D11 (GL with `-d volery_gl`).

### 1. Check out as `volery`

There is no `v.mod` at the root, so V finds the `volery.*` modules through the directory name. The checkout must be called `volery` ([docs/modules.md](docs/modules.md)):

```sh
git clone --recurse-submodules https://github.com/struckchure/volery.git volery
cd volery
```

`--recurse-submodules` fetches `vendor/sokol`. In an existing clone, run `git submodule update --init`. `vendor/SDL` is skipped on purpose; only Linux builds from it, and `tools/deps.vsh` checks it out there.

### 2. Install V at the pinned commit

Volery is pinned to one V commit, in [.v-version](.v-version), plus the compiler patch in [.v-patches/](.v-patches) ([PATCHES.md](PATCHES.md) says why). [vvm](https://github.com/struckchure/vvm) builds exactly that, for this checkout only, on macOS, Linux and Windows:

```sh
curl -fsSL https://raw.githubusercontent.com/struckchure/vvm/main/install.sh | sh
eval "$(vvm shellenv)"   # in your shell profile: `v` is then the project V inside volery
vvm install              # build the pinned, patched V (~/.vvm/projects/volery-<hash>)
```

In PowerShell, use `vvm shellenv | Out-String | Invoke-Expression` instead. vvm needs Git and a C compiler. What `.v-version` may declare is in vvm's [`.v-version` reference](https://github.com/struckchure/vvm/blob/main/docs/v-version.md). Every V command in this README then uses the patched compiler, and `vvm which` prints its path. The first `vvm install` builds V from source and takes a few minutes.

### 3. Fetch dependencies and build shaders

```sh
v run tools/deps.vsh --wuffs --stb-vorbis --dr-wav --spirv --text --zstd --texcomp --basis --exr
v run tools/shaders.vsh    # shader tables: shaders/gen/variants.v, assets/shaders/gen/variants.v
```

`tools/deps.vsh` puts SDL3, the C glue and the native libraries into `vendor/bin/` (hash-checked downloads; SDL3 built from source on Linux; the C and C++ libraries built with CMake). Without flags it fetches SDL3 and the C glue only; the flags add the libraries the examples use: images (`--wuffs`), Ogg and WAV audio (`--stb-vorbis`, `--dr-wav`), the shader compiler (`--spirv`), text (`--text`) and compressed textures (`--zstd`, `--texcomp`, `--basis`, `--exr`). It takes a while the first time; later runs skip what is already built.

Shaders are compiled at run time, the first time a program uses a variant, and kept in `shaders/gen/cache/` (and `assets/shaders/gen/cache/`) for later runs; changed `.glsl` files are picked up automatically. `v run tools/shaders.vsh --warm` compiles every variant listed in `variants.manifest` ahead of time.

**SDL3.** Only the window, input and render examples need it; headless examples and most tests do not.

| Platform | Where it comes from |
|---|---|
| macOS | `tools/deps.vsh` downloads the official SDL3 3.4.20 release into `vendor/bin/sdl3/3.4.20/macos/SDL3.framework`. Programs find it at run time through an rpath. Nothing to install. |
| Windows | `tools/deps.vsh` downloads the official mingw build into `vendor/bin/sdl3/3.4.20/windows`. Copy `bin/SDL3.dll` next to the program, or put that directory on `PATH`. Build with `-cc gcc`, as CI does. |
| Linux | `tools/deps.vsh` builds the `vendor/SDL` submodule with CMake into `vendor/bin/sdl3/3.4.20/linux`. That needs CMake, a C compiler and SDL's build dependencies (X11 and/or Wayland development packages; see the [CI job](.github/workflows/ci.yml)). Pass extra CMake options in `SDL3_CMAKE_ARGS`. |

To use an installed SDL3 on macOS or Windows instead, build with `-d volery_system_sdl3`. That uses pkg-config on macOS (for Homebrew, `export PKG_CONFIG_PATH=/opt/homebrew/lib/pkgconfig`) and the release archive at `$SDL3_DIR` on Windows (the VC zip for MSVC).

## Running the examples

```sh
v run examples/hello_world.v
VOLERY_INTERACTIVE=1 v run examples/window/clear_color.v
```

Run them from the repository root. [examples/README.md](examples/README.md) lists every example with what it does and how it runs (headless, scripted window, or render), plus the options.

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
| `tools/` | Check, shader build, screenshot, dependency and toolchain scripts |
| `docs/` | Design notes, phase specs and module map |
| `tasks/` | Per-phase plans and task lists |
| `benchmark.md` | Deferred benchmarks, CI-only tests and open issues |
