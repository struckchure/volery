#!/usr/bin/env -S v run

// deps.vsh sets up the binaries in vendor/bin/ (git-ignored; vendor/README.md):
// - sokol-shdc, the shader compiler matching the vendor/sokol submodule,
//   downloaded and sha256-checked, on request only: shaders are compiled at
//   run time now, and sokol-shdc is just tools/shader_parity.vsh's
//   reference and the Phase 0 spike's header compiler;
// - SDL3, which internal/sdl3 links against: the official release on macOS and
//   Windows, downloaded and sha256-checked; on Linux (no official binaries)
//   built with CMake from the vendor/SDL submodule;
// - volery_wuffs.o, internal/wuffs's C glue with Wuffs (vendor/wuffs),
//   compiled with -O2 by the C compiler ($CC, else cc; gcc on Windows);
// - volery_stb_vorbis.o, internal/stb_vorbis's C glue with stb_vorbis
//   (vendor/stb), compiled the same way;
// - volery_dr_wav.o, internal/dr_wav's C glue with dr_wav (vendor/dr_libs),
//   compiled the same way (linked only by `-d volery_wav` builds);
// - glslang, SPIRV-Tools and SPIRV-Cross static libraries, built with CMake
//   from their vendor/ submodules into vendor/bin/spirv/<id>/, with the C++
//   glue of internal/glslang and internal/spirv_cross (needs CMake, a C++
//   compiler and Python 3; a few minutes the first time);
// - the text libraries (Phase 8): FreeType, HarfBuzz, SheenBidi and
//   libunibreak, compiled from their vendor/ submodules with the C and C++
//   compilers ($CC/$CXX) into static libraries in
//   vendor/bin/<name>/<commit>/lib<name>.a (no CMake).
//
//   v run tools/deps.vsh             # everything for this machine but sokol-shdc (inits vendor/SDL on Linux)
//   v run tools/deps.vsh --sokol-shdc # also sokol-shdc for this machine
//   v run tools/deps.vsh --wuffs     # volery_wuffs.o only
//   v run tools/deps.vsh --stb-vorbis # volery_stb_vorbis.o only (combines with --wuffs)
//   v run tools/deps.vsh --dr-wav    # volery_dr_wav.o only (combines with --wuffs)
//   v run tools/deps.vsh --spirv     # the SPIR-V libraries and glue only (combines with --wuffs)
//   v run tools/deps.vsh --text      # the text libraries only (combines with --wuffs)
//   v run tools/deps.vsh --tracy     # the Tracy client only, for -d volery_trace_tracy
//   v run tools/deps.vsh --zstd      # zstd only
//   v run tools/deps.vsh --exr       # tinyexr only, for -d volery_exr
//   v run tools/deps.vsh --basis     # the Basis Universal transcoder, for -d volery_basis_universal
//   v run tools/deps.vsh --texcomp   # BC and ASTC encoders, for -d volery_compressed_image_saver
//   v run tools/deps.vsh --all      # also sokol-shdc for every platform
//   v run tools/deps.vsh --path      # sokol-shdc only; print its path
//   v run tools/deps.vsh --sdl3-path # SDL3 only; print its directory (Linux: vendor/SDL must be checked out)
//   v run tools/deps.vsh --ios       # macOS only: the iOS builds for tools/platform.vsh (below)
//   v run tools/deps.vsh --android   # the Android (arm64-v8a) builds for tools/platform.vsh (below)
//   v run tools/deps.vsh --web       # the web (wasm32, emscripten) builds for tools/platform.vsh (below)
//   v run tools/deps.vsh --check <target> # check for already-built files; no downloads or builds
//
// `--ios` sets up the same libraries for iOS devices and the simulator
// (arm64, iOS 15+), each in a `ios/` or `ios-simulator/` directory beside
// the host build: SDL3.framework from the release dmg's xcframework slices,
// and the C glue, text libraries and SPIR-V libraries cross-compiled with
// Xcode's clang (`xcrun -sdk iphoneos|iphonesimulator`; CMake's iOS
// toolchain for the SPIR-V libraries). tools/platform.vsh links them.
//
// `--android` sets up the same libraries for Android on arm64-v8a (API 26+)
// in an `android-arm64/` directory beside the host build, cross-compiled
// with the NDK's clang ($ANDROID_NDK_HOME, else the pinned NDK under
// $ANDROID_HOME/ndk/), and libSDL3.so built with CMake and the NDK's
// toolchain file from the vendor/SDL submodule (which must be checked out)
// into vendor/bin/sdl3/<version>/android-arm64/ (include/, lib/).
//
// `--web` sets up the same libraries for the web (wasm32, emscripten) in a
// `web/` directory beside the host build, compiled with emcc and em++ (on
// PATH; emscripten's CMake toolchain through `emcmake` for the SPIR-V
// libraries, with wasm exceptions so SPIRV-Cross can report errors), and a
// static libSDL3.a built the same way from the vendor/SDL submodule into
// vendor/bin/sdl3/<version>/web/ (include/, lib/).
//
// What is already there with the right hash or commit is not fetched or
// built again. On Linux, SDL3_CMAKE_ARGS adds CMake options (CI:
// -DSDL_WAYLAND=OFF).
import os
import crypto.sha256

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const vendor_bin = os.join_path(root, 'vendor', 'bin')

// Target is what a library is built for: the host (empty name; the
// default), an iOS device or simulator (`--ios`) or Android (`--android`),
// whose builds go in a `<name>/` directory beside the host build.
struct Target {
	name    string // directory: ios, ios-simulator, android-arm64, web
	sdk     string // xcrun -sdk name, also CMAKE_OSX_SYSROOT
	min     string // deployment target flag
	android bool   // built with the Android NDK
	web     bool   // built with emscripten (wasm32)
}

const host_target = Target{}

// ios_min_version is the oldest iOS the iOS builds run on (tools/platform.vsh
// keeps the same).
const ios_min_version = '15.0'

const ios_targets = [
	Target{'ios', 'iphoneos', '-miphoneos-version-min=${ios_min_version}', false, false},
	Target{'ios-simulator', 'iphonesimulator', '-mios-simulator-version-min=${ios_min_version}', false, false},
]

// android_api is the oldest Android API level (minSdk) the Android builds
// run on, and android_ndk_version the NDK used unless ANDROID_NDK_HOME names
// one (tools/platform.vsh keeps both the same).
const android_api = '26'
const android_ndk_version = '29.0.14206865'

const android_target = Target{
	name:    'android-arm64'
	android: true
}

// ndk_root is the Android NDK: $ANDROID_NDK_HOME, else
// $ANDROID_HOME/ndk/<android_ndk_version>.
fn ndk_root() !string {
	if ndk := os.getenv_opt('ANDROID_NDK_HOME') {
		return ndk
	}
	home := os.getenv_opt('ANDROID_HOME') or {
		os.getenv_opt('ANDROID_SDK_ROOT') or {
			return error('set ANDROID_HOME (the Android SDK) or ANDROID_NDK_HOME')
		}
	}
	ndk := os.join_path(home, 'ndk', android_ndk_version)
	if !os.is_dir(ndk) {
		return error('${ndk} is missing; install NDK ${android_ndk_version} or set ANDROID_NDK_HOME')
	}
	return ndk
}

// ndk_bin is the NDK's LLVM toolchain bin/ directory for this host.
fn ndk_bin() !string {
	host := $if macos {
		'darwin-x86_64' // a universal build, arm64 included
	} $else $if windows {
		'windows-x86_64'
	} $else {
		'linux-x86_64'
	}
	return os.join_path(ndk_root()!, 'toolchains', 'llvm', 'prebuilt', host, 'bin')
}

// web_target is the web: wasm32 through emscripten, single-threaded.
const web_target = Target{
	name: 'web'
	web:  true
}

// web_cxx_flags are added to every C++ compile of a web build: wasm
// exceptions, so SPIRV-Cross's C API can catch its errors (emscripten
// aborts on a throw otherwise). platform.vsh links with the same flag.
const web_cxx_flags = ['-fwasm-exceptions']

fn (t Target) is_host() bool {
	return t.name == ''
}

// dir is the build directory of `t` for the host build directory `base`.
fn (t Target) dir(base string) string {
	return if t.is_host() { base } else { os.join_path(base, t.name) }
}

