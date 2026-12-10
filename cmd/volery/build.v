module main

import os
import json2
import crypto.sha256

fn program_arg(o Opts) !string {
	if o.positional.len > 1 {
		return error('expected at most one program; put application arguments after `--`')
	}
	return o.positional[0] or { '' }
}

fn output_dir(c &Ctx, target string, p Program) string {
	// Key by the source, not just the stem. Use a project-relative identity
	// where possible so moving a checkout doesn't change its artifact paths.
	source := c.rel(p.path).replace(os.path_separator, '/')
	identity := sha256.hexhash(source)[..16]
	return os.join_path(c.root, 'build', target, '${p.name}-${identity}')
}

fn artifact_dir(c &Ctx, target string, p Program, o Opts) string {
	mut dir := output_dir(c, target, p)
	if target == 'ios' && o.has('--device') {
		dir += '-device'
	}
	if o.release {
		dir += '-release'
	} else if o.debug {
		dir += '-debug'
	}
	if o.gl && target in desktop_targets {
		dir += '-gl'
	}
	return dir
}

fn desktop_command(c &Ctx, o Opts, p Program, target string, exe string) []string {
	mut args := c.vcmd()
	if target == 'windows' {
		args << ['-cc', 'gcc']
	}
	if o.release {
		args << '-prod'
	}
	if o.debug {
		args << '-g'
	}
	if o.gl {
		args << ['-d', 'volery_gl']
	}
	if c.kind == .external {
		// vvm runs in the engine checkout; the files belong to the caller.
		args << ['-o', exe, p.path]
	} else {
		args << ['-o', c.rel(exe), c.rel(p.path)]
	}
	return args
}

fn (c &Ctx) can_reuse_build(o Opts, target string) bool {
	return c.kind == .project && target == 'macos' && !c.dry_run && !o.release && !o.debug
		&& !o.has('--nocache') && !o.has('--no-build')
}

fn cmd_build(c &Ctx, o Opts, launch bool) !int {
	target := c.target(o)
	c.require_target(target)!
	validate_build_flags(o, target, launch)!
	p := resolve_program(c, program_arg(o)!)!
	if target !in desktop_targets && c.kind == .external {
		return error('loose source files currently build for desktop only; use a project created with `volery new` for ${target}')
	}
	dir := artifact_dir(c, target, p, o)
	exe := os.join_path(dir, p.name + if target == 'windows' { '.exe' } else { '' })
	env := o.env_map()
	reuse := c.can_reuse_build(o, target)
	// The inputs found here are also the ones that the build starts from:
	// build_with_receipt checks them again after the build.
	mut inputs := ReuseInputs{}
	if reuse {
		if found := c.reuse_inputs(o, p, false) {
			inputs = found
		}
		if inputs.key != '' {
			mut cache := load_digest_cache(c.cache_path('digests.txt'))
			matches := receipt_matches_cached('${exe}.receipt.json', inputs.key, exe, mut
				cache)
			cache.save()
			if matches {
				println('Up to date: ${c.rel(exe)}')
				if launch {
					return c.run([exe, ...o.prog_args], RunOpts{ env: env, timeout: o.timeout })
				}
				return 0
			}
		}
	}
	if !o.has('--no-build') {
		if o.has('--no-setup') {
			c.require_project_pin()!
		} else {
			c.prepare_for_build(o, target) or {
				return error('${err}\nRun `volery doctor --target ${target}` to check your setup.')
			}
		}
	}
	if target !in desktop_targets {
		return build_platform(c, o, p, target, launch)
	}
	if o.has('--no-build') {
		return c.run([exe, ...o.prog_args], RunOpts{ env: env, timeout: o.timeout })
	}
	if !c.dry_run {
		os.mkdir_all(dir)!
	}
	if reuse && inputs.key == '' && !inputs.pending {
		inputs = c.reuse_inputs(o, p, false) or {
			println('Reuse unavailable: ${err.msg()}; building normally')
			ReuseInputs{}
		}
	}
	code := if inputs.key != '' || inputs.pending {
		c.build_with_receipt(o, p, exe, inputs)!
	} else {
		c.run(desktop_command(c, o, p, target, exe), RunOpts{
			dir:     if c.kind == .external { c.engine } else { c.root }
			timeout: setup_timeout
		})!
	}
	if code != 0 {
		return code
	}
	if target == 'windows' {
		if c.dry_run {
			println('Would copy vendored SDL3.dll to ${c.rel(dir)} (if dependencies are installed)')
		} else {
			compiler := if c.kind == .external {
				Ctx{.engine, c.engine, c.engine, c.host, false}
			} else {
				*c
			}
			status, output := compiler.capture(compiler.vcmd('run', compiler.tool('deps.vsh'),
				'--sdl3-bin-dir'))
			if status != 0 {
				return error('could not locate SDL3.dll:\n${output}')
			}
			dll := os.join_path(output.trim_space(), 'SDL3.dll')
			if os.is_file(dll) {
				os.cp(dll, os.join_path(dir, 'SDL3.dll'))!
			}
		}
	}
	if launch {
		return c.run([exe, ...o.prog_args], RunOpts{ env: env, timeout: o.timeout })
	}
	if !c.dry_run {
		println('Built ${c.rel(exe)}')
	}
	return 0
}

