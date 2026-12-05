#!/usr/bin/env -S v run

// platform.vsh builds a program for a platform the V compiler does not
// link for itself. iOS for now (Phase 12, docs/phases/phase-12-platform-breadth.md
// §3.4): an arm64 `.app` for the iOS Simulator, or with `--device` for an
// iPhone or iPad. It only builds; installing and running are printed at the
// end.
//
//   v run tools/deps.vsh --ios                            # once: the iOS libraries
//   v run tools/platform.vsh ios examples/input/touch_input.v
//   v run tools/platform.vsh ios examples/3d/3d_scene.v --device
//   --debug                 # -O0 -g instead of -O2
//   --bundle-id <id>        # instead of org.volery.examples.<name>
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
import os

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const vendor_bin = os.join_path(root, 'vendor', 'bin')
const sdl3_version = '3.4.20' // tools/deps.vsh, internal/sdl3/sdl3.c.v
const ios_min_version = '15.0' // tools/deps.vsh

struct IosTarget {
	name     string // vendor/bin directory: ios, ios-simulator
	sdk      string // xcrun -sdk
	min      string // deployment target flag
	platform string // CFBundleSupportedPlatforms
}

const ios_device = IosTarget{'ios', 'iphoneos', '-miphoneos-version-min=${ios_min_version}', 'iPhoneOS'}
const ios_simulator = IosTarget{'ios-simulator', 'iphonesimulator', '-mios-simulator-version-min=${ios_min_version}', 'iPhoneSimulator'}

fn (t IosTarget) cc() []string {
	return ['xcrun', '-sdk', t.sdk, 'clang', '-arch', 'arm64', t.min]
}

fn run(args []string) ! {
	res := os.exec(args)
	if res.exit_code != 0 {
		return error('${args.join(' ')} failed:\n${res.output}')
	}
}

fn usage() {
	eprintln('usage: v run tools/platform.vsh ios <program.v> [--device] [--debug] [--bundle-id <id>]')
	exit(2)
}

fn main() {
	args := os.args[1..]
	if args.len < 2 || args[0] != 'ios' {
		usage()
	}
	mut bundle_id := ''
	i := args.index('--bundle-id')
	if i >= 0 {
		if i + 1 >= args.len {
			usage()
		}
		bundle_id = args[i + 1]
	}
	build_ios(os.real_path(args[1]), '--device' in args, '--debug' in args, bundle_id) or {
		eprintln('platform: ${err}')
		exit(1)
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

fn build_ios(program string, device bool, debug bool, bundle_id_arg string) ! {
	$if !macos {
		return error('iOS builds need macOS with Xcode')
	}
	if !os.is_file(program) {
		return error('no such program: ${program}')
	}
	t := if device { ios_device } else { ios_simulator }
	name := os.file_name(program).all_before_last('.v')
	exe := app_name(name)
	bundle_id := if bundle_id_arg != '' {
		bundle_id_arg
	} else {
		'org.volery.examples.${name.replace('_', '-')}'
	}
	sdl_dir := os.join_path(vendor_bin, 'sdl3', sdl3_version, t.name)
	if !os.exists(os.join_path(sdl_dir, 'SDL3.framework')) {
		return error('${sdl_dir} is missing; run `v run tools/deps.vsh --ios`')
	}
	work := os.join_path(root, 'build', 'ios', if device { '${name}-device' } else { name })
	os.mkdir_all(os.join_path(work, 'obj'))!
	c_file := os.join_path(work, 'app.c')
	flags_file := os.join_path(work, 'flags.txt')
	os.rm(c_file) or {}
	os.rm(flags_file) or {}

	// 1. V: the C file and its flags.
	println('platform: v -os ios ${program.replace(root + '/', '')}')
	os.chdir(root)!
	v := os.getenv_opt('VEXE') or { 'v' }
	res := os.exec([v, '-os', 'ios', '-dump-c-flags', flags_file, '-o', c_file, program])
	if !os.exists(c_file) || !os.exists(flags_file) {
		return error('V did not write the C output:\n${res.output}')
	}
	if res.exit_code != 0 && !res.output.contains('failed to build C object') {
		return error('V failed:\n${res.output}')
	}
	vroot := vroot_of(v)!

	// 2. The flags, for the target.
	mut f := target_flags(os.read_lines(flags_file)!, t)!
	f.compile << ['-I', os.join_path(vroot, 'thirdparty', 'libgc', 'include'), '-I',
		os.join_path(root, 'tools', 'ios', 'include')]

	// 3. The entry point.
	mut csrc := os.read_file(c_file)!
	main_sig := 'int main(int argc, char** argv) {'
	if csrc.count(main_sig) != 1 {
		return error('expected one `${main_sig}` in ${c_file}')
	}
	csrc = csrc.replace(main_sig, 'int volery_app_main(int argc, char** argv) {')
	os.write_file(c_file, csrc)!
	unsafe { csrc.free() }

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
		a << f.compile.filter(it != '-fobjc-arc')
		if src.ends_with('.m') {
			a << ['-x', 'objective-c']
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
	for dir in ['assets', 'shaders'] {
		run(['rsync', '-a', '--exclude', 'gen/', '--exclude', '.DS_Store',
			os.join_path(root, dir) + '/', os.join_path(bundle, dir) + '/'])!
	}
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
fn target_flags(lines []string, t IosTarget) !Flags {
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
fn target_lib(path string, t IosTarget) !string {
	parts := path[vendor_bin.len + 1..].split('/')
	if parts.len < 3 {
		return error('unexpected library path ${path}')
	}
	mapped := os.join_path(vendor_bin, parts[0], parts[1], t.name, parts[2..].join('/'))
	if !os.exists(mapped) {
		return error('${mapped} is missing; run `v run tools/deps.vsh --ios`')
	}
	return mapped
}

fn info_plist(exe string, bundle_id string, t IosTarget) string {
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
		<string>UIInterfaceOrientationPortrait</string>
		<string>UIInterfaceOrientationLandscapeLeft</string>
		<string>UIInterfaceOrientationLandscapeRight</string>
	</array>
	<key>UISupportedInterfaceOrientations~ipad</key>
	<array>
		<string>UIInterfaceOrientationPortrait</string>
		<string>UIInterfaceOrientationPortraitUpsideDown</string>
		<string>UIInterfaceOrientationLandscapeLeft</string>
		<string>UIInterfaceOrientationLandscapeRight</string>
	</array>
</dict>
</plist>
'
}

// sign signs the bundle: ad hoc for the simulator; for a device with
// VOLERY_IOS_SIGN_IDENTITY (and VOLERY_IOS_PROFILE's entitlements, a
// wildcard app id narrowed to `bundle_id`, as Xcode does), else not at
// all. Returns whether the bundle is signed.
fn sign(bundle string, framework string, bundle_id string, t IosTarget, work string) !bool {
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