// compiler is the C (or C++) compiler command for `t`: $CC/$CXX or the
// default on the host, Xcode's clang for arm64 iOS otherwise.
fn (t Target) compiler(cxx bool) []string {
	if t.is_host() {
		default_cc := $if windows { 'gcc' } $else { 'cc' }
		default_cxx := $if windows { 'g++' } $else { 'c++' }
		return if cxx {
			[os.getenv_opt('CXX') or { default_cxx }]
		} else {
			[os.getenv_opt('CC') or { default_cc }]
		}
	}
	if t.web {
		return [if cxx { 'em++' } else { 'emcc' }]
	}
	if t.android {
		bin := ndk_bin() or { panic(err) }
		tool := if cxx { 'clang++' } else { 'clang' }
		return [os.join_path(bin, 'aarch64-linux-android${android_api}-${tool}')]
	}
	return ['xcrun', '-sdk', t.sdk, if cxx { 'clang++' } else { 'clang' }, '-arch', 'arm64', t.min]
}

// archiver is the `ar` command for `t`.
fn (t Target) archiver() []string {
	if t.is_host() {
		return [os.getenv_opt('AR') or { 'ar' }]
	}
	if t.web {
		return ['emar']
	}
	if t.android {
		bin := ndk_bin() or { panic(err) }
		return [os.join_path(bin, 'llvm-ar')]
	}
	return ['xcrun', '-sdk', t.sdk, 'ar']
}

// sokol-tools-bin commit: the last build before the sokol pin (f3a4229,
// 2026-11-08). Each hash was checked against the git blob at this commit.
const shdc_commit = 'f32f75b0809f08e7cf9f5f456bc16b3f3576e981'

struct Binary {
	platform string // directory in sokol-tools-bin/bin
	file     string
	sha256   string
}

const shdc_binaries = [
	Binary{'osx_arm64', 'sokol-shdc', '2a807d62dffcc67a50a6ab51df57cde2fc8b23a3daf6207177d79e00fbd4086b'},
	Binary{'osx', 'sokol-shdc', '67e5c841a4ca58488e6592560dd8795c7b232a8805d2350ca346028541716252'},
	Binary{'linux', 'sokol-shdc', 'f227db5b282dcaa8085796ba83cda217d3114cf34913ca6ba4b0103f25ccc779'},
	Binary{'linux_arm64', 'sokol-shdc', 'c31155b7d340cd561b6fac8d8580c2377abd9140b25d7403c085cb1e700cea14'},
	Binary{'win32', 'sokol-shdc.exe', 'e727f4d2fe0e7ee595f16f68188e7350009ca2e35bf2eeeedea93278bf74d4e4'},
]

// SDL3: the release for macOS and Windows, with the sha256 GitHub publishes
// for each release asset, and the vendor/SDL submodule commit (tag
// release-<sdl3_version>) built on Linux. internal/sdl3/sdl3.c.v links against
// vendor/bin/sdl3/<sdl3_version>/<macos|windows|linux>: change them together.
const sdl3_version = '3.4.20'
const sdl3_commit = 'f00dc919ca35b9756316e86c4777392de442f9b2'
const sdl3_dmg_sha256 = '36b7e4cefcf7d55d227b3df5e686f8f33ab34193173a976445d1b57c80009e44'
const sdl3_mingw_sha256 = 'd2d3bf3fb97a90b22e908a306d7362631ef1bab229d988fe6669595dc29cd9ed'

// Wuffs: the vendor/wuffs submodule commit (tag v0.4.0-alpha.11).
// internal/wuffs/wuffs.c.v links vendor/bin/wuffs/<first 8>/volery_wuffs.o.
const wuffs_commit = '60ff5c2f589c52540fe18587e4381a3b0f667a39'

// stb: the vendor/stb submodule commit (nothings/stb master, 2026-11-19;
// stb_vorbis v1.25). internal/stb_vorbis/stb_vorbis.c.v links
// vendor/bin/stb/<first 8>/volery_stb_vorbis.o.
const stb_commit = '6b5799bae8a1fe3792691ef4b72ae26434c3e799'

// dr_libs: the vendor/dr_libs submodule commit (mackron/dr_libs tag
// wav-0.14.6, 2026-10-31; dr_wav v0.14.6). internal/dr_wav/dr_wav.c.v links
// vendor/bin/dr_libs/<first 8>/volery_dr_wav.o.
const dr_libs_commit = '35b5c392cc15456736c440a68dbe073178bbffe0'

// The text libraries (Phase 8, tasks/01-12-26-phase-08-text-and-ui-plan.md
// Q1): each is compiled from a fixed list of its own sources, unmodified
// (plus our glue, if any), into vendor/bin/<name>/<first 8 of
// commit>/lib<archive>.a, which internal/<binding> links. Keep the commits in
// step with the submodules and the #flag lines of the bindings.
struct CLib {
	name     string // vendor/<name>
	archive  string // lib<archive>.a
	commit   string
	cxx      bool     // C++ sources (HarfBuzz)
	sources  []string // relative to vendor/<name>; `@x` is x in the repo (our glue)
	includes []string // relative to vendor/<name>; `@x` is x in the repo
	defines  []string
	// cxx_flags replaces the default C++ flags (no exceptions, RTTI or
	// thread-safe statics) when not empty.
	cxx_flags []string
}

// FreeType 2.15.0 (tag VER-2-15-0), only the modules text needs: TrueType,
// CFF (with PostScript aux, names and hinter), SFNT tables, the auto-hinter,
// the anti-aliasing rasteriser and gzip (WOFF). internal/freetype's
// volery_ftmodule.h lists the same modules; volery_freetype.c is the glue.
const freetype_lib = CLib{
	name:     'freetype'
	archive:  'freetype'
	commit:   '37515cf56ba3349656049edbed89ffc6f6466f2d'
	sources:  ['src/base/ftsystem.c', 'src/base/ftinit.c', 'src/base/ftdebug.c', 'src/base/ftbase.c',
		'src/base/ftbbox.c', 'src/base/ftbitmap.c', 'src/base/ftglyph.c', 'src/base/ftmm.c',
		'src/base/ftsynth.c', 'src/truetype/truetype.c', 'src/cff/cff.c', 'src/sfnt/sfnt.c',
		'src/autofit/autofit.c', 'src/pshinter/pshinter.c', 'src/psaux/psaux.c', 'src/psnames/psnames.c',
		'src/smooth/smooth.c', 'src/gzip/ftgzip.c', '@internal/freetype/volery_freetype.c']
	includes: ['include', '@internal/freetype']
	defines:  ['FT2_BUILD_LIBRARY', 'FT_CONFIG_MODULES_H=<volery_ftmodule.h>']
}

// HarfBuzz 15.2.0: its one-file build, without FreeType or platform
// integrations (fonts are handed over as blobs).
const harfbuzz_lib = CLib{
	name:     'harfbuzz'
	archive:  'harfbuzz'
	commit:   'ed51d202cfd0c29372d3ee056eb0dc715688a410'
	cxx:      true
	sources:  ['src/harfbuzz.cc']
	includes: ['src']
}

// SheenBidi 3.0.0: its one-file (unity) build.
const sheenbidi_lib = CLib{
	name:     'SheenBidi'
	archive:  'sheenbidi'
	commit:   'cfe430e7375a7845b679adae9d51dac6deaa8858'
	sources:  ['Source/SheenBidi.c']
	includes: ['Headers', 'Source']
	defines:  ['SB_CONFIG_UNITY', 'NDEBUG']
}

// libunibreak 8.0.1: every source but the tests.
const unibreak_lib = CLib{
	name:     'libunibreak'
	archive:  'unibreak'
	commit:   'ff24f284a567a006c183b3507b6c650d6ec68b94'
	sources:  ['src/eastasianwidthdata.c', 'src/eastasianwidthdef.c', 'src/emojidata.c',
		'src/emojidef.c', 'src/graphemebreak.c', 'src/graphemebreakdata.c',
		'src/indicconjunctbreakdata.c', 'src/linebreak.c', 'src/linebreakauxdata.c',
		'src/linebreakdata.c', 'src/linebreakdef.c', 'src/unibreakbase.c', 'src/unibreakdef.c',
		'src/wordbreak.c', 'src/wordbreakdata.c']
	includes: ['src']
}

