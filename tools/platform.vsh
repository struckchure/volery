#!/usr/bin/env -S v run

// platform.vsh builds a program for a platform the V compiler does not
// link for itself (Phase 12, docs/phases/phase-12-platform-breadth.md §3.4):
// iOS, an arm64 `.app` for the iOS Simulator, or with `--device` for an
// iPhone or iPad; Android, an arm64-v8a debug APK; the web, wasm32 with
// WebGL2 through emscripten. It only builds; installing and running are
// printed at the end.
//
//   v run tools/deps.vsh --ios                            # once: the iOS libraries
//   v run tools/platform.vsh ios examples/input/touch_input.v
//   v run tools/platform.vsh ios examples/3d/3d_scene.v --device
//   --debug                 # -O0 -g instead of -O2
//   --bundle-id <id>        # instead of org.volery.examples.<name>
//   --landscape             # landscape only (also for android)
//
//   v run tools/deps.vsh --android                        # once: the Android libraries
//   v run tools/platform.vsh android examples/input/touch_input.v
//   --debug                 # -O0 -g, not stripped
//   --package <name>        # instead of org.volery.examples.<name>
//   --landscape             # landscape only
//
// Android output: build/android/<name>/<name>.apk (see build_android below).
//
//   v run tools/deps.vsh --web                            # once: the web libraries
//   v run tools/platform.vsh web examples/window/clear_color.v
//   --debug                 # -O0 -g instead of -O2, with emscripten's assertions
//   --closure-pool <n>      # closures per function type (default 256, see build_web)
//   --precompiled-shaders   # ship the variants the program uses, compiled for
//                           # WebGL2, and leave the shader compiler out
//                           # (-d volery_precompiled_shaders; see build_web)
//   --shader-keys <file>    # with --precompiled-shaders: keys recorded by your
//                           # own runs (VOLERY_SHADER_KEYS=<file>), added to the
//                           # tool's recording run
//   --shader-keys-only      # use --shader-keys as-is; skip the recording run
//
// Web output: build/web/<name>/{index.html,<name>.js,<name>.wasm,<name>.data}
// (see build_web below); serve the directory over HTTP to open it.
//
// Output: build/ios/<name>[-device]/<Name>.app (and the intermediate files
// beside it). Device builds are signed when VOLERY_IOS_SIGN_IDENTITY names a
// signing identity (`security find-identity -v -p codesigning`); with
// VOLERY_IOS_PROFILE (a .mobileprovision) the profile is embedded and its
// entitlements are used. Without an identity the app is left unsigned and
// the commands to sign it are printed.
//
// How (iOS):
// 1. V writes the program as one C file and the C flags it would use
//    (`v -os ios -o app.c -dump-c-flags flags.txt`). V then tries to build
//    its helper objects for the host and fails; the dump is written before
//    that, so the failure is expected and ignored.
// 2. The flags name host builds. Objects with a source beside them (V's
//    helpers: GC, segfault handler, threads, NSLog) are compiled again for
//    the target; libraries under vendor/bin/<lib>/<id>/ are swapped for the
//    target's build in vendor/bin/<lib>/<id>/<ios|ios-simulator>/ (`deps.vsh
//    --ios`); `-lgc` becomes V's bundled Boehm GC compiled for the target;
//    SDL3's -F switches to the simulator slice for simulator builds.
// 3. The program's `main` becomes `volery_app_main`, started by
//    tools/ios/main.c through SDL_RunApp (UIKit owns `main`).
// 4. Everything is compiled with Xcode's clang (`xcrun -sdk iphoneos|
//    iphonesimulator`, arm64, iOS 15+) and linked; the bundle gets the
//    executable, Info.plist, Frameworks/SDL3.framework (rpath
//    @executable_path/Frameworks), and the checkout's assets/ and shaders/
//    at the same relative places (VOLERY_ASSET_ROOT and the shader tables
//    resolve there; volery.pkg.shader `VariantTable.from_sources`).
// 5. The simulator build is signed ad hoc; the device build as above.
//
// How (Android): steps 1 and 2 as for iOS (`v -os android`; libraries from
// vendor/bin/<lib>/<id>/android-arm64/, `deps.vsh --android`), compiled
// with the NDK's clang for aarch64, API 26+, and linked as the shared
// library libmain.so (libc++ linked statically). V's `main` becomes
// `volery_app_main`, called by tools/android/main.c's `SDL_main`, which
// SDL's Java activity calls after loading libSDL3.so and libmain.so. That
// glue first copies the APK's assets/ and shaders/ (listed in
// volery_assets.txt) into the app's internal storage, which becomes the
// working directory and VOLERY_ASSET_ROOT. The APK is put together without
// Gradle: SDL's Java classes and a VoleryActivity subclass (javac, d8), a
// manifest (aapt2 link, assets with -A), lib/arm64-v8a/ (libmain.so,
// libSDL3.so), zipalign and apksigner with a debug key
// (build/android/debug.keystore, made once with keytool) or
// VOLERY_ANDROID_KEYSTORE (with VOLERY_ANDROID_KEYSTORE_PASS,
// VOLERY_ANDROID_KEY_ALIAS, VOLERY_ANDROID_KEY_PASS).
import os
import crypto.sha256
import json2

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const vendor_bin = os.join_path(root, 'vendor', 'bin')
const sdl3_version = '3.4.20' // tools/deps.vsh, internal/sdl3/sdl3.c.v
const ios_min_version = '15.0' // tools/deps.vsh

// The Android pins (tools/deps.vsh keeps android_api and the NDK the same).
const android_api = '26' // minSdk
const android_target_sdk = '36'
const android_ndk_version = '29.0.14206865'
const android_build_tools = '36.0.0'

struct Target {
	name     string // vendor/bin directory: ios, ios-simulator, android-arm64
	sdk      string // xcrun -sdk
	min      string // deployment target flag
	platform string // CFBundleSupportedPlatforms
	deps     string // the tools/deps.vsh switch that builds its libraries
}

const ios_device = Target{'ios', 'iphoneos', '-miphoneos-version-min=${ios_min_version}', 'iPhoneOS', '--ios'}
const ios_simulator = Target{'ios-simulator', 'iphonesimulator', '-mios-simulator-version-min=${ios_min_version}', 'iPhoneSimulator', '--ios'}
const android_arm64 = Target{'android-arm64', '', '', 'android', '--android'}
const web = Target{'web', '', '', 'web', '--web'}

fn (t Target) cc() []string {
	if t.platform == 'android' {
		return [os.join_path(ndk_bin() or { panic(err) }, 'aarch64-linux-android${android_api}-clang')]
	}
	return ['xcrun', '-sdk', t.sdk, 'clang', '-arch', 'arm64', t.min]
}

