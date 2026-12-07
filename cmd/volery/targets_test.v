module main

import os
import rand

fn test_target_commands() ! {
	root := os.join_path(os.temp_dir(), 'volery-fixture')
	c := Ctx{
		kind:    .project
		root:    root
		engine:  os.join_path(root, 'volery')
		host:    'macos'
		dry_run: true
	}
	p := Program{os.join_path(root, 'src'), 'game'}
	win := parse_args(['build', '--target', 'windows', '--release'])!
	exe := os.join_path(output_dir(c, 'windows', p), 'game.exe')
	assert desktop_command(c, win, p, 'windows', exe) == ['vvm', 'v', '-cc', 'gcc', '-prod', '-o',
		os.join_path(c.rel(output_dir(c, 'windows', p)), 'game.exe'), 'src']
	linux := parse_args(['build', '--target', 'linux', '--debug'])!
	assert desktop_command(c, linux, p, 'linux', 'game') == ['vvm', 'v', '-g', '-o', 'game', 'src']
	assert dep_flags('windows', 'texcomp,exr')! == [[], ['--texcomp', '--exr']]
	assert dep_flags('android', '')! == [['--android']]
	ios := parse_args(['build', '--target', 'ios', '--device', '--debug', '--landscape'])!
	assert platform_command(c, ios, p, 'ios', os.join_path(root, 'ios')) == ['vvm', 'v', 'run',
		os.join_path('volery', 'tools', 'platform.vsh'), 'ios', 'src', '--out', 'ios', '--name',
		'game', '--project', '--debug', '--device', '--landscape']
}

fn test_web_artifacts_and_query() ! {
	assert is_web_artifact('index.html')
	assert is_web_artifact('game.wasm')
	assert !is_web_artifact('../game.wasm')
	assert !is_web_artifact('%2e%2e%2fgame.wasm')
	assert !is_web_artifact('app.c')
	assert !is_web_artifact('volery-artifact.json')
	assert web_query({
		'MODE': 'a&b=c'
	}) == '?MODE=a%26b%3Dc'
	assert web_content_type('game.wasm') == 'application/wasm'
}

fn test_device_selection() ! {
	apple := '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-26-5":[
		{"name":"iPhone","udid":"ABC","state":"Booted"},
		{"name":"iPad","udid":"XYZ","state":"Shutdown"}],
		"com.apple.CoreSimulator.SimRuntime.tvOS-26-5":[
		{"name":"Apple TV","udid":"TV","state":"Booted"}]}}'
	assert select_simulator(apple, '')!.udid == 'ABC'
	assert select_simulator(apple, 'iPad')!.udid == 'XYZ'
	devices := 'List of devices attached\nemulator-5554\tdevice\nphone\tunauthorized\n'
	assert android_serial(devices, '')! == 'emulator-5554'
	assert android_serial(devices + 'phone2 device\n', 'phone2')! == 'phone2'
	assert prefixed_env('SIMCTL_CHILD_', {
		'FPS_QUALITY': 'low'
	}) == {
		'SIMCTL_CHILD_FPS_QUALITY': 'low'
	}
}

fn test_artifacts_are_keyed_by_source_and_clean_preserves_siblings() ! {
	root := os.join_path(os.temp_dir(), 'volery-artifact-test-${rand.uuid_v4()}')
	os.mkdir(root)!
	defer { os.rmdir_all(root) or {} }
	c := Ctx{.engine, os.real_path(root), root, host_target(), false}
	for sub in ['one', 'two'] {
		os.mkdir_all(os.join_path(root, sub))!
		os.write_file(os.join_path(root, sub, 'demo.v'), '')!
	}
	first := os.join_path(root, 'one', 'demo.v')
	second := os.join_path(root, 'two', 'demo.v')
	first_out := output_dir(c, 'android', resolve_program(c, first)!)
	second_out := output_dir(c, 'android', resolve_program(c, second)!)
	assert first_out != second_out
	os.mkdir_all(first_out)!
	os.mkdir_all(second_out)!
	keystore := os.join_path(os.dir(first_out), 'debug.keystore')
	os.write_file(keystore, 'fixture')!
	same_stem := os.join_path(root, 'debug.keystore.v')
	os.write_file(same_stem, '')!
	assert cmd_clean(c, Opts{ target: 'android', positional: [same_stem] })! == 0
	assert os.read_file(keystore)! == 'fixture'
	for bad_name in ['.v', '...v'] {
		bad := os.join_path(root, bad_name)
		os.write_file(bad, '')!
		if _ := cmd_clean(c, Opts{ target: 'android', positional: [bad] }) {
			return error('accepted unsafe program name ${bad_name}')
		}
		assert os.is_dir(first_out) && os.is_dir(second_out)
	}
	assert cmd_clean(c, Opts{ target: 'android', positional: [first] })! == 0
	assert !os.exists(first_out) && os.is_dir(second_out)
	assert cmd_clean(c, Opts{ target: 'android' })! == 0
	assert !os.exists(second_out) && os.read_file(keystore)! == 'fixture'
}