const text_libs = [freetype_lib, harfbuzz_lib, sheenbidi_lib, unibreak_lib]

// Tracy 0.15.0 (tag v0.15.0): the profiler client's one-file build, for
// builds with `-d volery_trace_tracy` only (Phase 13 T13b), so it is built on
// request (`--tracy`), not by default. internal/tracy/tracy.c.v links
// vendor/bin/tracy/<first 8>/libtracy.a. The client runs a thread of its own
// and is called from every engine thread, so statics stay thread-safe.
const tracy_lib = CLib{
	name:      'tracy'
	archive:   'tracy'
	commit:    'f2a4f2529e7e71844c9e434b877770a21ecf7587'
	cxx:       true
	sources:   ['public/TracyClient.cpp']
	includes:  ['public']
	defines:   ['TRACY_ENABLE']
	cxx_flags: ['-std=c++17']
}

// zstd 1.5.7 (facebook/zstd, BSD): the decoder for KTX2's Zstandard
// supercompression (Phase 13 T13p) and the encoder for the compressed image
// saver (T13r); single-threaded, no assembly (the x86-64 Huffman decoder is
// assembly; the C one is used everywhere). internal/zstd links
// vendor/bin/zstd/<first 8>/libzstd.a.
const zstd_lib = CLib{
	name:     'zstd'
	archive:  'zstd'
	commit:   'f8745da6ff1ad1e7bab384bd1f9d742439278e99'
	sources:  ['lib/common/debug.c', 'lib/common/entropy_common.c', 'lib/common/error_private.c',
		'lib/common/fse_decompress.c', 'lib/common/pool.c', 'lib/common/threading.c',
		'lib/common/xxhash.c', 'lib/common/zstd_common.c', 'lib/compress/fse_compress.c',
		'lib/compress/hist.c', 'lib/compress/huf_compress.c', 'lib/compress/zstd_compress.c',
		'lib/compress/zstd_compress_literals.c', 'lib/compress/zstd_compress_sequences.c',
		'lib/compress/zstd_compress_superblock.c', 'lib/compress/zstd_double_fast.c',
		'lib/compress/zstd_fast.c', 'lib/compress/zstd_lazy.c', 'lib/compress/zstd_ldm.c',
		'lib/compress/zstd_opt.c', 'lib/compress/zstd_preSplit.c', 'lib/compress/zstdmt_compress.c',
		'lib/decompress/huf_decompress.c', 'lib/decompress/zstd_ddict.c',
		'lib/decompress/zstd_decompress.c', 'lib/decompress/zstd_decompress_block.c']
	includes: ['lib', 'lib/common']
	defines:  ['ZSTD_DISABLE_ASM', 'NDEBUG']
}

// tinyexr 3.4.0 (syoyo/tinyexr, BSD-3): EXR loading (Bevy's `exr` feature,
// `-d volery_exr`) and saving, C++, with stb's zlib from vendor/stb in place
// of the bundled miniz (internal/tinyexr/volery_tinyexr.cc). Built on
// request (`--exr`); internal/tinyexr links
// vendor/bin/tinyexr/<first 8>/libtinyexr.a.
const tinyexr_lib = CLib{
	name:     'tinyexr'
	archive:  'tinyexr'
	commit:   '9b565f64599fe25accf6ba41245c07587c4fa7f4'
	cxx:      true
	sources:  ['@internal/tinyexr/volery_tinyexr.cc']
	includes: ['.', '@vendor/stb']
}

// Basis Universal v1_60 (BinomialLLC/basis_universal, Apache-2.0): the
// transcoder only, for `.basis` files and UASTC KTX2 levels (Bevy's
// `basis-universal` feature, `-d volery_basis_universal`), C++, with its own
// KTX2 support off (Volery reads KTX2) and our C interface
// (internal/basisu/volery_basisu.cpp). Built on request (`--basis`);
// internal/basisu links vendor/bin/basis_universal/<first 8>/libbasisu.a.
const basisu_lib = CLib{
	name:     'basis_universal'
	archive:  'basisu'
	commit:   '323239a6a5ffa57d6570cfc403be99156e33a8b0'
	cxx:      true
	sources:  ['transcoder/basisu_transcoder.cpp', '@internal/basisu/volery_basisu.cpp']
	includes: ['transcoder']
	defines:  ['BASISD_SUPPORT_KTX2=0', 'BASISD_SUPPORT_KTX2_ZSTD=0', 'NDEBUG']
}

// The texture encoders of the compressed image saver (Bevy's
// `compressed_image_saver` feature, `-d volery_compressed_image_saver`;
// decision 1 of the Phase 13 spec): bc7enc_rdo (BC7, and BC1/3/4/5 through
// rgbcx; MIT or public domain) and astc-encoder 5.7.1 (Apache-2.0, built
// without SIMD so one build fits every CPU), each with our C interface
// (internal/texcomp). Built on request (`--texcomp`); internal/texcomp links
// both archives.
const bc7enc_lib = CLib{
	name:     'bc7enc_rdo'
	archive:  'bc7enc'
	commit:   'b9438627eef73a1157e84201b6fa6eb2ffd6d9f0'
	cxx:      true
	sources:  ['bc7enc.cpp', 'rgbcx.cpp', '@internal/texcomp/volery_bc7enc.cpp']
	includes: ['.']
	defines:  ['NDEBUG']
}

const astcenc_lib = CLib{
	name:      'astc-encoder'
	archive:   'astcenc'
	commit:    '0affb51aaf0e0de3a8b038fa32487d59754a1eed'
	cxx:       true
	sources:   ['Source/astcenc_averages_and_directions.cpp', 'Source/astcenc_block_sizes.cpp',
		'Source/astcenc_color_quantize.cpp', 'Source/astcenc_color_unquantize.cpp',
		'Source/astcenc_compress_symbolic.cpp', 'Source/astcenc_compute_variance.cpp',
		'Source/astcenc_decompress_symbolic.cpp', 'Source/astcenc_diagnostic_trace.cpp',
		'Source/astcenc_entry.cpp', 'Source/astcenc_find_best_partitioning.cpp',
		'Source/astcenc_ideal_endpoints_and_weights.cpp', 'Source/astcenc_image.cpp',
		'Source/astcenc_integer_sequence.cpp', 'Source/astcenc_mathlib.cpp',
		'Source/astcenc_mathlib_softfloat.cpp', 'Source/astcenc_partition_tables.cpp',
		'Source/astcenc_percentile_tables.cpp', 'Source/astcenc_pick_best_endpoint_format.cpp',
		'Source/astcenc_quantization.cpp', 'Source/astcenc_symbolic_physical.cpp',
		'Source/astcenc_weight_align.cpp', 'Source/astcenc_weight_quant_xfer_tables.cpp',
		'@internal/texcomp/volery_astcenc.cpp']
	includes:  ['Source']
	defines:   ['NDEBUG', 'ASTCENC_SSE=0', 'ASTCENC_AVX=0', 'ASTCENC_NEON=0', 'ASTCENC_SVE=0',
		'ASTCENC_POPCNT=0', 'ASTCENC_F16C=0']
	cxx_flags: ['-std=c++14']
}

// repo_or_vendor resolves a CLib path: `@x` is x in the repo, else a path in
// the submodule directory `src`.
fn repo_or_vendor(src string, f string) string {
	return if f.starts_with('@') { os.join_path(root, f[1..]) } else { os.join_path(src, f) }
}