fn run(args []string) ! {
	res := os.exec(args)
	if res.exit_code != 0 {
		return error('${args.join(' ')} failed:\n${res.output}')
	}
}

fn usage() {
	eprintln('usage: v run tools/platform.vsh ios <program.v|dir> [--device] [--debug] [--bundle-id <id>]')
	eprintln('       v run tools/platform.vsh android <program.v|dir> [--debug] [--package <name>]')
	eprintln('       v run tools/platform.vsh web <program.v|dir> [--debug] [--closure-pool <n>] [--precompiled-shaders [--shader-keys <file> [--shader-keys-only]]]')
	eprintln('       all targets: [--project] [--out <output-dir>] [--name <program-name>]')
	exit(2)
}

// option_value is the value after `name` in `args`, or '' without one.
fn option_value(args []string, name string) string {
	i := args.index(name)
	if i < 0 {
		return ''
	}
	if i + 1 >= args.len {
		usage()
	}
	return args[i + 1]
}

fn main() {
	args := os.args[1..]
	if args.len < 2 || args[0] !in ['ios', 'android', 'web'] {
		usage()
	}
	build_platform(args) or {
		eprintln('platform: ${err}')
		exit(1)
	}
}

struct BuildPaths {
	program string
	name    string
	work    string
	project string // game root, or empty for engine examples
}

// For the CLI. Paths are relative to the build's output directory.
struct Artifact {
	path   string
	id     string // bundle ID / Android package
	signed bool
}

fn build_platform(args []string) ! {
	target := args[0]
	program := os.real_path(args[1])
	check_program(program)!
	n := option_value(args, '--name')
	name := if n == '' { program_name(program) } else { n }
	if name == '' || name.bytes().any(!it.is_alnum() && it !in [`_`, `-`]) {
		return error('program name must contain only letters, digits, underscores and hyphens')
	}
	device := '--device' in args
	output := option_value(args, '--out')
	work := if output == '' {
		os.join_path(root, 'build', target, if target == 'ios' && device {
			'${name}-device'
		} else {
			name
		})
	} else {
		os.abs_path(output)
	}
	project := if '--project' in args { os.getwd() } else { '' }
	paths := BuildPaths{program, name, work, project}
	debug := '--debug' in args
	keys := option_value(args, '--shader-keys')
	shader_keys := if keys == '' { '' } else { os.abs_path(keys) }
	os.chdir(if project == '' { root } else { project })!
	manifest := os.join_path(work, 'volery-artifact.json')
	if os.is_file(manifest) {
		os.rm(manifest)!
	}
	if args[0] == 'web' {
		precompiled := '--precompiled-shaders' in args
		keys_only := '--shader-keys-only' in args
		if keys_only && (!precompiled || shader_keys == '') {
			return error('--shader-keys-only requires --precompiled-shaders and --shader-keys <file>')
		}
		if shader_keys != '' {
			if !precompiled {
				return error('--shader-keys requires --precompiled-shaders')
			}
			if !os.is_file(shader_keys) || os.file_size(shader_keys) == 0 {
				return error('shader keys file is missing or empty: ${shader_keys}')
			}
		}
		pool := option_value(args, '--closure-pool')
		if pool != '' && (!pool.bytes().all(it.is_digit()) || pool.int() < 1) {
			return error('--closure-pool must be a positive integer')
		}
		build_web(paths, debug, if pool == '' {
			default_closure_pool
		} else {
			pool.int()
		}, precompiled, shader_keys, keys_only)!
		os.write_file(manifest, json2.encode(Artifact{ path: 'index.html' },
			escape_unicode: true
			time_as_unix:   true
		))!
		return
	}
	if args[0] == 'android' {
		artifact := build_android(paths, debug, option_value(args, '--package'))!
		os.write_file(manifest, json2.encode(artifact, escape_unicode: true, time_as_unix: true))!
		return
	}
	artifact := build_ios(paths, device, debug, option_value(args, '--bundle-id'))!
	os.write_file(manifest, json2.encode(artifact, escape_unicode: true, time_as_unix: true))!
}

// program_name is the name of `program`: a `.v` file's stem, or a program
// directory's name (`demos/fps` is `fps`).
fn program_name(program string) string {
	if os.is_dir(program) {
		return os.file_name(program.trim_right('/'))
	}
	return os.file_name(program).all_before_last('.v')
}

// check_program fails unless `program` is a `.v` file or a directory.
fn check_program(program string) ! {
	if !os.is_file(program) && !os.is_dir(program) {
		return error('no such program: ${program}')
	}
}

// asset_dirs are the directories shipped as `assets/` and `shaders/`: a
// program directory with its own `assets/` (such as `demos/fps`) ships that
// instead of the checkout's, which holds every example's assets.
fn copy_assets(b BuildPaths, dest string) ! {
	own := os.join_path(b.program, 'assets')
	assets := if os.is_dir(own) {
		own
	} else {
		os.join_path(if b.project != '' { b.project } else { root }, 'assets')
	}
	for dir, src in {
		'assets':  assets
		'shaders': os.join_path(root, 'shaders')
	} {
		out := os.join_path(dest, dir)
		if os.is_dir(src) {
			run(['rsync', '-a', '--exclude', 'gen/', '--exclude', '.DS_Store', src + '/', out + '/'])!
		} else {
			os.mkdir_all(out)!
		}
	}
}

// app_name turns `3d_scene` into `3dScene`, the bundle and executable name.
fn app_name(name string) string {
	return name.split('_').filter(it != '').map(it.capitalize()).join('')
}

struct Flags {
mut:
	compile []string // -D, -I, -F, -f… for every C file
	link    []string // objects, libraries, -l, -framework, -F
	objc    bool     // the program is compiled as Objective-C
	gc      bool     // -lgc: V's bundled Boehm GC
	sources []string // host objects to compile again from these sources
}