fn test_android_exit_records() {
	output := 'Historical Process Exit for package=org.volery.fixture
  ApplicationExitInfo #0:
    timestamp=2026-12-06 11:00:00.000 pid=23 realUid=10000
    process=org.volery.fixture reason=5 (APP CRASH(NATIVE)) subreason=0 (UNKNOWN) status=11
  ApplicationExitInfo #1:
    timestamp=2026-12-06 10:59:59.000 pid=22 realUid=10000
    process=org.volery.fixture reason=1 (EXIT_SELF) subreason=0 (UNKNOWN) status=0'
	got := android_exits(output, 'org.volery.fixture')
	assert got.len == 2
	assert got[0].pid == '23' && got[0].reason == '5' && got[0].status == '11'
	assert got[1].pid == '22' && got[1].reason == '1' && got[1].status == '0'
	assert android_exits('', 'org.volery.fixture').len == 0
	assert android_exits(output, 'org.volery.fixture2').len == 0
}

fn test_keys_only_is_an_explicit_build_option() ! {
	o := parse_args(['build', '--target', 'web', '--precompiled-shaders', '--shader-keys', 'keys.txt',
		'--shader-keys-only'])!
	validate_build_flags(o, 'web', false)!
	c := Ctx{}
	assert '--shader-keys-only' in platform_command(c, o, Program{'src', 'demo'}, 'web', 'out')
	without_file := parse_args(['build', '--target', 'web', '--precompiled-shaders',
		'--shader-keys-only'])!
	if _ := validate_build_flags(without_file, 'web', false) {
		assert false
	}
}

fn test_windows_android_fails_before_running_sdk_tools() ! {
	c := Ctx{ host: 'windows', dry_run: true }
	c.require_target('windows')!
	if _ := c.require_target('android') {
		assert false
	}
}

fn test_build_profiles_and_device_clean_share_output_paths() ! {
	root := os.join_path(os.temp_dir(), 'volery-profiles-${rand.uuid_v4()}')
	os.mkdir(root)!
	defer {
		os.rmdir_all(root) or {}
	}
	c := Ctx{.engine, os.real_path(root), root, host_target(), false}
	path := os.join_path(c.root, 'demo.v')
	os.write_file(path, '')!
	p := resolve_program(c, path)!
	rel := Opts{ release: true }
	debug := Opts{ debug: true }
	assert artifact_dir(c, c.host, p, rel) != artifact_dir(c, c.host, p, debug)
	assert artifact_dir(c, c.host, p, rel) != artifact_dir(c, c.host, p, Opts{})
	validate_build_flags(parse_args(['run', '--no-build', '--release'])!, c.host, true)!
	device := artifact_dir(c, 'ios', p, Opts{ release: true, switches: ['--device'] })
	sim := artifact_dir(c, 'ios', p, debug)
	os.mkdir_all(device)!
	os.mkdir_all(sim)!
	assert cmd_clean(c, Opts{ target: 'ios', positional: [path] })! == 0
	assert !os.exists(device)
	assert !os.exists(sim)
}

fn test_clean_outside_a_project_leaves_foreign_build_output() ! {
	root := os.join_path(os.temp_dir(), 'volery-foreign-clean-test-${rand.uuid_v4()}')
	foreign := os.join_path(root, 'build', 'macos', 'Runner.app')
	os.mkdir_all(foreign)!
	defer { os.rmdir_all(root) or {} }
	c := Ctx{.external, os.real_path(root), root, host_target(), false}
	if _ := cmd_clean(c, Opts{ target: 'macos' }) {
		assert false, 'cleaned a directory without V sources'
	}
	assert os.is_dir(foreign)
	os.write_file(os.join_path(root, 'main.v'), '')!
	assert cmd_clean(c, Opts{ target: 'macos' })! == 0
	assert !os.exists(foreign)
}