// build_clib compiles `l` into vendor/bin/<name>/<commit>/lib<archive>.a
// (`t`'s directory there) unless the archive there was built from the same
// commit, commands and glue (`.stamp`).
fn build_clib(l CLib, t Target) !string {
	src := os.join_path(root, 'vendor', l.name)
	// A source of the submodule, or (when every source is our glue) its
	// first include directory, shows it is checked out.
	own := l.sources.filter(!it.starts_with('@'))
	marker := if own.len > 0 { own[0] } else { l.includes[0] }
	if !os.exists(os.join_path(src, marker)) || !os.exists(os.join_path(src, '.git')) {
		return error('vendor/${l.name} is not checked out; run `git submodule update --init --depth 1 vendor/${l.name}`')
	}
	head := os.exec(['git', '-C', src, 'rev-parse', 'HEAD']).output.trim_space()
	if head != l.commit {
		return error('vendor/${l.name} is at ${head}, want ${l.commit}; run `git submodule update vendor/${l.name}`')
	}
	dest := t.dir(os.join_path(vendor_bin, l.name, l.commit[..8]))
	archive := os.join_path(dest, 'lib${l.archive}.a')
	cc := t.compiler(l.cxx)
	mut flags := ['-O2']
	$if !windows {
		if !t.web {
			flags << '-fPIC'
		}
	}
	if t.web {
		// setjmp/longjmp (FreeType's error handling) through wasm exception
		// handling, as the program is linked (-fwasm-exceptions); emscripten's
		// default JS longjmp leaves `emscripten_longjmp` undefined there.
		flags << '-sSUPPORT_LONGJMP=wasm'
	}
	if l.cxx {
		if l.cxx_flags.len > 0 {
			flags << l.cxx_flags
		} else {
			flags << ['-std=c++17', '-fno-exceptions', '-fno-rtti', '-fno-threadsafe-statics']
		}
	}
	for inc in l.includes {
		flags << ['-I', repo_or_vendor(src, inc)]
	}
	for d in l.defines {
		flags << '-D${d}'
	}
	inputs := [l.commit, cc.join(' '), flags.join(' ').replace(root, ''), l.sources.join(' '),
		glue_inputs(l)!]
	stamp := sha256.hexhash(inputs.join('\n'))
	stamp_file := os.join_path(dest, '.stamp')
	if os.exists(archive) && (os.read_file(stamp_file) or { '' }) == stamp {
		return archive
	}
	work := dest + '.build'
	os.rmdir_all(work) or {}
	os.mkdir_all(work)!
	mut objs := []string{}
	for i, f in l.sources {
		obj := os.join_path(work, '${i}_${os.file_name(f).all_before_last('.')}.o')
		mut args := cc.clone()
		args << flags
		args << ['-c', repo_or_vendor(src, f), '-o', obj]
		run(args)!
		objs << obj
	}
	os.mkdir_all(dest)!
	os.rm(stamp_file) or {}
	os.rm(archive) or {}
	mut ar_args := t.archiver()
	ar_args << ['rcs', archive]
	ar_args << objs
	run(ar_args)!
	os.rmdir_all(work) or {}
	os.write_file(stamp_file, stamp)!
	return archive
}

// glue_inputs is the content of the repo files a library's build reads (`@`
// sources, and the headers in `@` include directories), so editing them
// rebuilds it.
fn glue_inputs(l CLib) !string {
	mut out := []string{}
	for f in l.sources.filter(it.starts_with('@')) {
		out << os.read_file(os.join_path(root, f[1..]))!
	}
	for inc in l.includes.filter(it.starts_with('@')) {
		inc_dir := os.join_path(root, inc[1..])
		mut files := os.ls(inc_dir)!.filter(it.ends_with('.h'))
		files.sort()
		for f in files {
			out << os.read_file(os.join_path(inc_dir, f))!
		}
	}
	return out.join('\n')
}

// build_text builds the text libraries for `t` and returns their archives.
fn build_text(t Target) ![]string {
	mut out := []string{}
	for l in text_libs {
		out << build_clib(l, t)!
	}
	return out
}

fn host_platform() string {
	$if macos {
		$if arm64 {
			return 'osx_arm64'
		}
		return 'osx'
	} $else $if linux {
		$if arm64 {
			return 'linux_arm64'
		}
		return 'linux'
	} $else $if windows {
		return 'win32'
	}
	eprintln('deps: no sokol-shdc build for this platform')
	exit(1)
}

fn local_path(b Binary) string {
	return os.join_path(vendor_bin, 'sokol-shdc', shdc_commit[..8], b.platform, b.file)
}

fn hash_of(path string) !string {
	return sha256.sum(os.read_bytes(path)!).hex()
}

// download fetches `url` to `path` and checks its sha256; nothing is left
// at `path` on failure.
fn download(url string, path string, want string) ! {
	tmp := path + '.part'
	res := os.exec(['curl', '-fsSL', '--retry', '3', '-o', tmp, url])
	if res.exit_code != 0 {
		os.rm(tmp) or {}
		return error('download failed: ${url}\n${res.output}')
	}
	got := hash_of(tmp)!
	if got != want {
		os.rm(tmp)!
		return error('sha256 mismatch for ${url}: got ${got}, want ${want}')
	}
	os.mv(tmp, path)!
}

// fetch downloads `b` unless a copy with the right hash is present.
fn fetch(b Binary) !string {
	path := local_path(b)
	if os.exists(path) && hash_of(path)! == b.sha256 {
		return path
	}
	os.mkdir_all(os.dir(path))!
	download('https://raw.githubusercontent.com/floooh/sokol-tools-bin/${shdc_commit}/bin/${b.platform}/${b.file}',
		path, b.sha256)!
	$if !windows {
		os.chmod(path, 0o755)!
	}
	return path
}

fn run(args []string) ! {
	res := os.exec(args)
	if res.exit_code != 0 {
		return error('${args.join(' ')} failed:\n${res.output}')
	}
}

// sdl3_dir is the directory internal/sdl3 links against on this OS.
fn sdl3_dir() string {
	os_dir := $if macos {
		'macos'
	} $else $if windows {
		'windows'
	} $else {
		'linux'
	}
	return os.join_path(vendor_bin, 'sdl3', sdl3_version, os_dir)
}

// build_sdl3 builds and installs the vendor/SDL submodule into sdl3_dir()
// with CMake, unless it holds a build of `sdl3_commit` (in `.commit`).
fn build_sdl3() !string {
	dest := sdl3_dir()
	marker := os.join_path(dest, '.commit')
	if os.exists(marker) && os.read_file(marker)!.trim_space() == sdl3_commit {
		return dest
	}
	src := os.join_path(root, 'vendor', 'SDL')
	if !os.exists(os.join_path(src, 'CMakeLists.txt')) {
		return error('vendor/SDL is not checked out; run `v run tools/deps.vsh` or `git submodule update --init --checkout --depth 1 vendor/SDL`')
	}
	head := os.exec(['git', '-C', src, 'rev-parse', 'HEAD']).output.trim_space()
	if head != sdl3_commit {
		return error('vendor/SDL is at ${head}, want ${sdl3_commit} (release-${sdl3_version}); run `git submodule update --checkout vendor/SDL`')
	}
	build := dest + '.build'
	out := dest + '.part'
	os.rmdir_all(build) or {}
	os.rmdir_all(out) or {}
	mut cfg := ['cmake', '-S', src, '-B', build, '-DCMAKE_BUILD_TYPE=Release',
		'-DCMAKE_INSTALL_PREFIX=${out}', '-DCMAKE_INSTALL_LIBDIR=lib', '-DSDL_TESTS=OFF',
		'-DSDL_EXAMPLES=OFF']
	if os.exists_in_system_path('ninja') {
		cfg << ['-G', 'Ninja']
	}
	cfg << os.getenv('SDL3_CMAKE_ARGS').fields()
	run(cfg)!
	run(['cmake', '--build', build, '--parallel'])!
	run(['cmake', '--install', build])!
	os.write_file(os.join_path(out, '.commit'), sdl3_commit + '\n')!
	os.rmdir_all(dest) or {}
	os.mv(out, dest)!
	os.rmdir_all(build) or {}
	return dest
}

// sdl3 provides SDL3 for this OS: downloaded on macOS and Windows, built
// on Linux.
fn sdl3() !string {
	$if macos || windows {
		return fetch_sdl3()
	}
	return build_sdl3()
}

