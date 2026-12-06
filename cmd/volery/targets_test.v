module main

import os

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
		os.join_path('build', 'windows', 'game', 'game.exe'), 'src']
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
	assert web_file('GET /?FPS_MUTE=1 HTTP/1.1\r\n')? == 'index.html'
	assert web_file('HEAD /game.wasm HTTP/1.1\r\n')? == 'game.wasm'
	assert web_file('GET /../game.wasm HTTP/1.1\r\n') == none
	assert web_file('GET /%2e%2e%2fgame.wasm HTTP/1.1\r\n') == none
	assert web_file('GET /app.c HTTP/1.1\r\n') == none
	assert web_file('GET /volery-artifact.json HTTP/1.1\r\n') == none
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
