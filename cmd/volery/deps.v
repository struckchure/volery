module main

import os
import time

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
	flags := dep_flags(target, o.value('--with'))!
	c.init_engine_sources()!
	if target !in desktop_targets && c.shader_tables_missing() && c.dependencies_missing(c.host, false)! {
		c.prepare_native(c.host, [])!
	}
	for group in flags {
		c.prepare_native(target, group)!
	}
	return c.run(c.vcmd('run', c.tool('shaders.vsh')), RunOpts{ timeout: 300 })
}

fn (c &Ctx) prepare_native(target string, flags []string) ! {
	if target in ['web', 'android'] {
		c.init_sdl_source()!
	}
	c.check([...c.vcmd('run', c.tool('deps.vsh')), ...flags], RunOpts{ timeout: setup_timeout })!
}

const shader_tables = ['shaders/gen/variants.v', 'assets/shaders/gen/variants.v']

fn dependency_slice(target string, device bool) string {
	return match target {
		'ios' {
			if device { 'ios' } else { 'ios-simulator' }
		}
		'android' { 'android-arm64' }
		else { target }
	}
}

// External sources use the shared engine's pinned compiler and prerequisites.
fn (c &Ctx) setup_context() Ctx {
	if c.kind == .external {
		return Ctx{.engine, c.engine, c.engine, c.host, c.dry_run}
	}
	return *c
}

fn (c &Ctx) prepare_for_build(o Opts, target string) ! {
	ctx := c.setup_context()
	pin := os.join_path(ctx.root, '.v-version')
	if ctx.kind == .project && !os.exists(pin) && !os.is_link(pin) {
		cmd_sync(ctx, Opts{})!
	}
	ctx.require_project_pin()!
	if ctx.dry_run {
		println('Would prepare missing toolchain, dependencies and shader tables for ${target}')
		return
	}
	if !have('vvm') {
		return error('install vvm (https://github.com/struckchure/vvm) to use Volery’s pinned compiler')
	}
	ctx.check(['vvm', 'install', '--strict'], RunOpts{ timeout: setup_timeout })!
	missing_tables := ctx.shader_tables_missing()
	mut targets := [target]
	if target !in desktop_targets && (missing_tables || o.has('--precompiled-shaders')) {
		targets.prepend(ctx.host)
	}
	mut missing := []string{}
	for t in targets {
		if ctx.dependencies_missing(t, o.has('--device'))! {
			missing << t
		}
	}
	ctx.init_engine_sources()!
	for t in missing {
		println('Preparing ${t} dependencies')
		for flags in dep_flags(t, '')! {
			ctx.prepare_native(t, flags)!
		}
	}
	if target == 'android' && target !in missing {
		ctx.init_sdl_source()!
	}
	if missing_tables {
		println('Generating shader tables')
		ctx.check(ctx.vcmd('run', ctx.tool('shaders.vsh')), RunOpts{ timeout: 300 })!
	}
}

fn (c &Ctx) dependencies_missing(target string, device bool) !bool {
	if c.dry_run {
		return true
	}
	slice := dependency_slice(target, device)
	// The check is a V script: run it only when what it reads has changed
	// since it last passed.
	state := c.dependency_state(slice)
	stamp := c.cache_path('dependencies-${slice}.ok')
	if (os.read_file(stamp) or { '' }) == state {
		return false
	}
	code, log := c.capture(c.vcmd('run', c.tool('deps.vsh'), '--check', slice))
	if code == 0 {
		write_cache_file(stamp, state)
		return false
	}
	if code == 1 && log.contains('deps: missing:') {
		return true
	}
	return error('could not check ${target} dependencies\n${log.trim_space()}')
}

fn (c &Ctx) shader_tables_missing() bool {
	return shader_tables.any(!os.is_file(os.join_path(c.engine, it)))
}

// Inspect initialized submodules before making changes. A broad `update`
// would also detach a checked-out submodule at a different commit.
fn missing_submodules(status string, skip_sdl bool) ![]string {
	mut missing := []string{}
	for line in status.split_into_lines() {
		if line.starts_with('+') || line.starts_with('U') {
			return error('engine submodule does not match its recorded revision: ${line}\nReview its local changes before updating the submodule.')
		}
		if line.starts_with('-') {
			path := line[1..].all_after(' ')
			if !skip_sdl || path != 'vendor/SDL' {
				missing << path
			}
		}
	}
	return missing
}

