module main

import os

fn (c &Ctx) vcmd(args ...string) []string {
	return ['vvm', 'v', ...args]
}

fn (c &Ctx) require_target(target string) ! {
	if target == 'android' && c.host == 'windows' {
		return error('Android builds need macOS or Linux; the Windows SDK and NDK launchers are not supported yet')
	}
	if c.dry_run {
		return
	}
	if target == 'ios' && c.host != 'macos' {
		return error('iOS builds need macOS with Xcode')
	}
	if target in desktop_targets && c.host != target {
		return error('${target} builds need a ${target} host')
	}
}

fn dep_flags(target string, extra string) ![][]string {
	if target !in desktop_targets {
		if extra != '' {
			return error('--with is only for desktop dependencies')
		}
		return [['--${target}']]
	}
	mut out := [][]string{len: 1}
	if extra != '' {
		mut flags := []string{}
		for name in extra.split(',') {
			if name !in ['tracy', 'texcomp', 'basis', 'exr'] {
				return error('unknown dependency extra `${name}`')
			}
			flags << '--${name}'
		}
		out << flags
	}
	return out
}

fn cmd_deps(c &Ctx, o Opts) !int {
	if o.positional.len != 0 {
		return error('usage: volery deps [--target T] [--with tracy,texcomp,basis,exr]')
	}
	c.require_project_pin()!
	target := c.target(o)
	c.require_target(target)!
	if target in ['web', 'android'] {
		c.check(['git', '-C', c.engine, 'submodule', 'update', '--init', '--checkout', '--depth',
			'1', 'vendor/SDL'], RunOpts{ timeout: 300 })!
	}
	for flags in dep_flags(target, o.value('--with'))! {
		c.check([...c.vcmd('run', c.tool('deps.vsh')), ...flags], RunOpts{ timeout: setup_timeout })!
	}
	// These tables are V source, independent of the link target.
	return c.run(c.vcmd('run', c.tool('shaders.vsh')), RunOpts{ timeout: 300 })
}

struct Doctor {
mut:
	ok bool = true
}

fn (mut d Doctor) report(ok bool, item string, fix string) {
	if ok {
		println('OK      ${item}')
	} else {
		println('MISSING ${item}\n        ${fix}')
		d.ok = false
	}
}

fn (mut d Doctor) tool(name string, fix string) {
	d.report(have(name), name, fix)
}

fn android_sdk_dir() string {
	return os.getenv_opt('ANDROID_HOME') or { os.getenv('ANDROID_SDK_ROOT') }
}

fn android_tool(name string, dir string) string {
	sdk := android_sdk_dir()
	if sdk != '' {
		candidate := os.join_path(sdk, dir, if host_target() == 'windows' {
			'${name}.exe'
		} else {
			name
		})
		if os.is_file(candidate) {
			return candidate
		}
	}
	return name
}

