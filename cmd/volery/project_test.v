module main

import os
import rand

fn test_vendored_pin_and_context() ! {
	root := os.join_path(os.temp_dir(), 'volery-project-${rand.uuid_v4()}')
	os.mkdir(root)!
	defer {
		os.rmdir_all(root) or {}
	}
	engine := os.join_path(root, 'volery')
	os.mkdir_all(os.join_path(engine, 'tools'))!
	os.mkdir_all(os.join_path(engine, 'pkg'))!
	os.mkdir_all(os.join_path(engine, '.v-patches'))!
	os.write_file(os.join_path(engine, 'tools', 'platform.vsh'), '')!
	os.write_file(os.join_path(engine, '.v-version'), '49692e6\nvc linux abc\npatch fixes/a.patch\n')!
	os.write_file(os.join_path(engine, '.v-patches', '20.patch'), '')!
	os.write_file(os.join_path(engine, '.v-patches', '10.patch'), '')!
	standalone := context_at(engine, false) or { return error('no engine checkout') }
	assert standalone.kind == .engine
	os.mkdir(os.join_path(root, 'src'))!
	os.write_file(os.join_path(root, 'src', 'main.v'), '')!
	ctx := context_at(os.join_path(engine, 'tools'), false) or { return error('no project') }
	assert ctx.kind == .project
	assert ctx.root == os.real_path(root)
	assert resolve_program(ctx, '')!.path == os.join_path(ctx.root, 'src')
	pin := project_pin(engine)!
	assert pin.split_into_lines()[1..] == ['49692e6', 'vc linux abc', 'patch volery/fixes/a.patch',
		'patch volery/.v-patches/10.patch', 'patch volery/.v-patches/20.patch']
}

fn test_args_keep_literal_env_and_program_args() ! {
	o := parse_args(['run', 'fps', '--target=web', '--env', 'TOKEN=a=b', '--', '--release'])!
	assert o.target == 'web'
	assert o.env_map()['TOKEN'] == 'a=b'
	assert !o.release
	assert o.prog_args == ['--release']
}

fn test_default_engine_ref_pins_only_the_release_source() {
	assert engine_ref('', '', '123abc') == '123abc'
	assert engine_ref('', '456def', '123abc') == '456def'
	assert engine_ref('/path/to/fork', '', '123abc') == ''
	assert engine_ref('/path/to/fork', '456def', '123abc') == '456def'
	assert engine_ref('', '', '') == ''
}

fn test_write_starter_sources() ! {
	root := os.join_path(os.temp_dir(), 'volery-starter-${rand.uuid_v4()}')
	os.mkdir(root)!
	defer {
		os.rmdir_all(root) or {}
	}
	write_starter_sources(root)!
	src := os.join_path(root, 'src')
	mut sources := os.ls(src)!
	sources.sort()
	assert sources == ['follow_camera.v', 'main.v', 'player.v', 'scene.v']
	assert os.read_file(os.join_path(src, 'main.v'))!.contains('fn main()')
	assert os.read_file(os.join_path(src, 'scene.v'))!.contains('struct SpawnScene')
	assert os.read_file(os.join_path(src, 'player.v'))!.contains('struct Move')
	assert os.read_file(os.join_path(src, 'follow_camera.v'))!.contains('struct Follow')
}

fn test_find_engine_in_vmodules() ! {
	root := os.join_path(os.temp_dir(), 'volery-vmodules-${rand.uuid_v4()}')
	defer {
		if os.is_dir(root) {
			os.rmdir_all(root) or {}
		}
	}
	engine := os.join_path(root, 'volery')
	os.mkdir_all(os.join_path(engine, 'tools'))!
	os.mkdir_all(os.join_path(engine, 'pkg'))!
	os.write_file(os.join_path(engine, '.v-version'), '')!
	os.write_file(os.join_path(engine, 'tools', 'platform.vsh'), '')!
	found := installed_engine([os.join_path(root, 'missing'), root]) or {
		return error('engine not found in VMODULES')
	}
	assert found == os.real_path(engine)
}

fn test_vendored_main_file_selects_both_starter_sources() ! {
	root := os.join_path(os.temp_dir(), 'volery-entry-${rand.uuid_v4()}')
	os.mkdir(root)!
	defer {
		os.rmdir_all(root) or {}
	}
	write_starter_sources(root)!
	resolved := os.real_path(root)
	c := Ctx{.project, resolved, os.join_path(resolved, 'volery'), host_target(), false}
	program := resolve_program(c, os.join_path(resolved, 'src', 'main.v'))!
	assert program.path == os.join_path(resolved, 'src')
}

fn test_build_setup_preview_does_not_write_project_pin() ! {
	root := os.join_path(os.temp_dir(), 'volery-setup-${rand.uuid_v4()}')
	engine := os.join_path(root, 'volery')
	os.mkdir_all(engine)!
	defer {
		os.rmdir_all(root) or {}
	}
	os.write_file(os.join_path(engine, '.v-version'), '49692e6\n')!
	ctx := Ctx{.project, root, engine, host_target(), true}
	ctx.prepare_for_build(Opts{}, ctx.host)!
	assert !os.exists(os.join_path(root, '.v-version'))
	assert ctx.shader_tables_missing()
}

fn test_setup_uses_shared_engine_pin_and_target_slice() {
	// Native separators, as real contexts have: `rel` compares path prefixes.
	base := os.temp_dir()
	ctx := Ctx{.external, os.join_path(base, 'game'), os.join_path(base, 'engine', 'volery'), 'macos', false}
	setup := ctx.setup_context()
	assert setup.root == ctx.engine
	assert setup.tool('deps.vsh') == os.join_path('tools', 'deps.vsh')
	assert dependency_slice('ios', false) == 'ios-simulator'
	assert dependency_slice('ios', true) == 'ios'
	assert dependency_slice('android', false) == 'android-arm64'
}

fn test_submodule_init_selects_only_missing_paths() ! {
	ref := 'a'.repeat(40)
	status := ' ${ref} vendor/ready (heads/main)\n-${ref} vendor/SDL\n-${ref} vendor/missing'
	assert missing_submodules(status, true)! == ['vendor/missing']
	assert missing_submodules(status, false)! == ['vendor/SDL', 'vendor/missing']
	if _ := missing_submodules(status + '\n+${ref} vendor/local (heads/work)', true) {
		return error('accepted a mismatched submodule')
	}
}

fn test_doctor_reads_but_does_not_install_compiler() ! {
	exe := os.executable()
	assert ready_compiler('state    up to date: ${exe}')? == exe
	assert ready_compiler('edits    unsaved changes\nstate    up to date: ${exe}') == none
	assert ready_compiler('state    V is not installed yet; `vvm install` builds it') == none
}

fn test_compiler_env_prioritizes_vendored_engine() {
	root := os.join_path(os.temp_dir(), 'volery-engine-priority')
	ctx := Ctx{.project, root, os.join_path(root, 'volery'), host_target(), false}
	env := ctx.compiler_env({
		'MODE': 'record-shaders'
	})
	assert env['VMODULES'].split(os.path_delimiter)[0] == root
	assert env['MODE'] == 'record-shaders'
}
