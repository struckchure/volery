module main

import os

const template_main = $embed_file('template/main.v')
const template_scene = $embed_file('template/scene.v')
const template_player = $embed_file('template/player.v')
const template_follow_camera = $embed_file('template/follow_camera.v')
const project_readme = $embed_file('template/README.md')
const setup_timeout = 1800

fn write_starter_sources(root string) ! {
	src := os.join_path(root, 'src')
	os.mkdir(src)!
	os.write_file(os.join_path(src, 'main.v'), template_main.to_string())!
	os.write_file(os.join_path(src, 'scene.v'), template_scene.to_string())!
	os.write_file(os.join_path(src, 'player.v'), template_player.to_string())!
	os.write_file(os.join_path(src, 'follow_camera.v'), template_follow_camera.to_string())!
}

fn engine_ref(source string, requested string, release_commit string) string {
	if requested != '' || source != '' {
		return requested
	}
	return release_commit
}

// vvm applies explicit patches before the files in the engine's .v-patches.
// Preserve that order, rebasing only the explicit patch paths.
fn project_pin(engine string) !string {
	pin := os.read_file(os.join_path(engine, '.v-version'))!
	mut lines := ['# Generated from volery/.v-version and volery/.v-patches by volery sync.']
	for line in pin.split_into_lines() {
		words := line.trim_space().fields()
		if words.len == 0 || words[0].starts_with('#') {
			continue
		}
		if words[0] == 'patch' && words.len >= 2 && !os.is_abs_path(words[1]) {
			lines << 'patch volery/${line.trim_space().all_after('patch').trim_space()}'
		} else {
			lines << line
		}
	}
	dir := os.join_path(engine, '.v-patches')
	if os.is_dir(dir) {
		mut patches := os.ls(dir)!
		patches.sort()
		for patch in patches {
			if patch.ends_with('.patch') && os.is_file(os.join_path(dir, patch)) {
				lines << 'patch volery/.v-patches/${patch}'
			}
		}
	}
	return lines.join('\n') + '\n'
}

fn pin_lines(content string) []string {
	return content.split_into_lines().map(it.trim_space()).filter(it != '' && !it.starts_with('#'))
}

// Do not silently build with the previous compiler after the engine moves.
// Compare directives, not comments, so the hand-written bootstrap works too.
fn (c &Ctx) require_project_pin() ! {
	if c.kind != .project || c.dry_run {
		return
	}
	actual := os.read_file(os.join_path(c.root, '.v-version')) or {
		return error('project .v-version is missing; run `volery sync`')
	}
	if pin_lines(actual) != pin_lines(project_pin(c.engine)!) {
		return error('project .v-version does not match the vendored engine; run `volery sync`')
	}
}

fn cmd_sync(c &Ctx, o Opts) !int {
	if c.kind != .project || o.positional.len != 0 {
		return error('use `volery sync` in a game project')
	}
	pin := project_pin(c.engine)!
	path := os.join_path(c.root, '.v-version')
	if (os.read_file(path) or { '' }) == pin {
		println('.v-version is up to date')
	} else if c.dry_run {
		println('Would write ${path}:\n${pin}')
	} else {
		os.write_file(path, pin)!
		println('Updated .v-version; run `volery toolchain install` to apply any toolchain changes.')
	}
	return 0
}

fn cmd_toolchain(c &Ctx, o Opts) !int {
	sub := o.positional[0] or { 'status' }
	if o.positional.len > 1 || sub !in ['status', 'install'] {
		return error('usage: volery toolchain [status|install]')
	}
	if !c.dry_run && !os.is_file(os.join_path(c.root, '.v-version')) {
		return error('project .v-version is missing; run `volery sync`')
	}
	if sub == 'install' {
		c.require_project_pin()!
		mut args := ['vvm', 'install', '--strict']
		if o.has('--force') {
			args << '--force'
		}
		return c.run(args, RunOpts{ timeout: setup_timeout })
	}
	c.check(['vvm', 'status'], RunOpts{ quiet: true, timeout: 15 })!
	return c.run(['vvm', 'which', '--strict'], RunOpts{ quiet: true, timeout: 15 })
}