// fetch_sdl3 unpacks the pinned SDL3 release into sdl3_dir() unless it is
// there: on macOS SDL3.framework (the macOS slice of the dmg's
// xcframework), on Windows the mingw tarball's x86_64-w64-mingw32 tree
// (include/, lib/, bin/SDL3.dll). The directory is built beside its final
// place and moved in last, with the archive's hash in `.sha256`, so a
// directory that exists with that hash is complete.
fn fetch_sdl3() !string {
	$if !macos && !windows {
		return error('no SDL3 release binaries for this OS')
	}
	want := $if macos { sdl3_dmg_sha256 } $else { sdl3_mingw_sha256 }
	dest := sdl3_dir()
	marker := os.join_path(dest, '.sha256')
	if os.exists(marker) && os.read_file(marker)!.trim_space() == want {
		return dest
	}
	work := dest + '.part'
	os.rmdir_all(work) or {}
	os.mkdir_all(work)!
	out := os.join_path(work, 'out')
	release := 'https://github.com/libsdl-org/SDL/releases/download/release-${sdl3_version}'
	$if macos {
		archive := os.join_path(work, 'SDL3-${sdl3_version}.dmg')
		download('${release}/SDL3-${sdl3_version}.dmg', archive, want)!
		mnt := os.join_path(work, 'mnt')
		os.mkdir(mnt)!
		run(['hdiutil', 'attach', '-nobrowse', '-readonly', '-noautoopen', '-mountpoint', mnt,
			archive])!
		os.mkdir(out)!
		mut copy_err := ''
		// ditto keeps the framework's symlinks and code signature.
		run(['ditto', os.join_path(mnt, 'SDL3.xcframework', 'macos-arm64_x86_64', 'SDL3.framework'),
			os.join_path(out, 'SDL3.framework')]) or { copy_err = err.msg() }
		run(['hdiutil', 'detach', mnt]) or {}
		if copy_err != '' {
			return error(copy_err)
		}
	} $else {
		archive := os.join_path(work, 'SDL3-devel-${sdl3_version}-mingw.tar.gz')
		download('${release}/SDL3-devel-${sdl3_version}-mingw.tar.gz', archive, want)!
		// Windows' own bsdtar: an MSYS GNU tar earlier on PATH reads `C:\...`
		// as a remote host.
		tar := os.join_path(os.getenv('SystemRoot'), 'System32', 'tar.exe')
		run([tar, '-xzf', archive, '-C', work])!
		os.mv(os.join_path(work, 'SDL3-${sdl3_version}', 'x86_64-w64-mingw32'), out)!
	}
	os.write_file(os.join_path(out, '.sha256'), want + '\n')!
	os.rmdir_all(dest) or {}
	os.mv(out, dest)!
	os.rmdir_all(work) or {}
	return dest
}

// build_glue compiles internal/<name>/volery_<name>.c into
// vendor/bin/<lib>/<commit>/ (`t`'s directory there), unless the object
// there was built from the same glue, library commit and compiler command
// (its `.stamp`).
fn build_glue(g Glue, t Target) !string {
	glue := os.join_path(root, 'internal', g.name)
	src := os.join_path(root, 'vendor', g.lib)
	if !os.exists(os.join_path(src, g.marker)) {
		return error('vendor/${g.lib} is not checked out; run `git submodule update --init vendor/${g.lib}`')
	}
	head := os.exec(['git', '-C', src, 'rev-parse', 'HEAD']).output.trim_space()
	if head != g.commit {
		return error('vendor/${g.lib} is at ${head}, want ${g.commit}; run `git submodule update vendor/${g.lib}`')
	}
	dest := t.dir(os.join_path(vendor_bin, g.lib, g.commit[..8]))
	c_file := 'volery_${g.name}.c'
	h_file := 'volery_${g.name}.h'
	obj := os.join_path(dest, 'volery_${g.name}.o')
	mut cc_args := t.compiler(false)
	cc_args << ['-O2', '-std=c99', '-fPIC', '-I', glue, '-I', src, '-c', os.join_path(glue, c_file),
		'-o', obj]
	stamp := sha256.hexhash(os.read_file(os.join_path(glue, c_file))! +
		os.read_file(os.join_path(glue, h_file))! + g.commit + cc_args.join(' ').replace(root, ''))
	stamp_file := os.join_path(dest, '.stamp')
	if os.exists(obj) && (os.read_file(stamp_file) or { '' }) == stamp {
		return obj
	}
	os.mkdir_all(dest)!
	os.rm(stamp_file) or {}
	$if windows {
		// -fPIC means nothing for PE objects; gcc warns about it.
		run(cc_args.filter(it != '-fPIC'))!
	} $else {
		if t.web {
			// wasm objects are linked statically into one module.
			run(cc_args.filter(it != '-fPIC'))!
		} else {
			run(cc_args)!
		}
	}
	os.write_file(stamp_file, stamp)!
	return obj
}

// The SPIR-V shader compiler, the libraries sokol-shdc is built on (run-time
// shader compilation, S3): glslang (GLSL → SPIR-V), SPIRV-Tools (the
// optimizer passes sokol-shdc runs), SPIRV-Headers (needed by SPIRV-Tools'
// build) and SPIRV-Cross (SPIR-V → MSL, HLSL, GLSL, with reflection). The
// commits are the ones floooh/sokol-tools pins in ext/ (unchanged since
// c785fcf, 2025-04-16; still so at 5dd1001, 2026-11-24), so our output can
// match sokol-shdc's. No release binaries exist for these commits: all four
// are built from their vendor/ submodules with CMake on every OS.
struct SpirvLib {
	name   string // vendor/<name>
	commit string
	marker string // a file present once the submodule is checked out
}

const spirv_libs = [
	SpirvLib{'SPIRV-Headers', '7c2f5333e9c662620581361dffc327a99800bb52', 'include/spirv/unified1/spirv.h'},
	SpirvLib{'SPIRV-Tools', '3f7cbaf327681af51ba65bc83bd1e42ddb9681b2', 'CMakeLists.txt'},
	SpirvLib{'glslang', 'ba1640446f3826a518721d1f083f3a8cca1120c3', 'CMakeLists.txt'},
	SpirvLib{'SPIRV-Cross', '68300dc07ac3dc592dbbdb87e02d5180f984ad12', 'CMakeLists.txt'},
]

// spirv_id names the install directory vendor/bin/spirv/<id>/: the first 8
// hex digits of the sha256 of the four commits, in spirv_libs order.
fn spirv_id() string {
	return sha256.hexhash(spirv_libs.map(it.commit).join('\n'))[..8]
}

// spirv_cmake configures, builds and installs one CMake project into prefix,
// for `t` (CMake's iOS toolchain for an iOS target).
fn spirv_cmake(name string, work string, prefix string, opts []string, t Target) ! {
	build := os.join_path(work, name)
	mut cfg := if t.web { ['emcmake'] } else { []string{} }
	cfg << ['cmake', '-S', os.join_path(root, 'vendor', name), '-B', build, '-DCMAKE_BUILD_TYPE=Release',
		'-DCMAKE_INSTALL_PREFIX=${prefix}', '-DCMAKE_INSTALL_LIBDIR=lib', '-DBUILD_SHARED_LIBS=OFF']
	if t.web {
		cfg << '-DCMAKE_CXX_FLAGS=${web_cxx_flags.join(' ')}'
	} else {
		cfg << '-DCMAKE_POSITION_INDEPENDENT_CODE=ON'
	}
	if os.exists_in_system_path('ninja') {
		cfg << ['-G', 'Ninja']
	}
	if t.android {
		cfg << android_cmake_args()!
	} else if !t.is_host() && !t.web {
		cfg << ['-DCMAKE_SYSTEM_NAME=iOS', '-DCMAKE_OSX_SYSROOT=${t.sdk}',
			'-DCMAKE_OSX_ARCHITECTURES=arm64', '-DCMAKE_OSX_DEPLOYMENT_TARGET=${ios_min_version}']
	}
	cfg << opts
	run(cfg)!
	if t.is_host() {
		run(['cmake', '--build', build, '--parallel'])!
	} else {
		// Two jobs: the iOS builds come in pairs and are not urgent.
		run(['cmake', '--build', build, '--parallel', '2'])!
	}
	run(['cmake', '--install', build])!
}

// android_cmake_args are the CMake options of an Android arm64-v8a build:
// the NDK's toolchain file, with libc++ linked statically.
fn android_cmake_args() ![]string {
	ndk := ndk_root()!
	return [
		'-DCMAKE_TOOLCHAIN_FILE=${os.join_path(ndk, 'build', 'cmake', 'android.toolchain.cmake')}',
		'-DANDROID_ABI=arm64-v8a',
		'-DANDROID_PLATFORM=${android_api}',
		'-DANDROID_STL=c++_static',
	]
}

