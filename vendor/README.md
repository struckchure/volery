# vendor/

Third-party code Volery builds against. The V bindings live in `internal/<name>`, imported as `volery.internal.<name>`; the engine modules are in `pkg/`. This directory holds only upstream code and binaries, unmodified: no patches (D3, D14).

| Path | What | How it gets here |
|---|---|---|
| `sokol/` | [floooh/sokol](https://github.com/floooh/sokol) at `f3a42297dfe64edb390deaa5883728a558499eb5` (2026-11-08). `internal/sokol_gfx` compiles `sokol_gfx.h` and `sokol_log.h` from it. | git submodule (`git clone --recurse-submodules`, or `git submodule update --init`) |
| `SDL/` | [libsdl-org/SDL](https://github.com/libsdl-org/SDL) at tag `release-3.4.20` (`f00dc919ca35b9756316e86c4777392de442f9b2`). Only Linux builds from it. | git submodule with `update = none`: `tools/deps.vsh` checks it out on Linux |
| `wuffs/` | [google/wuffs-mirror-release-c](https://github.com/google/wuffs-mirror-release-c) at tag `v0.4.0-alpha.11` (`60ff5c2f589c52540fe18587e4381a3b0f667a39`): Wuffs' single-file C release. `internal/wuffs` decodes PNG, JPEG, BMP, TGA and QOI with it. v0.4 is still tagged alpha, but it is the first release with JPEG, TGA and QOI. | git submodule |
| `stb/` | [nothings/stb](https://github.com/nothings/stb) at `6b5799bae8a1fe3792691ef4b72ae26434c3e799` (master, 2026-11-19). `internal/stb_vorbis` decodes Ogg Vorbis with its `stb_vorbis.c` (v1.25), memory API only. Public domain or MIT (the file's end; `LICENSE`). Only `stb_vorbis.c` is compiled. | git submodule |
| `dr_libs/` | [mackron/dr_libs](https://github.com/mackron/dr_libs) at tag `wav-0.14.6` (`35b5c392cc15456736c440a68dbe073178bbffe0`, 2026-10-31). `internal/dr_wav` decodes WAV with its `dr_wav.h` (v0.14.6), memory API only, linked only by `-d volery_wav` builds (Bevy's `wav` feature). Public domain or MIT No Attribution (`LICENSE`). Only `dr_wav.h` is compiled. | git submodule |
| `freetype/` | [freetype/freetype](https://github.com/freetype/freetype) (GitHub mirror of FreeType) at `37515cf56ba3349656049edbed89ffc6f6466f2d` (tag `VER-2-15-0`, 2026-10-11). `internal/freetype` loads fonts and rasterises glyphs (Phase 8 text; Bevy uses Swash). FreeType License (FTL), chosen over GPLv2 (`LICENSE.TXT`). | git submodule; built by `tools/deps.vsh` |
| `harfbuzz/` | [harfbuzz/harfbuzz](https://github.com/harfbuzz/harfbuzz) at `ed51d202cfd0c29372d3ee056eb0dc715688a410` (tag `15.2.0`, 2026-11-19). `internal/harfbuzz` shapes text; Bevy's HarfRust is a port of it (D6). Old MIT licence (`COPYING`). | git submodule; built by `tools/deps.vsh` |
| `SheenBidi/` | [mta452/SheenBidi](https://github.com/mta452/SheenBidi) at `cfe430e7375a7845b679adae9d51dac6deaa8858` (tag `v3.0.0`, 2026-01-24). `internal/sheenbidi`: Unicode bidi (UAX #9) and script runs. Apache 2.0. | git submodule; built by `tools/deps.vsh` |
| `libunibreak/` | [adah1972/libunibreak](https://github.com/adah1972/libunibreak) at `ff24f284a567a006c183b3507b6c650d6ec68b94` (tag `libunibreak_8_0_1`, 2026-11-16). `internal/unibreak`: line, word and grapheme breaks (UAX #14, #29), no dictionaries. zlib licence. | git submodule; built by `tools/deps.vsh` |
| `glslang/` | [KhronosGroup/glslang](https://github.com/KhronosGroup/glslang) at `ba1640446f3826a518721d1f083f3a8cca1120c3` (2025-04-11). GLSL to SPIR-V for run-time shader compilation. These four commits are the ones [floooh/sokol-tools](https://github.com/floooh/sokol-tools) pins in `ext/`, so our output can match sokol-shdc's. | git submodule; built by `tools/deps.vsh --spirv` |
| `SPIRV-Tools/` | [KhronosGroup/SPIRV-Tools](https://github.com/KhronosGroup/SPIRV-Tools) at `3f7cbaf327681af51ba65bc83bd1e42ddb9681b2` (2025-04-14). The optimizer passes sokol-shdc runs on glslang's output. | git submodule; built by `tools/deps.vsh --spirv` |
| `SPIRV-Headers/` | [KhronosGroup/SPIRV-Headers](https://github.com/KhronosGroup/SPIRV-Headers) at `7c2f5333e9c662620581361dffc327a99800bb52` (2025-04-09). Headers SPIRV-Tools builds against. | git submodule |
| `SPIRV-Cross/` | [KhronosGroup/SPIRV-Cross](https://github.com/KhronosGroup/SPIRV-Cross) at `68300dc07ac3dc592dbbdb87e02d5180f984ad12` (2025-04-11). SPIR-V to MSL, HLSL and GLSL, with reflection, through its C API. | git submodule; built by `tools/deps.vsh --spirv` |
| `tracy/` | [wolfpld/tracy](https://github.com/wolfpld/tracy) at tag `v0.15.0` (`f2a4f2529e7e71844c9e434b877770a21ecf7587`, 2026-11-05). `internal/tracy` sends spans to the Tracy profiler through the client's C API (`public/tracy/TracyC.h`), only in builds with `-d volery_trace_tracy` (Bevy's `trace_tracy`). BSD-3 (`LICENSE`). Only `public/TracyClient.cpp` is compiled. | git submodule; built by `tools/deps.vsh --tracy` |
| `taffy/` | [DioxusLabs/taffy](https://github.com/DioxusLabs/taffy) at tag `v0.14.0` (`77f385683c1d698c91a23a259f87fdddf26925fb`), the version Bevy pins. **Test data only, never built:** `tools/taffy_fixtures.vsh` converts its `tests/xml` fixtures into the generated tests of `pkg/ui/layout` (the Taffy port is pure V). MIT. | git submodule; only needed to regenerate the fixtures |
| `bin/` | Downloaded and built binaries. **Git-ignored**: never commit anything here. | `v run tools/deps.vsh` |

## vendor/bin

| Path | Source | Check |
|---|---|---|
| `bin/sokol-shdc/f32f75b0/<platform>/sokol-shdc` | [floooh/sokol-tools-bin](https://github.com/floooh/sokol-tools-bin) `f32f75b0809f08e7cf9f5f456bc16b3f3576e981` (2026-11-05), the last build before the sokol commit above | sha256 per platform in `tools/deps.vsh`; fetched only on request (`--sokol-shdc`, `--path`, `--all`) since shaders compile at run time: the reference of `tools/shader_parity.vsh` and the Phase 0 spike's header compiler |
| `bin/sdl3/3.4.20/macos/SDL3.framework` | `SDL3-3.4.20.dmg` from the [release](https://github.com/libsdl-org/SDL/releases/tag/release-3.4.20): the `macos-arm64_x86_64` slice of its xcframework | sha256 `36b7e4ce…` (GitHub's asset digest) |
| `bin/sdl3/3.4.20/windows/` | `SDL3-devel-3.4.20-mingw.tar.gz` from the release: its `x86_64-w64-mingw32` tree (`include/`, `lib/`, `bin/SDL3.dll`) | sha256 `d2d3bf3f…` |
| `bin/sdl3/3.4.20/linux/` | `vendor/SDL` built with CMake (Release, no tests or examples; extra options from `SDL3_CMAKE_ARGS`) | the submodule commit, kept in `.commit` |
| `bin/sdl3/3.4.20/ios/SDL3.framework`, `bin/sdl3/3.4.20/ios-simulator/SDL3.framework` | the same dmg: the `ios-arm64` and `ios-arm64_x86_64-simulator` slices of its xcframework; fetched only by `tools/deps.vsh --ios` (macOS), for `tools/platform.vsh ios` | sha256 `36b7e4ce…`, kept in each `.sha256` |
| `bin/sdl3/3.4.20/android-arm64/` (`include/`, `lib/libSDL3.so`) | `vendor/SDL` built with CMake and the NDK's `android.toolchain.cmake` (arm64-v8a, API 26, Release, shared only, no tests, examples or `SDL3.jar`); built only by `tools/deps.vsh --android`, for `tools/platform.vsh android` (which compiles SDL's Java from `vendor/SDL/android-project/` into each APK) | the submodule commit, kept in `.commit` |
| `bin/spirv/<id>/` (`include/`, `lib/`) | the four SPIR-V submodules above, built with CMake (Release, static, no tests or executables; glslang without HLSL input or its optimizer hook, SPIRV-Cross with the C API and the GLSL, HLSL and MSL backends). `<id>` is the first 8 hex digits of the sha256 of the four commits; no release binaries exist for these commits. Beside them, `volery_glslang.o` and `volery_spirv_cross.o`: the C++ glue of `internal/glslang` and `internal/spirv_cross`, compiled with `-O2 -std=c++17` (`$CXX`, else `c++`; `g++` on Windows) | the commits, kept in `.commit`; each glue object rebuilt when its source or command changes (`volery_<name>.stamp`) |
| `bin/dr_libs/35b5c392/volery_dr_wav.o` | `internal/dr_wav/volery_dr_wav.c` compiled with dr_wav at `-O2`, like Wuffs | rebuilt when the glue, the dr_libs commit or the command changes (`.stamp`) |
| `bin/stb/6b5799ba/volery_stb_vorbis.o` | `internal/stb_vorbis/volery_stb_vorbis.c` compiled with stb_vorbis at `-O2`, like Wuffs | rebuilt when the glue, the stb commit or the command changes (`.stamp`) |
| `bin/<freetype, harfbuzz, SheenBidi, libunibreak>/<first 8 of commit>/lib<name>.a` | the text libraries compiled from their own sources (fixed lists in `tools/deps.vsh`, `CLib`) with `-O2` by `$CC`/`$CXX` and archived with `$AR`; FreeType with only the modules in `internal/freetype/volery_ftmodule.h` plus the glue `volery_freetype.c`; HarfBuzz from `src/harfbuzz.cc` (C++17, no exceptions or RTTI); SheenBidi as its unity build | rebuilt when the commit, the commands or our glue change (`.stamp`) |
| `bin/tracy/f2a4f252/libtracy.a` | `public/TracyClient.cpp` compiled with `-O2 -std=c++17 -DTRACY_ENABLE` (`$CXX`, else `c++`; `g++` on Windows) and archived with `$AR`; built only on request (`--tracy`) | rebuilt when the commit or the command changes (`.stamp`) |
| `bin/wuffs/60ff5c2f/volery_wuffs.o` | `internal/wuffs/volery_wuffs.c` compiled with Wuffs at `-O2` (`$CC`, else `cc`; `gcc` on Windows) | rebuilt when the glue, the Wuffs commit or the command changes (`.stamp`) |
| `bin/<lib>/<id>/ios/…`, `bin/<lib>/<id>/ios-simulator/…` | iOS builds of the C glue objects, text libraries and SPIR-V libraries (with their glue) above, same names and layout one directory down: cross-compiled for arm64, iOS 15+, by `xcrun -sdk iphoneos\|iphonesimulator clang` and `ar` (CMake's iOS toolchain, `CMAKE_SYSTEM_NAME=iOS`, for the SPIR-V libraries); built only by `tools/deps.vsh --ios` (macOS with Xcode). `tools/platform.vsh ios` links them in place of the host builds the bindings name. A new host SPIR-V build replaces `bin/spirv/<id>/`, iOS builds included | as the host build (`.stamp`, `.commit`), per target |
| `bin/<lib>/<id>/android-arm64/…` | Android builds of the same objects and libraries, same names and layout one directory down: cross-compiled for arm64-v8a, API 26+, by the NDK's `aarch64-linux-android26-clang` and `llvm-ar` (NDK `29.0.14206865` under `$ANDROID_HOME/ndk/`, or `$ANDROID_NDK_HOME`; the NDK's CMake toolchain file with `ANDROID_STL=c++_static` for the SPIR-V libraries); built only by `tools/deps.vsh --android`. `tools/platform.vsh android` links them into the APK's `libmain.so`. A new host SPIR-V build replaces `bin/spirv/<id>/`, Android builds included | as the host build (`.stamp`, `.commit`), per target |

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

dr_libs' files at the pinned commit (checked when the submodule was added, 2026-12-02):

```
fad60f1e360d6de726efc1b9a7985610c89c551719e3f110e8b992f0e1f308cd  dr_wav.h
dd1c647e6f767f8ff4b2dfae0fed314726600a01e0cf1ef556afddd5fa96ff15  LICENSE
```

## Bumping a dependency

- **sokol:** `git -C vendor/sokol fetch --depth 1 origin <commit> && git -C vendor/sokol checkout <commit>`, then pick the matching `sokol-tools-bin` commit and its hashes in `tools/deps.vsh`. Update this file.
- **Wuffs:** check out the new tag in `vendor/wuffs`, then update `wuffs_commit` in `tools/deps.vsh` and the object path in `internal/wuffs/wuffs.c.v`.
- **stb:** check out the new commit in `vendor/stb`, then update `stb_commit` in `tools/deps.vsh`, the object path in `internal/stb_vorbis/stb_vorbis.c.v`, and this file.
- **dr_libs:** check out the new `wav-*` tag in `vendor/dr_libs`, then update `dr_libs_commit` in `tools/deps.vsh`, the object path in `internal/dr_wav/dr_wav.c.v`, and this file.
- **FreeType, HarfBuzz, SheenBidi, libunibreak:** check out the new commit in `vendor/<name>`, update its `CLib` commit (and source list, if upstream moved files) in `tools/deps.vsh`, the archive path in `internal/<binding>/<binding>.c.v`, and this file.
- **glslang, SPIRV-Tools, SPIRV-Headers, SPIRV-Cross:** move all four together to the commits a newer floooh/sokol-tools pins in `ext/` (and the matching `sokol-tools-bin`), then update `spirv_libs` in `tools/deps.vsh` and this file.
- **Taffy:** check out the new tag in `vendor/taffy`, run `v run tools/taffy_fixtures.vsh`, port the algorithm changes in `pkg/ui/layout` until the fixtures pass, and update this file and `pkg/ui/layout/FIXTURES.md`.
- **SDL3:** check out the new tag in `vendor/SDL` and update `sdl3_version`, `sdl3_commit` and the two release hashes in `tools/deps.vsh`, the version in the `internal/sdl3/sdl3.c.v` paths, and this file.

## Adding a C library

Prefer an existing C library over writing one in V when it gets the MVP there faster:

1. Add its source as a submodule under `vendor/<name>` (with `shallow = true`). Libraries that need a build step get a step in `tools/deps.vsh` that writes into `vendor/bin/<name>/`, using a release binary where upstream publishes one.
2. Write the V bindings in `internal/<name>`, with `#flag -I @DIR/../../vendor/<name>`.
3. Add `volery.internal.<name>` and the modules allowed to import it to the allowlist in `docs/modules.md`.
