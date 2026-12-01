# vendor/

Third-party code Volery builds against. The V bindings live in `internal/<name>`, imported as `volery.internal.<name>`; the engine modules are in `pkg/`. This directory holds only upstream code and binaries, unmodified: no patches (D3, D14).

| Path | What | How it gets here |
|---|---|---|
| `sokol/` | [floooh/sokol](https://github.com/floooh/sokol) at `f3a42297dfe64edb390deaa5883728a558499eb5` (2026-11-08). `internal/sokol_gfx` compiles `sokol_gfx.h` and `sokol_log.h` from it. | git submodule (`git clone --recurse-submodules`, or `git submodule update --init`) |
| `SDL/` | [libsdl-org/SDL](https://github.com/libsdl-org/SDL) at tag `release-3.4.20` (`f00dc919ca35b9756316e86c4777392de442f9b2`). Only Linux builds from it. | git submodule with `update = none`: `tools/deps.vsh` checks it out on Linux |
| `wuffs/` | [google/wuffs-mirror-release-c](https://github.com/google/wuffs-mirror-release-c) at tag `v0.4.0-alpha.11` (`60ff5c2f589c52540fe18587e4381a3b0f667a39`): Wuffs' single-file C release. `internal/wuffs` decodes PNG, JPEG, BMP, TGA and QOI with it. v0.4 is still tagged alpha, but it is the first release with JPEG, TGA and QOI. | git submodule |
| `stb/` | [nothings/stb](https://github.com/nothings/stb) at `6b5799bae8a1fe3792691ef4b72ae26434c3e799` (master, 2026-11-19). `internal/stb_vorbis` decodes Ogg Vorbis with its `stb_vorbis.c` (v1.25), memory API only. Public domain or MIT (the file's end; `LICENSE`). Only `stb_vorbis.c` is compiled. | git submodule |
| `glslang/` | [KhronosGroup/glslang](https://github.com/KhronosGroup/glslang) at `ba1640446f3826a518721d1f083f3a8cca1120c3` (2025-04-11). GLSL to SPIR-V for run-time shader compilation. These four commits are the ones [floooh/sokol-tools](https://github.com/floooh/sokol-tools) pins in `ext/`, so our output can match sokol-shdc's. | git submodule; built by `tools/deps.vsh --spirv` |
| `SPIRV-Tools/` | [KhronosGroup/SPIRV-Tools](https://github.com/KhronosGroup/SPIRV-Tools) at `3f7cbaf327681af51ba65bc83bd1e42ddb9681b2` (2025-04-14). The optimizer passes sokol-shdc runs on glslang's output. | git submodule; built by `tools/deps.vsh --spirv` |
| `SPIRV-Headers/` | [KhronosGroup/SPIRV-Headers](https://github.com/KhronosGroup/SPIRV-Headers) at `7c2f5333e9c662620581361dffc327a99800bb52` (2025-04-09). Headers SPIRV-Tools builds against. | git submodule |
| `SPIRV-Cross/` | [KhronosGroup/SPIRV-Cross](https://github.com/KhronosGroup/SPIRV-Cross) at `68300dc07ac3dc592dbbdb87e02d5180f984ad12` (2025-04-11). SPIR-V to MSL, HLSL and GLSL, with reflection, through its C API. | git submodule; built by `tools/deps.vsh --spirv` |
| `bin/` | Downloaded and built binaries. **Git-ignored**: never commit anything here. | `v run tools/deps.vsh` |

## vendor/bin

| Path | Source | Check |
|---|---|---|
| `bin/sokol-shdc/f32f75b0/<platform>/sokol-shdc` | [floooh/sokol-tools-bin](https://github.com/floooh/sokol-tools-bin) `f32f75b0809f08e7cf9f5f456bc16b3f3576e981` (2026-11-05), the last build before the sokol commit above | sha256 per platform in `tools/deps.vsh`; fetched only on request (`--sokol-shdc`, `--path`, `--all`) since shaders compile at run time: the reference of `tools/shader_parity.vsh` and the Phase 0 spike's header compiler |
| `bin/sdl3/3.4.20/macos/SDL3.framework` | `SDL3-3.4.20.dmg` from the [release](https://github.com/libsdl-org/SDL/releases/tag/release-3.4.20): the `macos-arm64_x86_64` slice of its xcframework | sha256 `36b7e4ce…` (GitHub's asset digest) |
| `bin/sdl3/3.4.20/windows/` | `SDL3-devel-3.4.20-mingw.tar.gz` from the release: its `x86_64-w64-mingw32` tree (`include/`, `lib/`, `bin/SDL3.dll`) | sha256 `d2d3bf3f…` |
| `bin/sdl3/3.4.20/linux/` | `vendor/SDL` built with CMake (Release, no tests or examples; extra options from `SDL3_CMAKE_ARGS`) | the submodule commit, kept in `.commit` |
| `bin/spirv/<id>/` (`include/`, `lib/`) | the four SPIR-V submodules above, built with CMake (Release, static, no tests or executables; glslang without HLSL input or its optimizer hook, SPIRV-Cross with the C API and the GLSL, HLSL and MSL backends). `<id>` is the first 8 hex digits of the sha256 of the four commits; no release binaries exist for these commits. Beside them, `volery_glslang.o` and `volery_spirv_cross.o`: the C++ glue of `internal/glslang` and `internal/spirv_cross`, compiled with `-O2 -std=c++17` (`$CXX`, else `c++`; `g++` on Windows) | the commits, kept in `.commit`; each glue object rebuilt when its source or command changes (`volery_<name>.stamp`) |
| `bin/stb/6b5799ba/volery_stb_vorbis.o` | `internal/stb_vorbis/volery_stb_vorbis.c` compiled with stb_vorbis at `-O2`, like Wuffs | rebuilt when the glue, the stb commit or the command changes (`.stamp`) |
| `bin/wuffs/60ff5c2f/volery_wuffs.o` | `internal/wuffs/volery_wuffs.c` compiled with Wuffs at `-O2` (`$CC`, else `cc`; `gcc` on Windows) | rebuilt when the glue, the Wuffs commit or the command changes (`.stamp`) |

sokol's files at the pinned commit (checked when the submodule replaced the old `thirdparty/sokol` copy):

```
6bbf17e7a9afab7846a927749dc503a83843ba46b2eb1dbbcccda0f0179a50fb  sokol_gfx.h
a8d55de21694410740e752ea8e57c4103d5951d20339ba9712e24232adef9a42  sokol_log.h
72f9367756dba68918b8955092c14503934681862eee33cc16495a02f40025ef  LICENSE
```

stb's files at the pinned commit (checked when the submodule was added, 2026-11-30):

```
97a8febc738e6a29fafc8d8bc557c7f17ad3db7ba6544485f59395cc6008b764  stb_vorbis.c
eb36e45c704dd0b59730115523e089b051852625b4db0a6fe76c991900af20e7  LICENSE
```

## Bumping a dependency

- **sokol:** `git -C vendor/sokol fetch --depth 1 origin <commit> && git -C vendor/sokol checkout <commit>`, then pick the matching `sokol-tools-bin` commit and its hashes in `tools/deps.vsh`. Update this file.
- **Wuffs:** check out the new tag in `vendor/wuffs`, then update `wuffs_commit` in `tools/deps.vsh` and the object path in `internal/wuffs/wuffs.c.v`.
- **stb:** check out the new commit in `vendor/stb`, then update `stb_commit` in `tools/deps.vsh`, the object path in `internal/stb_vorbis/stb_vorbis.c.v`, and this file.
- **glslang, SPIRV-Tools, SPIRV-Headers, SPIRV-Cross:** move all four together to the commits a newer floooh/sokol-tools pins in `ext/` (and the matching `sokol-tools-bin`), then update `spirv_libs` in `tools/deps.vsh` and this file.
- **SDL3:** check out the new tag in `vendor/SDL` and update `sdl3_version`, `sdl3_commit` and the two release hashes in `tools/deps.vsh`, the version in the `internal/sdl3/sdl3.c.v` paths, and this file.

## Adding a C library

Prefer an existing C library over writing one in V when it gets the MVP there faster:

1. Add its source as a submodule under `vendor/<name>` (with `shallow = true`). Libraries that need a build step get a step in `tools/deps.vsh` that writes into `vendor/bin/<name>/`, using a release binary where upstream publishes one.
2. Write the V bindings in `internal/<name>`, with `#flag -I @DIR/../../vendor/<name>`.
3. Add `volery.internal.<name>` and the modules allowed to import it to the allowlist in `docs/modules.md`.