// build_spirv builds the four libraries (build_spirv_libs) and the C++ glue
// of internal/glslang and internal/spirv_cross against them for `t`, and
// returns vendor/bin/spirv/<spirv_id()>/ (`t`'s directory there).
fn build_spirv(t Target) !string {
	dest := build_spirv_libs(t)!
	for name in ['glslang', 'spirv_cross'] {
		build_cpp_glue(name, dest, t)!
	}
	return dest
}

// build_cpp_glue compiles internal/<name>/volery_<name>.cc into
// <dest>/volery_<name>.o, unless the object there was built from the same
// glue and compiler command (its `.stamp`).
fn build_cpp_glue(name string, dest string, t Target) ! {
	glue := os.join_path(root, 'internal', name)
	cc_file := 'volery_${name}.cc'
	h_file := 'volery_${name}.h'
	obj := os.join_path(dest, 'volery_${name}.o')
	mut args := t.compiler(true)
	args << ['-O2', '-std=c++17', '-fPIC', '-I', glue, '-I', os.join_path(dest, 'include'), '-c',
		os.join_path(glue, cc_file), '-o', obj]
	if name == 'glslang' {
		// glslang's install leaves out the TType headers the glue reads
		// reflection types from; take them from the submodule.
		args << ['-I', os.join_path(root, 'vendor', 'glslang')]
	}
	$if windows {
		args = args.filter(it != '-fPIC')
	}
	if t.web {
		args = args.filter(it != '-fPIC')
		args << web_cxx_flags
	}
	stamp := sha256.hexhash(os.read_file(os.join_path(glue, cc_file))! +
		os.read_file(os.join_path(glue, h_file))! + args.join(' ').replace(root, ''))
	stamp_file := os.join_path(dest, 'volery_${name}.stamp')
	if os.exists(obj) && (os.read_file(stamp_file) or { '' }) == stamp {
		return
	}
	os.rm(stamp_file) or {}
	run(args)!
	os.write_file(stamp_file, stamp)!
}

// build_spirv_libs builds the four libraries into vendor/bin/spirv/<spirv_id()>/
// (`t`'s directory there; include/, lib/ with static libraries) unless that
// directory is complete: it is built beside its final place and moved in
// last, with the commits in `.commit`. A new host build replaces the
// directory, iOS builds in it included.
fn build_spirv_libs(t Target) !string {
	dest := t.dir(os.join_path(vendor_bin, 'spirv', spirv_id()))
	want := spirv_libs.map('${it.name} ${it.commit}').join('\n') + '\n'
	marker := os.join_path(dest, '.commit')
	if os.exists(marker) && os.read_file(marker)! == want {
		return dest
	}
	for l in spirv_libs {
		src := os.join_path(root, 'vendor', l.name)
		if !os.exists(os.join_path(src, l.marker)) {
			return error('vendor/${l.name} is not checked out; run `git submodule update --init --depth 1 vendor/${l.name}`')
		}
		head := os.exec(['git', '-C', src, 'rev-parse', 'HEAD']).output.trim_space()
		if head != l.commit {
			return error('vendor/${l.name} is at ${head}, want ${l.commit}; run `git submodule update vendor/${l.name}`')
		}
	}
	work := dest + '.build'
	out := dest + '.part'
	os.rmdir_all(work) or {}
	os.rmdir_all(out) or {}
	headers := os.join_path(root, 'vendor', 'SPIRV-Headers')
	spirv_cmake('SPIRV-Headers', work, out, ['-DSPIRV_HEADERS_ENABLE_TESTS=OFF',
		'-DSPIRV_HEADERS_ENABLE_INSTALL=ON'], t)!
	spirv_cmake('SPIRV-Tools', work, out, ['-DSPIRV-Headers_SOURCE_DIR=${headers}',
		'-DSPIRV_SKIP_TESTS=ON', '-DSPIRV_SKIP_EXECUTABLES=ON', '-DSPIRV_WERROR=OFF',
		'-DSPIRV_TOOLS_BUILD_STATIC=ON'], t)!
	// glslang without its own optimizer hook: sokol-shdc runs SPIRV-Tools'
	// passes itself, and so will we (S4).
	spirv_cmake('glslang', work, out, ['-DENABLE_OPT=OFF', '-DGLSLANG_TESTS=OFF',
		'-DENABLE_GLSLANG_BINARIES=OFF', '-DENABLE_HLSL=OFF', '-DBUILD_EXTERNAL=OFF',
		'-DGLSLANG_ENABLE_INSTALL=ON'], t)!
	spirv_cmake('SPIRV-Cross', work, out, ['-DSPIRV_CROSS_STATIC=ON', '-DSPIRV_CROSS_SHARED=OFF',
		'-DSPIRV_CROSS_CLI=OFF', '-DSPIRV_CROSS_ENABLE_TESTS=OFF', '-DSPIRV_CROSS_ENABLE_C_API=ON',
		'-DSPIRV_CROSS_ENABLE_CPP=OFF', '-DSPIRV_CROSS_ENABLE_REFLECT=OFF',
		'-DSPIRV_CROSS_ENABLE_UTIL=OFF'], t)!
	os.write_file(os.join_path(out, '.commit'), want)!
	os.rmdir_all(dest) or {}
	os.mkdir_all(os.dir(dest))!
	os.mv(out, dest)!
	os.rmdir_all(work) or {}
	return dest
}

// C glue objects: `name` is the internal/<name> directory and the
// vendor/bin/<lib>/<commit>/volery_<name>.o object; `marker` is a file that
// exists once the vendor/<lib> submodule is checked out.
struct Glue {
	name   string
	lib    string
	commit string
	marker string
}

const wuffs_glue = Glue{'wuffs', 'wuffs', wuffs_commit, 'release/c/wuffs-v0.4.c'}
const stb_vorbis_glue = Glue{'stb_vorbis', 'stb', stb_commit, 'stb_vorbis.c'}
const dr_wav_glue = Glue{'dr_wav', 'dr_libs', dr_libs_commit, 'dr_wav.h'}

// build_wuffs compiles internal/wuffs/volery_wuffs.c (see build_glue).
fn build_wuffs() !string {
	return build_glue(wuffs_glue, host_target)
}

// build_stb_vorbis compiles internal/stb_vorbis/volery_stb_vorbis.c (see
// build_glue).
fn build_stb_vorbis() !string {
	return build_glue(stb_vorbis_glue, host_target)
}

// build_dr_wav compiles internal/dr_wav/volery_dr_wav.c (see build_glue).
fn build_dr_wav() !string {
	return build_glue(dr_wav_glue, host_target)
}

// build_ios sets up everything tools/platform.vsh links for iOS, for the
// device and the simulator: the SDL3.framework slices, the C glue, the text
// libraries, zstd and the SPIR-V libraries with their glue. Returns what it built.
fn build_ios() ![]string {
	$if !macos {
		return error('--ios needs macOS with Xcode')
	}
	mut out := fetch_sdl3_ios()!
	for t in ios_targets {
		for g in [wuffs_glue, stb_vorbis_glue, dr_wav_glue] {
			out << build_glue(g, t)!
		}
		out << build_text(t)!
		out << build_clib(zstd_lib, t)!
		out << build_spirv(t)!
	}
	return out
}

// build_android sets up everything tools/platform.vsh links for Android
// (arm64-v8a): libSDL3.so, the C glue, the text libraries and the SPIR-V
// libraries with their glue. Returns what it built.
fn build_android() ![]string {
	$if windows {
		return error('Android builds need macOS or Linux; Windows SDK and NDK launchers are not supported yet')
	}
	t := android_target
	mut out := [build_sdl3_android()!]
	for g in [wuffs_glue, stb_vorbis_glue, dr_wav_glue] {
		out << build_glue(g, t)!
	}
	out << build_text(t)!
	out << build_clib(zstd_lib, t)!
	out << build_spirv(t)!
	return out
}