fn (c &Ctx) init_engine_sources() ! {
	if c.dry_run {
		println('Would initialize missing engine submodules')
		return
	}
	if !os.is_file(os.join_path(c.engine, '.gitmodules')) {
		return
	}
	if c.submodules_settled()! {
		return
	}
	// Newly initialized parents can reveal nested missing submodules.
	mut previous := []string{}
	for {
		code, output := c.capture(['git', '-C', c.engine, 'submodule', 'status', '--recursive'])
		if code != 0 {
			return error('could not check Volery’s git submodules:\n${output.trim_space()}')
		}
		missing := missing_submodules(output, true)!
		if missing.len == 0 {
			return
		}
		if missing == previous {
			return error('could not initialize engine submodules: ${missing.join(', ')}')
		}
		previous = missing.clone()
		for path in missing {
			full := os.join_path(c.engine, path)
			mut owner := os.dir(full)
			for owner != c.engine && !os.exists(os.join_path(owner, '.git')) {
				parent := os.dir(owner)
				if parent == owner || parent == '' {
					return error('could not find the repository owning ${path}')
				}
				owner = parent
			}
			// Bound each checkout, not the sum of all downloads. A shallow
			// update fetches the recorded commit without cloning the history.
			println('Preparing engine submodule ${path}')
			c.check(['git', '-C', owner, 'submodule', 'update', '--init', '--checkout', '--depth',
				'1', '--', full[owner.len + 1..]],
				RunOpts{ timeout: 600 })!
		}
	}
}

fn (c &Ctx) init_sdl_source() ! {
	if !c.dry_run {
		code, output := c.capture(['git', '-C', c.engine, 'submodule', 'status', '--', 'vendor/SDL'])
		if code != 0 {
			return error('could not check vendor/SDL:\n${output.trim_space()}')
		}
		if missing_submodules(output, false)!.len == 0 {
			return
		}
	}
	c.check(['git', '-C', c.engine, 'submodule', 'update', '--init', '--checkout', '--depth', '1',
		'--', 'vendor/SDL'], RunOpts{ timeout: 300 })!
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

// vvm status reports the compiler path without installing or updating V.
fn ready_compiler(status string) ?string {
	prefix := 'state    up to date: '
	for line in status.split_into_lines() {
		if line.starts_with('edits    ') {
			return none
		}
	}
	for line in status.split_into_lines() {
		if line.starts_with(prefix) {
			path := line[prefix.len..].trim_space()
			if os.is_file(path) {
				return path
			}
		}
	}
	return none
}

fn cmd_doctor(c &Ctx, o Opts) !int {
	if o.positional.len != 0 {
		return error('usage: volery doctor [--target T] [--all]')
	}
	if c.dry_run {
		println('Would check system tools, the pinned V and dependencies for ${if o.has('--all') {
			'all targets'
		} else {
			c.target(o)
		}}')
		return 0
	}
	mut d := Doctor{}
	c.require_project_pin() or {
		d.report(false, 'project compiler pin', err.msg())
	}
	d.tool('git', 'Install Git and put it on PATH.')
	d.tool('vvm', 'Install vvm from https://github.com/struckchure/vvm.')
	pin_status, toolchain_status := c.capture(['vvm', 'status'])
	compiler := if pin_status == 0 {
		ready_compiler(toolchain_status) or { '' }
	} else {
		''
	}
	d.report(compiler != '', 'pinned V and patches', 'Check `volery toolchain status`. Run `volery sync` if the project pin is stale, then `volery toolchain install`.')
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
		slice := dependency_slice(target, o.has('--device'))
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
		if compiler != '' {
			code, output := capture_in([compiler, 'run', c.tool('deps.vsh'), '--check', slice],
				25 * time.second, c.root, c.compiler_env({}))
			if code != 0 {
				println(output.trim_space())
			}
			d.report(code == 0, 'SDL3 and native libraries', 'Run `volery deps --target ${target}`.')
		}
	}
	for relative in shader_tables {
		d.report(os.is_file(os.join_path(c.engine, relative)), relative, 'Run `volery deps`.')
	}
	return if d.ok { 0 } else { 1 }
}