fn cmd_doctor(c &Ctx, o Opts) !int {
	if o.positional.len != 0 {
		return error('usage: volery doctor [--target T] [--all]')
	}
	mut d := Doctor{}
	c.require_project_pin() or {
		d.report(false, 'project compiler pin', err.msg())
	}
	d.tool('git', 'Install Git and put it on PATH.')
	d.tool('vvm', 'Install vvm from https://github.com/struckchure/vvm.')
	pin_status, _ := c.capture(['vvm', 'which', '--strict'])
	d.report(pin_status == 0, 'pinned V and patches', 'Run `volery sync` in a game project, then `volery toolchain install`.')
	d.tool('cmake', 'Install CMake (see the engine README).')
	d.tool('python3', 'Install Python 3 and put it on PATH.')
	cc := if c.host == 'windows' { 'gcc' } else { 'cc' }
	d.tool(cc, 'Install the host C/C++ toolchain (see the engine README).')
	for target in if o.has('--all') { all_targets } else { [c.target(o)] } {
		println('\n${target}:')
		if target == 'android' && c.host == 'windows' {
			c.require_target(target) or { d.report(false, 'Android build host', err.msg()) }
			continue
		}
		slice := match target {
			'ios' {
				if o.has('--device') { 'ios' } else { 'ios-simulator' }
			}
			'android' { 'android-arm64' }
			else { target }
		}
		if target in desktop_targets || target == 'ios' {
			d.report(target == c.host || (target == 'ios' && c.host == 'macos'), 'build host',
				if target == 'ios' { 'Use macOS with Xcode.' } else { 'Use a ${target} host.' })
		}
		match target {
			'macos', 'ios' {
				sdk := if target == 'macos' {
					'macosx'
				} else if o.has('--device') {
					'iphoneos'
				} else {
					'iphonesimulator'
				}
				status, _ := capture(['xcrun', '--sdk', sdk, '--find', 'clang'])
				d.report(status == 0, '${sdk} SDK and Clang', 'Install and select Xcode (Command Line Tools suffice for macOS).')
				if slice == 'ios-simulator' {
					code, devices := capture(['xcrun', 'simctl', 'list', 'devices', 'available'])
					d.report(code == 0 && (devices.contains(' (Shutdown)')
						|| devices.contains(' (Booted)')), 'available iOS simulator',
						'Install an iOS runtime in Xcode and create a simulator.')
				}
			}
			'linux' {
				code, _ := capture(['pkg-config', '--exists', 'gl', 'egl'])
				d.report(code == 0, 'pkg-config and GL/EGL development libraries', 'Install the Linux development packages from the README.')
			}
			'android' {
				sdk := android_sdk_dir()
				d.report(sdk != '' && os.is_dir(sdk), 'Android SDK', 'Set ANDROID_HOME to the Android SDK.')
				d.report(sdk != '' && os.is_file(os.join_path(sdk, 'platforms', 'android-36', 'android.jar'))
					&& os.is_dir(os.join_path(sdk, 'build-tools', '36.0.0')), 'Android platform 36 and build-tools 36.0.0',
					'Install `platforms;android-36` and `build-tools;36.0.0` with sdkmanager.')
				ndk := os.getenv_opt('ANDROID_NDK_HOME') or { os.join_path(sdk, 'ndk', '29.0.14206865') }
				d.report(os.is_file(os.join_path(ndk, 'source.properties')), 'Android NDK', 'Install `ndk;29.0.14206865` or set ANDROID_NDK_HOME.')
				d.tool(android_tool('adb', 'platform-tools'), 'Install Android platform-tools.')
				emulator := android_tool('emulator', 'emulator')
				if have(emulator) {
					_, avds := capture([emulator, '-list-avds'])
					println('        Android virtual devices: ${if avds.trim_space() == '' {
						'none (create an arm64 AVD in Android Studio, or use a phone)'
					} else {
						avds.fields().join(', ')
					}}')
				}
				d.tool('javac', 'Install a JDK and put its bin directory on PATH.')
				d.tool('keytool', 'Install a JDK and put its bin directory on PATH.')
			}
			'web' {
				for tool in ['emcc', 'em++', 'emcmake'] {
					d.tool(tool, 'Install and activate emscripten.')
				}
				if chrome := chrome_path() {
					println('OK      Chrome/Chromium: ${chrome}')
				} else if o.has('--headless') {
					d.report(false, 'Chrome/Chromium', 'Install Chrome or set VOLERY_CHROME to its executable.')
				} else {
					println('        Optional: install Chrome or set VOLERY_CHROME for headless web tests.')
				}
			}
			else {}
		}
		if pin_status == 0 {
			code, output := c.capture(c.vcmd('run', c.tool('deps.vsh'), '--check', slice))
			if code != 0 {
				println(output.trim_space())
			}
			d.report(code == 0, 'SDL3 and native libraries', 'Run `volery deps --target ${target}`.')
		}
	}
	for relative in ['shaders/gen/variants.v', 'assets/shaders/gen/variants.v'] {
		d.report(os.is_file(os.join_path(c.engine, relative)), relative, 'Run `volery deps`.')
	}
	return if d.ok { 0 } else { 1 }
}