// build_web sets up everything tools/platform.vsh links for the web:
// libSDL3.a, the C glue, the text libraries, zstd and the SPIR-V libraries
// with their glue, all built with emscripten. Returns what it built.
fn build_web() ![]string {
	t := web_target
	if !os.exists_in_system_path('emcc') || !os.exists_in_system_path('emcmake') {
		return error('--web needs emscripten (emcc, emcmake) on PATH')
	}
	mut out := [build_sdl3_web()!]
	for g in [wuffs_glue, stb_vorbis_glue, dr_wav_glue] {
		out << build_glue(g, t)!
	}
	out << build_text(t)!
	out << build_clib(zstd_lib, t)!
	out << build_spirv(t)!
	return out
}

// build_sdl3_web builds a static libSDL3.a for emscripten from the
// vendor/SDL submodule (emcmake) into vendor/bin/sdl3/<version>/web/
// (include/, lib/), unless that holds a build of `sdl3_commit` (`.commit`).
// SDL's emscripten port is single-threaded here (no pthreads) and creates
// its WebGL context on the page's `#canvas`.
fn build_sdl3_web() !string {
	dest := os.join_path(vendor_bin, 'sdl3', sdl3_version, web_target.name)
	marker := os.join_path(dest, '.commit')
	if os.exists(marker) && os.read_file(marker)!.trim_space() == sdl3_commit {
		return dest
	}
	src := check_sdl3_source()!
	build := dest + '.build'
	out := dest + '.part'
	os.rmdir_all(build) or {}
	os.rmdir_all(out) or {}
	mut cfg := ['emcmake', 'cmake', '-S', src, '-B', build, '-DCMAKE_BUILD_TYPE=Release',
		'-DCMAKE_INSTALL_PREFIX=${out}', '-DCMAKE_INSTALL_LIBDIR=lib', '-DSDL_SHARED=OFF',
		'-DSDL_STATIC=ON', '-DSDL_TEST_LIBRARY=OFF', '-DSDL_TESTS=OFF', '-DSDL_EXAMPLES=OFF',
		'-DSDL_PTHREADS=OFF']
	if os.exists_in_system_path('ninja') {
		cfg << ['-G', 'Ninja']
	}
	run(cfg)!
	run(['cmake', '--build', build, '--parallel', '2'])!
	run(['cmake', '--install', build])!
	os.write_file(os.join_path(out, '.commit'), sdl3_commit + '\n')!
	os.rmdir_all(dest) or {}
	os.mv(out, dest)!
	os.rmdir_all(build) or {}
	return dest
}

// check_sdl3_source is the vendor/SDL submodule, checked out at
// `sdl3_commit`.
fn check_sdl3_source() !string {
	src := os.join_path(root, 'vendor', 'SDL')
	if !os.exists(os.join_path(src, 'CMakeLists.txt')) {
		return error('vendor/SDL is not checked out; run `git submodule update --init --checkout --depth 1 vendor/SDL`')
	}
	head := os.exec(['git', '-C', src, 'rev-parse', 'HEAD']).output.trim_space()
	if head != sdl3_commit {
		return error('vendor/SDL is at ${head}, want ${sdl3_commit} (release-${sdl3_version}); run `git submodule update --checkout vendor/SDL`')
	}
	return src
}

// build_sdl3_android builds libSDL3.so for arm64-v8a from the vendor/SDL
// submodule with CMake and the NDK's toolchain file into
// vendor/bin/sdl3/<version>/android-arm64/ (include/, lib/), unless that
// holds a build of `sdl3_commit` (`.commit`). SDL's Java classes are not
// built here: tools/platform.vsh compiles them into each APK.
fn build_sdl3_android() !string {
	dest := os.join_path(vendor_bin, 'sdl3', sdl3_version, android_target.name)
	marker := os.join_path(dest, '.commit')
	if os.exists(marker) && os.read_file(marker)!.trim_space() == sdl3_commit {
		return dest
	}
	src := os.join_path(root, 'vendor', 'SDL')
	if !os.exists(os.join_path(src, 'CMakeLists.txt')) {
		return error('vendor/SDL is not checked out; run `git submodule update --init --checkout --depth 1 vendor/SDL`')
	}
	head := os.exec(['git', '-C', src, 'rev-parse', 'HEAD']).output.trim_space()
	if head != sdl3_commit {
		return error('vendor/SDL is at ${head}, want ${sdl3_commit} (release-${sdl3_version}); run `git submodule update --checkout vendor/SDL`')
	}
	build := dest + '.build'
	out := dest + '.part'
	os.rmdir_all(build) or {}
	os.rmdir_all(out) or {}
	mut cfg := ['cmake', '-S', src, '-B', build, '-DCMAKE_BUILD_TYPE=Release',
		'-DCMAKE_INSTALL_PREFIX=${out}', '-DCMAKE_INSTALL_LIBDIR=lib', '-DSDL_SHARED=ON',
		'-DSDL_STATIC=OFF', '-DSDL_TEST_LIBRARY=OFF', '-DSDL_TESTS=OFF', '-DSDL_EXAMPLES=OFF',
		'-DSDL_ANDROID_JAR=OFF']
	cfg << android_cmake_args()!
	if os.exists_in_system_path('ninja') {
		cfg << ['-G', 'Ninja']
	}
	run(cfg)!
	run(['cmake', '--build', build, '--parallel', '2'])!
	run(['cmake', '--install', build])!
	os.write_file(os.join_path(out, '.commit'), sdl3_commit + '\n')!
	os.rmdir_all(dest) or {}
	os.mv(out, dest)!
	os.rmdir_all(build) or {}
	return dest
}

// fetch_sdl3_ios unpacks the iOS slices of the release dmg's xcframework
// (the same dmg as macOS): `ios-arm64` into vendor/bin/sdl3/<version>/ios/
// and `ios-arm64_x86_64-simulator` into .../ios-simulator/, each as
// SDL3.framework, with the dmg's hash in `.sha256` (as fetch_sdl3).
fn fetch_sdl3_ios() ![]string {
	slices := {
		'ios':           'ios-arm64'
		'ios-simulator': 'ios-arm64_x86_64-simulator'
	}
	sdl3_base := os.join_path(vendor_bin, 'sdl3', sdl3_version)
	mut missing := false
	for name, _ in slices {
		marker := os.join_path(sdl3_base, name, '.sha256')
		if !os.exists(marker) || os.read_file(marker)!.trim_space() != sdl3_dmg_sha256 {
			missing = true
		}
	}
	dirs := slices.keys().map(os.join_path(sdl3_base, it))
	if !missing {
		return dirs
	}
	work := os.join_path(sdl3_base, 'ios.part')
	os.rmdir_all(work) or {}
	os.mkdir_all(work)!
	archive := os.join_path(work, 'SDL3-${sdl3_version}.dmg')
	download('https://github.com/libsdl-org/SDL/releases/download/release-${sdl3_version}/SDL3-${sdl3_version}.dmg',
		archive, sdl3_dmg_sha256)!
	mnt := os.join_path(work, 'mnt')
	os.mkdir(mnt)!
	run(['hdiutil', 'attach', '-nobrowse', '-readonly', '-noautoopen', '-mountpoint', mnt, archive])!
	mut copy_err := ''
	for name, slice in slices {
		out := os.join_path(work, name)
		os.mkdir(out) or {}
		// ditto keeps the framework's code signature.
		run(['ditto', os.join_path(mnt, 'SDL3.xcframework', slice, 'SDL3.framework'),
			os.join_path(out, 'SDL3.framework')]) or {
			copy_err = err.msg()
			break
		}
		os.write_file(os.join_path(out, '.sha256'), sdl3_dmg_sha256 + '\n')!
	}
	run(['hdiutil', 'detach', mnt]) or {}
	if copy_err != '' {
		return error(copy_err)
	}
	for name, _ in slices {
		dest := os.join_path(sdl3_base, name)
		os.rmdir_all(dest) or {}
		os.mv(os.join_path(work, name), dest)!
	}
	os.rmdir_all(work) or {}
	return dirs
}