fn validate_build_flags(o Opts, target string, launch bool) ! {
	if o.has('--nocache') && o.has('--no-build') {
		return error('--nocache and --no-build cannot be combined')
	}
	if o.gl && target !in desktop_targets {
		return error('--gl is a desktop option')
	}
	if o.prog_args.len != 0 && (!launch || target !in desktop_targets) {
		return error('arguments after `--` require a desktop run')
	}
	if o.timeout > 0 && !launch {
		return error('--timeout is for run or serve; builds have a separate watchdog')
	}
	if o.has('--no-build') && !launch {
		return error('--no-build requires run')
	}
	for t, flags in {
		'web':     ['--precompiled-shaders', '--shader-keys', '--shader-keys-only', '--closure-pool',
			'--headless', '--port', '--open', '--no-open']
		'ios':     ['--device', '--udid', '--simulator', '--bundle-id']
		'android': ['--serial', '--package']
	} {
		for flag in flags {
			if (o.has(flag) || flag in o.values) && t != target {
				return error('${flag} requires --target ${t}')
			}
		}
	}
	if '--shader-keys' in o.values && !o.has('--precompiled-shaders') {
		return error('--shader-keys requires --precompiled-shaders')
	}
	if o.has('--shader-keys-only') && (!o.has('--precompiled-shaders') || o.value('--shader-keys') == '') {
		return error('--shader-keys-only requires --precompiled-shaders and --shader-keys <file>')
	}
	if o.has('--no-build') {
		for flag in ['--package', '--bundle-id', '--precompiled-shaders', '--shader-keys',
			'--closure-pool', '--landscape'] {
			if o.has(flag) || flag in o.values {
				return error('${flag} cannot change an existing build; remove --no-build')
			}
		}
	}
	if target == 'ios' && o.has('--device') && launch && o.value('--udid') == '' {
		return error('pass --udid <id> for a physical device (`xcrun devicectl list devices`)')
	}
	if o.has('--device') && '--simulator' in o.values {
		return error('choose either --device or --simulator')
	}
	if o.has('--landscape') && target !in ['ios', 'android'] {
		return error('--landscape requires --target ios or android')
	}
}

struct Artifact {
	path   string
	id     string
	signed bool
}

fn platform_command(c &Ctx, o Opts, p Program, target string, dir string) []string {
	mut args := c.vcmd('run', c.tool('platform.vsh'), target, c.rel(p.path), '--out', c.rel(dir),
		'--name', p.name)
	if c.kind == .project {
		args << '--project'
	}
	if o.debug {
		args << '--debug'
	}
	for flag in ['--device', '--precompiled-shaders', '--landscape', '--shader-keys-only'] {
		if o.has(flag) {
			args << flag
		}
	}
	for flag in ['--closure-pool', '--shader-keys', '--bundle-id', '--package'] {
		if value := o.values[flag] {
			args << [flag, if flag == '--shader-keys' { os.abs_path(value) } else { value }]
		}
	}
	return args
}

fn build_platform(c &Ctx, o Opts, p Program, target string, launch bool) !int {
	dir := artifact_dir(c, target, p, o)
	if !o.has('--no-build') {
		code := c.run(platform_command(c, o, p, target, dir), RunOpts{
			env:     if o.has('--precompiled-shaders') && !o.has('--shader-keys-only') {
				o.env_map()
			} else {
				map[string]string{}
			}
			timeout: setup_timeout
		})!
		if code != 0 {
			return code
		}
	}
	if c.dry_run {
		if !launch {
			return 0
		}
		return launch_platform(c, o, target, dir, Artifact{
			path: '<artifact>'
			id:   '<application-id>'
		})
	}
	result := read_artifact(dir)!
	if launch {
		return launch_platform(c, o, target, dir, result)
	}
	println('Built ${c.rel(os.join_path(dir, result.path))}')
	return 0
}

fn launch_platform(c &Ctx, o Opts, target string, dir string, result Artifact) !int {
	return match target {
		'web' { serve_web(dir, o, true, c.dry_run) }
		'ios' { run_ios(c, o, dir, result) }
		'android' { run_android(c, o, dir, result) }
		else { error('unknown launch target ${target}') }
	}
}

fn read_artifact(dir string) !Artifact {
	manifest := os.join_path(dir, 'volery-artifact.json')
	result := json2.decode[Artifact](os.read_file(manifest)!)!
	if result.path in ['', '.', '..'] || os.file_name(result.path) != result.path
		|| !os.exists(os.join_path(dir, result.path)) {
		return error('invalid platform artifact in ${manifest}')
	}
	return result
}

fn cmd_clean(c &Ctx, o Opts) !int {
	target := c.target(o)
	arg := program_arg(o)!
	base := os.join_path(c.root, 'build')
	dir := os.join_path(base, target)
	if os.is_link(base) || os.is_link(dir) {
		return error('refusing to clean through a symlink')
	}
	mut paths := []string{}
	if arg != '' {
		p := resolve_program(c, arg)!
		for device in if target == 'ios' { [false, true] } else { [false] } {
			for gl in if target in desktop_targets { [false, true] } else { [false] } {
				for profile in ['', 'debug', 'release'] {
					paths << artifact_dir(c, target, p, Opts{
						switches: if device { ['--device'] } else { []string{} }
						gl:       gl
						debug:    profile == 'debug'
						release:  profile == 'release'
					})
				}
			}
		}
	} else if os.is_dir(dir) {
		// Outside a project the working directory is only assumed to hold a
		// game. Another tool's build directory must not be emptied.
		if c.kind == .external && !os.ls(c.root)!.any(os.file_ext(it) == '.v') {
			return error('no V sources in ${c.root}; pass the program to clean')
		}
		for entry in os.ls(dir)! {
			paths << os.join_path(dir, entry)
		}
	}
	for path in paths {
		if os.dir(path) != dir {
			return error('refusing to clean outside ${dir}: ${path}')
		}
		if target == 'android' && os.file_name(path).to_lower() == 'debug.keystore' {
			continue
		}
		if c.dry_run {
			println('Would remove ${c.rel(path)}')
		} else if os.is_link(path) || os.is_file(path) {
			os.rm(path)!
		} else if os.is_dir(path) {
			os.rmdir_all(path)!
		}
	}
	return 0
}