fn build_ios(b BuildPaths, device bool, debug bool, bundle_id_arg string) !Artifact {
	$if !macos {
		return error('iOS builds need macOS with Xcode')
	}
	t := if device { ios_device } else { ios_simulator }
	name := b.name
	program := b.program
	exe := app_name(name)
	bundle_id := if bundle_id_arg != '' {
		bundle_id_arg
	} else {
		'org.volery.examples.${name.replace('_', '-')}'
	}
	if bundle_id.split('.').any(it == '' || it.bytes().any(!it.is_alnum() && it != `-`)) {
		return error('invalid iOS bundle ID `${bundle_id}`')
	}
	sdl_dir := os.join_path(vendor_bin, 'sdl3', sdl3_version, t.name)
	if !os.exists(os.join_path(sdl_dir, 'SDL3.framework')) {
		return error('${sdl_dir} is missing; run `v run tools/deps.vsh --ios`')
	}
	work := b.work
	os.mkdir_all(os.join_path(work, 'obj'))!
	c_file := os.join_path(work, 'app.c')
	flags_file := os.join_path(work, 'flags.txt')
	os.rm(c_file) or {}
	os.rm(flags_file) or {}

	// 1. V: the C file and its flags; 3. the entry point.
	vroot := v_to_c(program, 'ios', [], c_file, flags_file)!

	// 2. The flags, for the target.
	mut f := target_flags(os.read_lines(flags_file)!, t)!
	f.compile << ['-I', os.join_path(vroot, 'thirdparty', 'libgc', 'include'), '-I',
		os.join_path(root, 'tools', 'ios', 'include')]
	if '-DLARGE_CONFIG=1' !in f.compile {
		// Boehm registers the data of every loaded image as a root, and an
		// iOS app loads hundreds of system images: with the default 2048 root
		// sets it aborts at startup ("Too many root sets"). Host builds get
		// LARGE_CONFIG (8192) from V's flags.
		f.compile << '-DLARGE_CONFIG=1'
	}

	// 4. Compile and link.
	opt := if debug { ['-O0', '-g'] } else { ['-O2'] }
	cc := t.cc()
	obj_dir := os.join_path(work, 'obj')
	mut objs := []string{}
	app_obj := os.join_path(obj_dir, 'app.o')
	println('platform: compiling app.c (${t.sdk})')
	mut app_args := cc.clone()
	app_args << opt
	// The warning switches V's own clang builds use: its C output trips
	// clang 16+'s function-pointer and int-conversion errors otherwise.
	app_args << ['-w', '-fwrapv', '-Wno-incompatible-function-pointer-types',
		'-Wno-typedef-redefinition', '-Wno-int-conversion', '-include', os.join_path(root, 'tools', 'ios', 'include',
			'volery_ios_prelude.h')]
	if f.objc {
		app_args << ['-x', 'objective-c']
	}
	app_args << f.compile
	app_args << ['-c', c_file, '-o', app_obj]
	run(app_args)!
	objs << app_obj
	mut extra := f.sources.clone()
	if f.gc {
		extra << os.join_path(vroot, 'thirdparty', 'libgc', 'gc.c')
	}
	extra << os.join_path(root, 'tools', 'ios', 'main.c')
	for i, src in extra {
		obj := os.join_path(obj_dir, '${i}_${os.file_name(src).all_before_last('.')}.o')
		mut a := cc.clone()
		a << opt
		a << '-w'
		if src.ends_with('.m') {
			// Objective-C glue is written for ARC
			// (internal/sokol_gfx/volery_sokol_metal.m).
			a << f.compile
			a << ['-x', 'objective-c']
		} else {
			a << f.compile.filter(it != '-fobjc-arc')
		}
		a << ['-c', src, '-o', obj]
		run(a)!
		objs << obj
	}
	bundle := os.join_path(work, '${exe}.app')
	os.rmdir_all(bundle) or {}
	os.mkdir_all(os.join_path(bundle, 'Frameworks'))!
	println('platform: linking ${exe}')
	mut link_args := cc.clone()
	link_args << objs
	link_args << f.link
	link_args << ['-Wl,-rpath,@executable_path/Frameworks', '-o', os.join_path(bundle, exe)]
	if debug {
		link_args << '-g'
	}
	run(link_args)!

	// 5. The bundle.
	os.write_file(os.join_path(bundle, 'Info.plist'), info_plist(exe, bundle_id, t))!
	fw_dest := os.join_path(bundle, 'Frameworks', 'SDL3.framework')
	run(['ditto', os.join_path(sdl_dir, 'SDL3.framework'), fw_dest])!
	for junk in ['Headers', 'CMake', 'INSTALL.md', 'README.md', 'LICENSE.txt'] {
		p := os.join_path(fw_dest, junk)
		if os.is_dir(p) {
			os.rmdir_all(p)!
		} else {
			os.rm(p) or {}
		}
	}
	copy_assets(b, bundle)!
	signed := sign(bundle, fw_dest, bundle_id, t, work)!
	size := os.exec(['du', '-sh', bundle]).output.fields()[0] or { '?' }
	println('platform: built ${bundle.replace(root + '/', '')} (${size}, bundle id ${bundle_id})')
	if device {
		if !signed {
			println('
The app is not signed. Sign it with your Apple development identity and a
provisioning profile for ${bundle_id} (or pass --bundle-id), e.g.:

  VOLERY_IOS_SIGN_IDENTITY="Apple Development: …" VOLERY_IOS_PROFILE=path/to/x.mobileprovision \\
    v run tools/platform.vsh ios ${program.replace(root + '/', '')} --device

or by hand: copy the profile to ${exe}.app/embedded.mobileprovision, then
  codesign -f -s "<identity>" ${exe}.app/Frameworks/SDL3.framework
  codesign -f -s "<identity>" --entitlements <entitlements.plist> ${exe}.app')
		}
		println('
Install and run on a connected device (Xcode 15+):
  xcrun devicectl list devices
  xcrun devicectl device install app --device <id> ${bundle}
  xcrun devicectl device process launch --console --device <id> ${bundle_id}')
	} else {
		println('
Install and run in a booted simulator:
  xcrun simctl install booted ${bundle}
  xcrun simctl launch --console-pty booted ${bundle_id}')
	}
	return Artifact{os.file_name(bundle), bundle_id, signed}
}

// v_to_c writes `program` as one C file for `target_os` with the C flags V
// would use, renames its `main` to `volery_app_main` (started by the
// platform's entry glue) and returns V's root directory. V then tries to
// build its helper objects for the host and fails; the dump is written
// before that, so the failure is expected and ignored.
fn v_to_c(program string, target_os string, v_args []string, c_file string, flags_file string) !string {
	println('platform: v -os ${target_os} ${v_args.join(' ')} ${program.replace(root + '/', '')}')
	v := os.getenv_opt('VEXE') or { 'v' }
	mut cmd := [v, '-os', target_os]
	cmd << v_args
	cmd << ['-dump-c-flags', flags_file, '-o', c_file, program]
	res := os.exec(cmd)
	if !os.exists(c_file) || !os.exists(flags_file) {
		return error('V did not write the C output:\n${res.output}')
	}
	if res.exit_code != 0 && !res.output.contains('failed to build C object') {
		return error('V failed:\n${res.output}')
	}
	mut csrc := os.read_file(c_file)!
	main_sig := 'int main(int argc, char** argv) {'
	if csrc.count(main_sig) != 1 {
		return error('expected one `${main_sig}` in ${c_file}')
	}
	csrc = csrc.replace(main_sig, 'int volery_app_main(int argc, char** argv) {')
	os.write_file(c_file, csrc)!
	unsafe { csrc.free() }
	return vroot_of(v)
}

// vroot_of is the directory of the V compiler `v` runs: VEXE when set (as
// `v run` does), else what the vvm shim resolves for this project.
fn vroot_of(v string) !string {
	if vexe := os.getenv_opt('VEXE') {
		return os.dir(os.real_path(vexe))
	}
	res := os.exec(['vvm', 'which', '--strict'])
	if res.exit_code == 0 && res.output.trim_space() != '' {
		return os.dir(res.output.trim_space())
	}
	path := os.find_abs_path_of_executable(v) or { return error('cannot find ${v}') }
	return os.dir(os.real_path(path))
}

// target_flags turns V's dumped flags (host builds) into the target's
// (step 2 above).
fn target_flags(lines []string, t Target) !Flags {
	mut f := Flags{}
	mut i := 0
	for i < lines.len {
		line := lines[i].trim_space()
		i++
		if line == '' {
			continue
		}
		if line == '-x' {
			if i < lines.len && lines[i].trim_space() == 'objective-c' {
				f.objc = true
			}
			i++
			continue
		}
		if line == '-lgc' {
			f.gc = true
			continue
		}
		if line.starts_with('-Wl,-rpath') {
			continue
		}
		if line.starts_with('-framework') || line.starts_with('-l') {
			f.link << line.fields()
			continue
		}
		if line.starts_with('-L') {
			f.link << '-L' + line[2..].trim_space().trim('"')
			continue
		}
		if line.starts_with('-F') {
			mut fw_dir := os.norm_path(line[2..].trim_space().trim('"'))
			sdl_dev := os.join_path(vendor_bin, 'sdl3', sdl3_version, 'ios')
			if fw_dir == sdl_dev {
				fw_dir = os.join_path(vendor_bin, 'sdl3', sdl3_version, t.name)
			} else if fw_dir.starts_with(vendor_bin + '/') {
				return error('unexpected host framework directory ${fw_dir}')
			}
			f.compile << '-F${fw_dir}'
			f.link << '-F${fw_dir}'
			continue
		}
		if line.starts_with('-I') {
			f.compile << ['-I', line[2..].trim_space().trim('"')]
			continue
		}
		if line.starts_with('-') {
			f.compile << line
			continue
		}
		path := os.norm_path(line.trim('"'))
		if !path.ends_with('.o') && !path.ends_with('.a') {
			return error('unexpected flag ${line}')
		}
		if path.starts_with(vendor_bin + '/') {
			f.link << target_lib(path, t)!
			continue
		}
		stem := path.all_before_last('.')
		src := ['.c', '.m', '.cc', '.cpp'].map(stem + it).filter(os.is_file(it))
		if src.len == 0 {
			return error('no source for ${path} to build it for ${t.name}')
		}
		f.sources << src[0]
	}
	return f
}

// target_lib maps a host build vendor/bin/<lib>/<id>/<rest> to the target's
// vendor/bin/<lib>/<id>/<target>/<rest>.
fn target_lib(path string, t Target) !string {
	parts := path[vendor_bin.len + 1..].split('/')
	if parts.len < 3 {
		return error('unexpected library path ${path}')
	}
	mapped := os.join_path(vendor_bin, parts[0], parts[1], t.name, parts[2..].join('/'))
	if !os.exists(mapped) {
		return error('${mapped} is missing; run `v run tools/deps.vsh ${t.deps}`')
	}
	return mapped
}

// landscape_only is `--landscape`: the app runs in landscape only (a
// shooter, say), on iOS and Android.
fn landscape_only() bool {
	return '--landscape' in os.args
}

// ios_orientations lists the plist's orientations, phone or iPad.
fn ios_orientations(ipad bool) string {
	mut o := []string{}
	if !landscape_only() {
		o << 'UIInterfaceOrientationPortrait'
		if ipad {
			o << 'UIInterfaceOrientationPortraitUpsideDown'
		}
	}
	o << ['UIInterfaceOrientationLandscapeLeft', 'UIInterfaceOrientationLandscapeRight']
	return o.map('\t\t<string>${it}</string>').join('\n')
}

fn info_plist(exe string, bundle_id string, t Target) string {
	return '<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleExecutable</key>
	<string>${exe}</string>
	<key>CFBundleIdentifier</key>
	<string>${bundle_id}</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>${exe}</string>
	<key>CFBundleDisplayName</key>
	<string>${exe}</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>0.0.0</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>CFBundleSupportedPlatforms</key>
	<array>
		<string>${t.platform}</string>
	</array>
	<key>DTPlatformName</key>
	<string>${t.sdk}</string>
	<key>LSRequiresIPhoneOS</key>
	<true/>
	<key>MinimumOSVersion</key>
	<string>${ios_min_version}</string>
	<key>UIDeviceFamily</key>
	<array>
		<integer>1</integer>
		<integer>2</integer>
	</array>
	<key>UILaunchScreen</key>
	<dict/>
	<key>UIRequiredDeviceCapabilities</key>
	<array>
		<string>arm64</string>
	</array>
	<key>UIRequiresFullScreen</key>
	<true/>
	<key>UIStatusBarHidden</key>
	<true/>
	<key>UISupportedInterfaceOrientations</key>
	<array>
${ios_orientations(false)}
	</array>
	<key>UISupportedInterfaceOrientations~ipad</key>
	<array>
${ios_orientations(true)}
	</array>
</dict>
</plist>
'
}

// sign signs the bundle: ad hoc for the simulator; for a device with
// VOLERY_IOS_SIGN_IDENTITY (and VOLERY_IOS_PROFILE's entitlements, a
// wildcard app id narrowed to `bundle_id`, as Xcode does), else not at
// all. Returns whether the bundle is signed.
fn sign(bundle string, framework string, bundle_id string, t Target, work string) !bool {
	if t.name == 'ios-simulator' {
		run(['codesign', '--force', '--sign', '-', '--timestamp=none', framework])!
		run(['codesign', '--force', '--sign', '-', '--timestamp=none', bundle])!
		return true
	}
	identity := os.getenv('VOLERY_IOS_SIGN_IDENTITY')
	if identity == '' {
		return false
	}
	mut app_args := ['codesign', '--force', '--sign', identity, '--timestamp=none']
	profile := os.getenv('VOLERY_IOS_PROFILE')
	if profile != '' {
		os.cp(profile, os.join_path(bundle, 'embedded.mobileprovision'))!
		decoded := os.join_path(work, 'profile.plist')
		run(['security', 'cms', '-D', '-i', profile, '-o', decoded])!
		ent := os.exec(['/usr/libexec/PlistBuddy', '-x', '-c', 'Print :Entitlements', decoded])
		if ent.exit_code != 0 {
			return error('no entitlements in ${profile}:\n${ent.output}')
		}
		ent_file := os.join_path(work, 'entitlements.plist')
		os.write_file(ent_file, ent.output)!
		app_id := os.exec(['/usr/libexec/PlistBuddy', '-c', 'Print :application-identifier', ent_file]).output.trim_space()
		if app_id.ends_with('*') {
			run(['/usr/libexec/PlistBuddy', '-c',
				'Set :application-identifier ${app_id.all_before_last('*')}${bundle_id}', ent_file])!
		}
		app_args << ['--entitlements', ent_file]
	}
	run(['codesign', '--force', '--sign', identity, '--timestamp=none', framework])!
	app_args << bundle
	run(app_args)!
	return true
}

// ndk_root is the Android NDK: $ANDROID_NDK_HOME, else
// $ANDROID_HOME/ndk/<android_ndk_version> (as tools/deps.vsh).
fn ndk_root() !string {
	if ndk := os.getenv_opt('ANDROID_NDK_HOME') {
		return ndk
	}
	ndk := os.join_path(android_sdk()!, 'ndk', android_ndk_version)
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

// android_sdk is the Android SDK: $ANDROID_HOME, else $ANDROID_SDK_ROOT.
fn android_sdk() !string {
	return os.getenv_opt('ANDROID_HOME') or {
		os.getenv_opt('ANDROID_SDK_ROOT') or {
			return error('set ANDROID_HOME to the Android SDK')
		}
	}
}

// android_package turns `3d_scene` into a valid Java package segment:
// letters, digits and `_`, starting with a letter (`x3d_scene`).
fn android_package(name string) string {
	mut seg := name.replace('-', '_').to_lower()
	if seg == '' || !seg[0].is_letter() {
		seg = 'x' + seg
	}
	return 'org.volery.examples.${seg}'
}

// build_android builds `program` as an arm64-v8a debug APK in
// build/android/<name>/<name>.apk (the file header says how).
fn build_android(b BuildPaths, debug bool, package_arg string) !Artifact {
	$if windows {
		return error('Android builds need macOS or Linux; Windows SDK and NDK launchers are not supported yet')
	}
	t := android_arm64
	program := b.program
	name := b.name
	pkg := if package_arg != '' { package_arg } else { android_package(name) }
	segments := pkg.split('.')
	if segments.len < 2 || segments.any(it == '' || !it[0].is_letter()
		|| it.bytes().any(!it.is_alnum() && it != `_`)) {
		return error('invalid Android package `${pkg}`')
	}
	sdk := android_sdk()!
	bt := os.join_path(sdk, 'build-tools', android_build_tools)
	android_jar := os.join_path(sdk, 'platforms', 'android-${android_target_sdk}', 'android.jar')
	for p in [bt, android_jar] {
		if !os.exists(p) {
			return error('${p} is missing; install build-tools ${android_build_tools} and platform android-${android_target_sdk} with sdkmanager')
		}
	}
	sdl_dir := os.join_path(vendor_bin, 'sdl3', sdl3_version, t.name)
	sdl_so := os.join_path(sdl_dir, 'lib', 'libSDL3.so')
	if !os.exists(sdl_so) {
		return error('${sdl_so} is missing; run `v run tools/deps.vsh --android`')
	}
	sdl_java := os.join_path(root, 'vendor', 'SDL', 'android-project', 'app', 'src', 'main',
		'java', 'org', 'libsdl', 'app')
	if !os.is_dir(sdl_java) {
		return error('${sdl_java} is missing; check out vendor/SDL (`git submodule update --init --checkout vendor/SDL`)')
	}
	work := b.work
	obj_dir := os.join_path(work, 'obj')
	os.mkdir_all(obj_dir)!
	c_file := os.join_path(work, 'app.c')
	flags_file := os.join_path(work, 'flags.txt')
	os.rm(c_file) or {}
	os.rm(flags_file) or {}

	// 1-3. V's C output, its flags for the target, the entry point.
	vroot := v_to_c(program, 'android', [], c_file, flags_file)!
	mut f := target_flags(os.read_lines(flags_file)!, t)!
	f.compile << ['-I', os.join_path(vroot, 'thirdparty', 'libgc', 'include'), '-I',
		os.join_path(sdl_dir, 'include')]
	// Bionic's libc holds pthreads and rt; the NDK has no libraries by those names.
	f.link = f.link.filter(it !in ['-lpthread', '-lrt'])

	// 4. Compile, and link libmain.so.
	opt := if debug { ['-O0', '-g'] } else { ['-O2'] }
	cc := t.cc()
	mut objs := []string{}
	app_obj := os.join_path(obj_dir, 'app.o')
	println('platform: compiling app.c (android-${android_api}, arm64-v8a)')
	mut app_args := cc.clone()
	app_args << opt
	app_args << ['-fPIC', '-w', '-fwrapv', '-Wno-incompatible-function-pointer-types',
		'-Wno-typedef-redefinition', '-Wno-int-conversion', '-include', os.join_path(root,
			'tools', 'android', 'include', 'volery_android_prelude.h')]
	app_args << f.compile
	app_args << ['-c', c_file, '-o', app_obj]
	run(app_args)!
	objs << app_obj
	mut extra := f.sources.clone()
	if f.gc {
		extra << os.join_path(vroot, 'thirdparty', 'libgc', 'gc.c')
	}
	extra << os.join_path(root, 'tools', 'android', 'main.c')
	for i, src in extra {
		obj := os.join_path(obj_dir, '${i}_${os.file_name(src).all_before_last('.')}.o')
		mut a := cc.clone()
		a << opt
		// The logcat tag of V's println (vlib/builtin/android_print.c).
		a << ['-fPIC', '-w', '-DV_ANDROID_LOG_TAG=volery']
		if landscape_only() {
			// SDL's activity sets the orientation from this hint, over the
			// manifest's (tools/android/main.c).
			a << '-DVOLERY_LANDSCAPE=1'
		}
		a << f.compile
		a << ['-c', src, '-o', obj]
		run(a)!
		objs << obj
	}
	stage := os.join_path(work, 'apk')
	os.rmdir_all(stage) or {}
	lib_dir := os.join_path(stage, 'lib', 'arm64-v8a')
	os.mkdir_all(lib_dir)!
	libmain := os.join_path(lib_dir, 'libmain.so')
	println('platform: linking libmain.so')
	// clang++ for libc++ (glslang, SPIRV-Cross, HarfBuzz), linked statically.
	mut link_args := [
		os.join_path(ndk_bin()!, 'aarch64-linux-android${android_api}-clang++'),
		'-shared',
		'-fPIC',
		'-static-libstdc++',
		'-Wl,--no-undefined',
		'-Wl,-z,max-page-size=16384',
		'-Wl,--build-id',
		'-o',
		libmain,
	]
	link_args << objs
	link_args << '-Wl,--start-group'
	link_args << f.link
	link_args << '-Wl,--end-group'
	link_args << ['-llog', '-landroid', '-lm', '-ldl']
	if debug {
		link_args << '-g'
	}
	run(link_args)!
	if !debug {
		run([os.join_path(ndk_bin()!, 'llvm-strip'), '--strip-unneeded', libmain])!
	}
	os.cp(sdl_so, os.join_path(lib_dir, 'libSDL3.so'))!
	// CMake's Release build keeps the symbol tables: a third of the size.
	run([os.join_path(ndk_bin()!, 'llvm-strip'), '--strip-unneeded', os.join_path(lib_dir,
		'libSDL3.so')])!

	// 5. Assets: assets/ and shaders/ (without shaders/gen/) as APK assets,
	// with their list for tools/android/main.c.
	asset_dir := os.join_path(work, 'assets')
	os.rmdir_all(asset_dir) or {}
	os.mkdir_all(asset_dir)!
	copy_assets(b, asset_dir)!
	mut files := os.walk_ext(asset_dir, '').map(it[asset_dir.len + 1..])
	files.sort()
	mut h := sha256.new()
	for rel in files {
		h.write(rel.bytes())!
		h.write(os.read_bytes(os.join_path(asset_dir, rel))!)!
	}
	stamp := h.sum([]u8{}).hex()
	os.write_file(os.join_path(asset_dir, 'volery_assets.txt'), stamp + '\n' + files.join('\n') +
		'\n')!

	// 6. Java: SDL's classes and the activity, to classes.dex.
	java_dir := os.join_path(work, 'java')
	os.rmdir_all(java_dir) or {}
	act_dir := os.join_path(java_dir, pkg.replace('.', '/'))
	os.mkdir_all(act_dir)!
	act_file := os.join_path(act_dir, 'VoleryActivity.java')
	activity := os.read_file(os.join_path(root, 'tools', 'android', 'VoleryActivity.java'))!
	os.write_file(act_file, activity.replace('VOLERY_PACKAGE', pkg))!
	mut java_srcs := os.ls(sdl_java)!.filter(it.ends_with('.java')).map(os.join_path(sdl_java,
		it))
	java_srcs << act_file
	classes := os.join_path(work, 'classes')
	os.rmdir_all(classes) or {}
	os.mkdir_all(classes)!
	println('platform: javac, d8')
	mut javac := ['javac', '--release', '17', '-nowarn', '-Xlint:none', '-classpath', android_jar,
		'-d', classes]
	javac << java_srcs
	run(javac)!
	dex_dir := os.join_path(work, 'dex')
	os.rmdir_all(dex_dir) or {}
	os.mkdir_all(dex_dir)!
	mut d8 := [os.join_path(bt, 'd8'), '--min-api', android_api, '--lib', android_jar, '--output',
		dex_dir]
	if !debug {
		d8 << '--release'
	}
	d8 << os.walk_ext(classes, '.class')
	run(d8)!
	os.cp(os.join_path(dex_dir, 'classes.dex'), os.join_path(stage, 'classes.dex'))!

	// 7. The APK: manifest and assets (aapt2), dex and libraries (zip),
	// aligned and signed.
	manifest := os.join_path(work, 'AndroidManifest.xml')
	os.write_file(manifest, android_manifest(pkg, name))!
	unsigned := os.join_path(work, '${name}.unsigned.apk')
	aligned := os.join_path(work, '${name}.aligned.apk')
	apk := os.join_path(work, '${name}.apk')
	for p in [unsigned, aligned, apk] {
		os.rm(p) or {}
	}
	println('platform: aapt2 link, zip, zipalign, apksigner')
	run([os.join_path(bt, 'aapt2'), 'link', '-o', unsigned, '-I', android_jar, '--manifest', manifest,
		'-A', asset_dir, '--min-sdk-version', android_api, '--target-sdk-version', android_target_sdk,
		'--version-code', '1', '--version-name', '0.0.0'])!
	zip_apk(stage, unsigned)!
	run([os.join_path(bt, 'zipalign'), '-P', '16', '-f', '4', unsigned, aligned])!
	ks := debug_keystore(os.dir(work))!
	signing := os.exec([os.join_path(bt, 'apksigner'), 'sign', '--ks', ks.path, '--ks-pass',
		'pass:${ks.pass}', '--ks-key-alias', ks.alias, '--key-pass', 'pass:${ks.key_pass}', '--out',
		apk, aligned])
	if signing.exit_code != 0 {
		// Do not include the command line: it can contain signing credentials.
		return error('apksigner failed (exit ${signing.exit_code}); check your keystore and credentials')
	}
	os.rm(unsigned) or {}
	os.rm(aligned) or {}
	size := os.exec(['du', '-h', apk]).output.fields()[0] or { '?' }
	println('platform: built ${apk.replace(root + '/', '')} (${size}, package ${pkg})')
	println('
Install and run on a connected device (USB debugging on) or a running emulator:
  adb install -r ${apk}
  adb shell am start -n ${pkg}/.VoleryActivity
  adb logcat | grep -E "SDL|volery"   # the log (V\'s println is tagged volery)')
	return Artifact{os.file_name(apk), pkg, true}
}

fn zip_apk(stage string, unsigned string) ! {
	cwd := os.getwd()
	os.chdir(stage)!
	defer {
		os.chdir(cwd) or {}
	}
	run(['zip', '-q', '-r', unsigned, 'classes.dex', 'lib'])!
}

struct Keystore {
	path     string
	pass     string
	alias    string
	key_pass string
}

// debug_keystore is VOLERY_ANDROID_KEYSTORE (with its passwords and alias
// from VOLERY_ANDROID_KEYSTORE_PASS, VOLERY_ANDROID_KEY_ALIAS and
// VOLERY_ANDROID_KEY_PASS), else build/android/debug.keystore, created once
// like Android Studio's debug key.
fn debug_keystore(dir string) !Keystore {
	if path := os.getenv_opt('VOLERY_ANDROID_KEYSTORE') {
		pass := os.getenv_opt('VOLERY_ANDROID_KEYSTORE_PASS') or { 'android' }
		return Keystore{
			path:     path
			pass:     pass
			alias:    os.getenv_opt('VOLERY_ANDROID_KEY_ALIAS') or { 'androiddebugkey' }
			key_pass: os.getenv_opt('VOLERY_ANDROID_KEY_PASS') or { pass }
		}
	}
	ks := Keystore{os.join_path(dir, 'debug.keystore'), 'android', 'androiddebugkey', 'android'}
	if !os.exists(ks.path) {
		println('platform: creating ${ks.path.replace(root + '/', '')}')
		run(['keytool', '-genkeypair', '-keystore', ks.path, '-storepass', ks.pass, '-alias', ks.alias,
			'-keypass', ks.key_pass, '-keyalg', 'RSA', '-keysize', '2048', '-validity', '10000',
			'-dname', 'CN=Android Debug,O=Android,C=US'])!
	}
	return ks
}

fn android_manifest(pkg string, label string) string {
	return '<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="${pkg}"
    android:installLocation="auto">
    <uses-feature android:glEsVersion="0x00030000" android:required="true" />
    <uses-feature android:name="android.hardware.touchscreen" android:required="false" />
    <uses-feature android:name="android.hardware.gamepad" android:required="false" />
    <uses-feature android:name="android.hardware.bluetooth" android:required="false" />
    <uses-feature android:name="android.hardware.usb.host" android:required="false" />
    <uses-feature android:name="android.hardware.type.pc" android:required="false" />
    <uses-permission android:name="android.permission.VIBRATE" />
    <application android:label="${label}"
        android:hasCode="true"
        android:debuggable="true"
        android:allowBackup="false"
        android:theme="@android:style/Theme.NoTitleBar.Fullscreen"
        android:enableOnBackInvokedCallback="false"
        android:hardwareAccelerated="true">
        <activity android:name=".VoleryActivity"
            android:label="${label}"
            android:alwaysRetainTaskState="true"
            android:launchMode="singleInstance"
            android:configChanges="layoutDirection|locale|grammaticalGender|fontScale|fontWeightAdjustment|orientation|uiMode|screenLayout|screenSize|smallestScreenSize|keyboard|keyboardHidden|navigation"
            android:preferMinimalPostProcessing="true"${if landscape_only() { '\n            android:screenOrientation="sensorLandscape"' } else { '' }}
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
'
}

// build_web builds `program` for the web: wasm32 through emscripten, WebGL2
// (sokol's GLES3 backend on SDL's WebGL2 context), single-threaded, into
// build/web/<name>/{index.html,<name>.js,<name>.wasm,<name>.data}.
//
// How:
// 1. V's C output and flags as for iOS (`v -os wasm32_emscripten -d
//    volery_single_threaded`, Boehm kept by compiler patch E); libraries
//    from vendor/bin/<lib>/<id>/web/ (`deps.vsh --web`). The collector
//    is built without threads (no GC_THREADS: no pthreads on this build).
// 2. Two fixes to V's C output for emscripten's musl: the stdio streams
//    are `FILE *const` there, which V's headerless preamble only matches
//    under `__linux__`; and `main` becomes `volery_app_main`, called by
//    tools/web/main.c (which also starts Boehm disabled and provides a
//    single-threaded sem_timedwait).
// 3. emcc compiles, em++ links (the SPIR-V and text libraries are C++,
//    with wasm exceptions) with WebGL2 only, a growable heap, an 8 MiB
//    stack, and assets/ and shaders/ (without shaders/gen/) preloaded into
//    emscripten's file system under `/` as <name>.data.
// 4. index.html from tools/web/index.html: a canvas (#canvas, where SDL
//    creates the WebGL2 context) and the log.
//
// The runner hands its loop to the browser (pkg/sdl/runner.v, `run_web`)
// and the collector runs only between frames (`web_frame`).
// default_closure_pool is the web's closures per function type. wasm32
// cannot write code at run time, so V gives each closure type a fixed pool
// of trampolines (`-d closure_pool_size`). The engine's long-lived records
// (systems, conditions, plugins, executor jobs, component claims) hold a
// state pointer and plain functions, not closures, so V's default of 256
// fits `3d_scene` and `sprites`. Each slot costs about 1.9 KB of wasm over
// all closure types; `--closure-pool <n>` raises it for a program that
// keeps more closures alive.
const default_closure_pool = 256

// record_shader_keys finds the shader variants `program` uses: it builds
// the program for this Mac on GL 4.1 (no storage buffers, so the same
// variants as WebGL2) and runs it once without VOLERY_INTERACTIVE (the
// examples' scripted run) with VOLERY_SHADER_KEYS set, then adds the keys
// in `extra` (from the user's own runs, for paths the scripted run does not
// reach). A variant missing on the web is an error naming the shader and
// its defs. Returns the keys file.
fn record_shader_keys(program string, work string, extra string) !string {
	keys := os.join_path(work, 'shader-keys.txt')
	os.rm(keys) or {}
	exe := os.join_path(work, 'record')
	println('platform: recording the shader variants ${os.file_name(program)} uses (GL 4.1 run)')
	run([@VEXE, '-d', 'volery_gl', '-o', exe, program])!
	r := os.exec(['env', 'VOLERY_SHADER_KEYS=${keys}', 'VOLERY_INTERACTIVE=', 'timeout', '300',
		exe])
	os.rm(exe) or {}
	if r.exit_code != 0 {
		return error('the recording run of ${program} failed (exit ${r.exit_code}):\n${r.output}')
	}
	if extra != '' {
		mut f := os.open_append(keys)!
		f.write_string(os.read_file(extra)!)!
		f.close()
	}
	n := (os.read_lines(keys) or { []string{} }).len
	println('platform: ${n} shader variants recorded')
	return keys
}

fn build_web(b BuildPaths, debug bool, closure_pool int, precompiled bool, shader_keys string, keys_only bool) ! {
	program := b.program
	for tool in ['emcc', 'em++'] {
		if !os.exists_in_system_path(tool) {
			return error('${tool} is missing; install emscripten (brew install emscripten)')
		}
	}
	t := web
	name := b.name
	sdl_dir := os.join_path(vendor_bin, 'sdl3', sdl3_version, t.name)
	if !os.exists(os.join_path(sdl_dir, 'lib', 'libSDL3.a')) {
		return error('${sdl_dir} is missing; run `v run tools/deps.vsh --web`')
	}
	work := b.work
	obj_dir := os.join_path(work, 'obj')
	os.mkdir_all(obj_dir)!
	c_file := os.join_path(work, 'app.c')
	flags_file := os.join_path(work, 'flags.txt')
	os.rm(c_file) or {}
	os.rm(flags_file) or {}

	// 1. V's C output and its flags for the target.
	mut v_args := ['-d', 'volery_single_threaded', '-d', 'closure_pool_size=${closure_pool}']
	if precompiled {
		// No glslang or SPIRV-Cross in the program (pkg/shader/compile's
		// *_notd_volery_precompiled_shaders.v files); its variants come
		// precompiled in the preloaded cache below.
		v_args << ['-d', 'volery_precompiled_shaders']
	}
	vroot := v_to_c(program, 'wasm32_emscripten', v_args, c_file, flags_file)!
	mut f := target_flags(os.read_lines(flags_file)!, t)!
	// Single-threaded: Boehm without thread support, no libpthread.
	f.compile = f.compile.filter(it !in ['-DGC_THREADS=1', '-DTHREAD_LOCAL_ALLOC=1'])
	f.link = f.link.filter(it !in ['-lpthread', '-lrt'])
	f.compile << ['-I', os.join_path(vroot, 'thirdparty', 'libgc', 'include')]
	if f.gc {
		f.compile << '-DVOLERY_WEB_GC'
	}

	// 2. musl's stdio streams.
	mut csrc := os.read_file(c_file)!
	generic_streams := '\t#else\ntypedef struct _IO_FILE FILE;\nextern FILE* stdin;\nextern FILE* stdout;\nextern FILE* stderr;\n'
	if csrc.count(generic_streams) != 1 {
		return error('expected one generic stdio declaration block in ${c_file}')
	}
	csrc = csrc.replace(generic_streams, "\t#elif defined(__EMSCRIPTEN__)\n// emscripten's musl: `FILE *const` streams (tools/platform.vsh).\ntypedef struct _IO_FILE FILE;\nextern FILE* const stdin;\nextern FILE* const stdout;\nextern FILE* const stderr;\n" +
		generic_streams)
	os.write_file(c_file, csrc)!
	unsafe { csrc.free() }

	// 3. Compile and link.
	opt := if debug { ['-O0', '-g'] } else { ['-O2'] }
	mut objs := []string{}
	app_obj := os.join_path(obj_dir, 'app.o')
	println('platform: compiling app.c (wasm32, emscripten)')
	mut app_args := ['emcc']
	app_args << opt
	app_args << ['-w', '-fwrapv', '-Wno-incompatible-function-pointer-types',
		'-Wno-typedef-redefinition', '-Wno-int-conversion']
	// emscripten's clang also makes this an error: spirv_cross's decorations
	// are passed as `i32` pointers where `const SpvDecoration **` is
	// expected (the same layout on wasm32). Only builds without
	// --precompiled-shaders contain spirv_cross. (V patch J fixed the other
	// case, an `int*` for a u8 enum parameter's address.)
	app_args << '-Wno-incompatible-pointer-types'
	app_args << f.compile
	app_args << ['-c', c_file, '-o', app_obj]
	run(app_args)!
	objs << app_obj
	mut extra := f.sources.clone()
	if f.gc {
		extra << os.join_path(vroot, 'thirdparty', 'libgc', 'gc.c')
	}
	extra << os.join_path(root, 'tools', 'web', 'main.c')
	for i, src in extra {
		obj := os.join_path(obj_dir, '${i}_${os.file_name(src).all_before_last('.')}.o')
		mut a := ['emcc']
		a << opt
		a << '-w'
		a << f.compile
		a << ['-c', src, '-o', obj]
		run(a)!
		objs << obj
	}
	out_dir := os.join_path(work, 'out')
	os.rmdir_all(out_dir) or {}
	os.mkdir_all(out_dir)!
	// The preloaded files: assets/ and shaders/ without generated or
	// Finder files, staged so emscripten packs exactly them.
	stage := os.join_path(work, 'fs')
	os.rmdir_all(stage) or {}
	os.mkdir_all(stage)!
	copy_assets(b, stage)!
	if precompiled {
		keys := if keys_only {
			shader_keys
		} else {
			record_shader_keys(program, work, shader_keys)!
		}
		// The recorded variants for WebGL2, compiled on the host into the
		// cache directory the web app reads (XDG_CACHE_HOME=/tmp/cache in
		// tools/web/main.c; pkg/shader's `VariantTable.from_sources`).
		run([@VEXE, 'run', os.join_path(root, 'tools', 'shaders.vsh'), '--warm', '--dialect',
			'glsl300es', '--keys', keys, '--cache-root', os.join_path(stage, 'cache')])!
	}
	js := os.join_path(out_dir, '${name}.js')
	println('platform: linking ${name}.js, ${name}.wasm, ${name}.data')
	mut link_args := ['em++']
	link_args << opt
	link_args << objs
	link_args << f.link
	link_args << [
		'-fwasm-exceptions',
		'-sMIN_WEBGL_VERSION=2',
		'-sMAX_WEBGL_VERSION=2',
		'-sALLOW_MEMORY_GROWTH=1',
		'-sINITIAL_MEMORY=64MB',
		'-sMAXIMUM_MEMORY=4GB',
		'-sSTACK_SIZE=8MB',
		'-sENVIRONMENT=web',
		'-sEXIT_RUNTIME=0',
		'-sEXPORTED_RUNTIME_METHODS=ENV',
		'--preload-file',
		'${stage}/assets@/assets',
		'--preload-file',
		'${stage}/shaders@/shaders',
	]
	if precompiled {
		link_args << ['--preload-file', '${stage}/cache@/tmp/cache']
	}
	link_args << [
		'-o',
		js,
	]
	if debug {
		link_args << ['-sASSERTIONS=2', '-g']
	}
	run(link_args)!
	page := os.read_file(os.join_path(root, 'tools', 'web', 'index.html'))!.replace('{{{ NAME }}}',
		name)
	os.write_file(os.join_path(out_dir, 'index.html'), page)!
	// The final directory: the four files only.
	dest := work
	for ext in ['js', 'wasm', 'data'] {
		os.mv(os.join_path(out_dir, '${name}.${ext}'), os.join_path(dest, '${name}.${ext}'))!
	}
	os.mv(os.join_path(out_dir, 'index.html'), os.join_path(dest, 'index.html'))!
	os.rmdir_all(out_dir) or {}
	os.rmdir_all(stage) or {}
	mut sizes := []string{}
	for ext in ['wasm', 'data'] {
		sizes << '${name}.${ext} ' + (os.exec(['du', '-h', os.join_path(dest, '${name}.${ext}')]).output.fields()[0] or {
			'?'
		})
	}
	println('platform: built ${dest.replace(root + '/', '')}/index.html (${sizes.join(', ')})')
	println('\nServe it with `volery serve ${os.quoted_path(dest)}`, then open the printed URL in a WebGL2 browser.')
}