// Use the build pins for diagnostics too, so old artifacts cannot satisfy doctor.
fn check_binaries(target string) ! {
	sdl := match target {
		'macos', 'ios', 'ios-simulator' { ['SDL3.framework', 'SDL3'] }
		'windows' { ['bin', 'SDL3.dll'] }
		'linux', 'android-arm64' { ['lib', 'libSDL3.so'] }
		'web' { ['lib', 'libSDL3.a'] }
		else { return error('unknown dependency target: ${target}') }
	}
	desktop := target in ['macos', 'linux', 'windows']
	t := Target{ name: if desktop { '' } else { target } }
	mut expected := [os.join_path(vendor_bin, 'sdl3', sdl3_version, target, sdl.join(os.path_separator))]
	for g in [wuffs_glue, stb_vorbis_glue, dr_wav_glue] {
		lib_dir := t.dir(os.join_path(vendor_bin, g.lib, g.commit[..8]))
		expected << os.join_path(lib_dir, 'volery_${g.name}.o')
	}
	for l in [...text_libs, zstd_lib] {
		lib_dir := t.dir(os.join_path(vendor_bin, l.name, l.commit[..8]))
		expected << os.join_path(lib_dir, 'lib${l.archive}.a')
	}
	spirv := t.dir(os.join_path(vendor_bin, 'spirv', spirv_id()))
	for lib in ['glslang', 'MachineIndependent', 'GenericCodeGen', 'OSDependent', 'SPIRV',
		'glslang-default-resource-limits', 'SPIRV-Tools', 'SPIRV-Tools-opt', 'spirv-cross-c',
		'spirv-cross-glsl', 'spirv-cross-hlsl', 'spirv-cross-msl', 'spirv-cross-core'] {
		expected << os.join_path(spirv, 'lib', 'lib${lib}.a')
	}
	for glue in ['glslang', 'spirv_cross'] {
		expected << os.join_path(spirv, 'volery_${glue}.o')
	}
	missing := expected.filter(!os.is_file(it))
	if missing.len > 0 {
		return error('missing:\n' + missing.map(it.replace(root + os.path_separator, '')).join('\n'))
	}
	println('OK SDL3 and native libraries (${target})')
}

// A checkout can have only some submodules initialized (for example, after
// pulling a revision that adds a library). Prepare the default build's new
// sources, without touching already checked-out submodules.
fn init_default_sources() ! {
	mut libs := [wuffs_glue.lib, stb_vorbis_glue.lib, dr_wav_glue.lib, zstd_lib.name]
	libs << text_libs.map(it.name)
	libs << spirv_libs.map(it.name)
	missing := libs.filter(!os.exists(os.join_path(root, 'vendor', it, '.git')))
	if missing.len > 0 {
		run(['git', '-C', root, 'submodule', 'update', '--init', '--recursive', '--',
			...missing.map('vendor/${it}')])!
	}
}

fn main() {
	if '--check' in os.args {
		check_binaries(os.args[os.args.index('--check') + 1] or { '' }) or {
			eprintln('deps: ${err}')
			exit(1)
		}
		return
	}
	if '--sdl3-bin-dir' in os.args {
		println(os.join_path(sdl3_dir(), 'bin'))
		return
	}
	if '--wuffs' in os.args || '--stb-vorbis' in os.args || '--dr-wav' in os.args
		|| '--spirv' in os.args || '--text' in os.args || '--tracy' in os.args
		|| '--zstd' in os.args || '--exr' in os.args || '--basis' in os.args
		|| '--texcomp' in os.args {
		if '--texcomp' in os.args {
			for l in [bc7enc_lib, astcenc_lib] {
				println(build_clib(l, host_target) or {
					eprintln('deps: ${err}')
					exit(1)
				})
			}
		}
		if '--basis' in os.args {
			println(build_clib(basisu_lib, host_target) or {
				eprintln('deps: ${err}')
				exit(1)
			})
		}
		if '--exr' in os.args {
			println(build_clib(tinyexr_lib, host_target) or {
				eprintln('deps: ${err}')
				exit(1)
			})
		}
		if '--zstd' in os.args {
			println(build_clib(zstd_lib, host_target) or {
				eprintln('deps: ${err}')
				exit(1)
			})
		}
		if '--tracy' in os.args {
			println(build_clib(tracy_lib, host_target) or {
				eprintln('deps: ${err}')
				exit(1)
			})
		}
		if '--text' in os.args {
			for a in build_text(host_target) or {
				eprintln('deps: ${err}')
				exit(1)
			} {
				println(a)
			}
		}
		if '--spirv' in os.args {
			println(build_spirv(host_target) or {
				eprintln('deps: ${err}')
				exit(1)
			})
		}
		if '--wuffs' in os.args {
			println(build_wuffs() or {
				eprintln('deps: ${err}')
				exit(1)
			})
		}
		if '--stb-vorbis' in os.args {
			println(build_stb_vorbis() or {
				eprintln('deps: ${err}')
				exit(1)
			})
		}
		if '--dr-wav' in os.args {
			println(build_dr_wav() or {
				eprintln('deps: ${err}')
				exit(1)
			})
		}
		return
	}
	if '--ios' in os.args {
		for p in build_ios() or {
			eprintln('deps: ${err}')
			exit(1)
		} {
			println('ok   ios: ${p.replace(root + '/', '')}')
		}
		return
	}
	if '--web' in os.args {
		for p in build_web() or {
			eprintln('deps: ${err}')
			exit(1)
		} {
			println('ok   web: ${p.replace(root + '/', '')}')
		}
		return
	}
	if '--android' in os.args {
		for p in build_android() or {
			eprintln('deps: ${err}')
			exit(1)
		} {
			println('ok   android: ${p.replace(root + '/', '')}')
		}
		return
	}
	if '--sdl3-path' in os.args {
		println(sdl3() or {
			eprintln('deps: ${err}')
			exit(1)
		})
		return
	}
	all := '--all' in os.args
	host := host_platform()
	mut host_path := ''
	// sokol-shdc is only the reference of tools/shader_parity.vsh and the
	// compiler of the Phase 0 spike's headers (run-time shader compilation
	// plan, S6): fetched on request, not by default.
	want_shdc := all || '--path' in os.args || '--sokol-shdc' in os.args
	for b in shdc_binaries {
		if !want_shdc {
			break
		}
		if !all && b.platform != host {
			continue
		}
		path := fetch(b) or {
			eprintln('deps: ${err}')
			exit(1)
		}
		if b.platform == host {
			host_path = path
		}
		if '--path' !in os.args {
			println('ok   sokol-shdc ${b.platform}: ${path.replace(root + '/', '')}')
		}
	}
	if '--path' in os.args {
		println(host_path)
		return
	}
	init_default_sources() or {
		eprintln('deps: could not initialize native library sources: ${err}')
		exit(1)
	}
	$if !macos && !windows {
		// Only vendor/SDL has `update = none` (.gitmodules): clones skip it
		// unless the build needs it.
		run(['git', '-C', root, 'submodule', 'update', '--init', '--checkout', '--depth', '1',
			'vendor/SDL']) or {
			eprintln('deps: ${err}')
			exit(1)
		}
	}
	sdl3_path := sdl3() or {
		eprintln('deps: ${err}')
		exit(1)
	}
	println('ok   SDL3 ${sdl3_version}: ${sdl3_path.replace(root + '/', '')}')
	wuffs_obj := build_wuffs() or {
		eprintln('deps: ${err}')
		exit(1)
	}
	println('ok   Wuffs: ${wuffs_obj.replace(root + '/', '')}')
	stb_obj := build_stb_vorbis() or {
		eprintln('deps: ${err}')
		exit(1)
	}
	println('ok   stb_vorbis: ${stb_obj.replace(root + '/', '')}')
	wav_obj := build_dr_wav() or {
		eprintln('deps: ${err}')
		exit(1)
	}
	println('ok   dr_wav: ${wav_obj.replace(root + '/', '')}')
	spirv_dir := build_spirv(host_target) or {
		eprintln('deps: ${err}')
		exit(1)
	}
	println('ok   SPIR-V compiler: ${spirv_dir.replace(root + '/', '')}')
	for a in build_text(host_target) or {
		eprintln('deps: ${err}')
		exit(1)
	} {
		println('ok   text: ${a.replace(root + '/', '')}')
	}
	zstd_a := build_clib(zstd_lib, host_target) or {
		eprintln('deps: ${err}')
		exit(1)
	}
	println('ok   zstd: ${zstd_a.replace(root + '/', '')}')
}