fn cmd_new(o Opts) !int {
	if o.positional.len != 1 {
		return error('usage: volery new <dir> [--volery <url|path>] [--ref <ref>] [--clone] [--no-setup]')
	}
	root := os.abs_path(o.positional[0])
	if os.exists(root) {
		if !os.is_dir(root) || (os.ls(root)!).len != 0 {
			return error('${root} already exists and is not empty; choose a new or empty directory')
		}
	}
	engine := os.join_path(root, 'volery')
	ctx := Ctx{.project, root, engine, host_target(), o.dry_run}
	mut source := o.value('--volery')
	local := source != '' && os.is_dir(source)
	if local {
		source = os.real_path(source)
	}
	if source == '' {
		source = default_engine_url
	}
	if !o.dry_run {
		os.mkdir_all(root)!
	}
	println('Creating ${root}')
	ctx.check(['git', 'init', '-q'], RunOpts{ timeout: 15 })!
	if o.dry_run {
		println('Would write starter sources in src/, .gitignore and README.md')
	} else {
		write_starter_sources(root)!
		os.write_file(os.join_path(root, 'README.md'), project_readme.to_string())!
		os.write_file(os.join_path(root, '.gitignore'), '/build/\n/src.exe\n/screenshot-*.png\n' +
			if o.has('--clone') { '/volery/\n' } else { '' })!
		println('Wrote starter sources in src/')
	}
	if o.has('--clone') {
		ctx.check(['git', 'clone', '--', source, 'volery'], RunOpts{ timeout: 300 })!
	} else {
		// Only enable the file transport for a user-specified local checkout.
		mut add := ['git']
		if local {
			add << ['-c', 'protocol.file.allow=always']
		}
		add << ['submodule', 'add', '--', source, 'volery']
		ctx.check(add, RunOpts{ timeout: 300 })!
	}
	ref := engine_ref(o.value('--volery'), o.value('--ref'), release_commit)
	if ref != '' {
		ctx.check(['git', '-C', 'volery', 'rev-parse', '--verify', '--end-of-options',
			'${ref}^{commit}'],
			RunOpts{ timeout: 15 })!
		if ref.starts_with('-') {
			return error('--ref must not start with `-`')
		}
		ctx.check(['git', '-C', 'volery', 'checkout', '--detach', ref], RunOpts{ timeout: 30 })!
		if !o.has('--clone') {
			ctx.check(['git', 'add', '--', 'volery'], RunOpts{ timeout: 30 })!
		}
	}
	if o.dry_run {
		println('Would write the vendored V pin and patches in .v-version')
	} else {
		cmd_sync(ctx, Opts{})!
	}
	ctx.check(['git', '-C', 'volery', 'submodule', 'update', '--init', '--recursive'],
		RunOpts{ timeout: 600 }) or {
		return error('${err}; starter files are in ${root}. Retry with `git -C volery submodule update --init --recursive` from the game directory.')
	}
	if !o.has('--no-setup') {
		if !o.dry_run && !have('vvm') {
			return error('the starter is ready in ${root}; install vvm (https://github.com/struckchure/vvm), then run `volery toolchain install` and `volery deps` there')
		}
		code := cmd_toolchain(ctx, Opts{ positional: ['install'] })!
		if code != 0 {
			return code
		}
		code_deps := cmd_deps(ctx, Opts{})!
		if code_deps != 0 {
			return code_deps
		}
	}
	println('Next: cd ${shell_quote(root)}, then v run src (see README.md).')
	return 0
}

fn cmd_install(o Opts) !int {
	if o.positional.len != 0 {
		return error('usage: volery install [--prefix <bin-dir>]')
	}
	ctx := detect_context(os.getwd(), o.dry_run)!
	prefix := o.value('--prefix')
	dir := if prefix == '' {
		os.join_path(os.home_dir(), '.local', 'bin')
	} else {
		os.abs_path(prefix)
	}
	exe := os.join_path(dir, if ctx.host == 'windows' { 'volery.exe' } else { 'volery' })
	if !o.dry_run {
		os.mkdir_all(dir)!
	}
	cmd_dir := ctx.rel(os.join_path(ctx.engine, 'cmd', 'volery'))
	mut args := ctx.vcmd()
	if ctx.host == 'windows' {
		args << ['-cc', 'gcc']
	}
	args << ['-prod', '-o', exe, cmd_dir]
	ctx.check(args, RunOpts{ timeout: 300 })!
	println('Add ${dir} to PATH if it is not already there.')
	return 0
}
