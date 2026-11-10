#!/usr/bin/env -S v run

// linux.vsh runs a command in the Linux GL container (Mesa llvmpipe, Xvfb,
// SDL3 from source, V at the pin), with the repo mounted at /src/volery:
//
//   v run tools/linux.vsh -- v -d volery_gl run spikes/sdl3_sokol -- --frames 120
//   v run tools/linux.vsh -- v run tools/check.vsh
//
// The image is built on first use and rebuilt when the Dockerfile or the V
// pin changes (its tag holds a hash of both). Commands run under xvfb-run.
import os
import crypto.sha256

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const docker_dir = os.join_path(root, 'tools', 'docker', 'linux-gl')

fn main() {
	mut args := os.args[1..].clone()
	if args.len > 0 && args[0] == '--' {
		args = args[1..].clone()
	}
	if args.len == 0 {
		eprintln('usage: v run tools/linux.vsh -- <command> [args]')
		exit(2)
	}
	v_commit := os.read_file(os.join_path(root, '.v-version')) or { panic(err) }.trim_space()
	dockerfile := os.read_file(os.join_path(docker_dir, 'Dockerfile')) or { panic(err) }
	tag := 'volery-linux-gl:' + sha256.hexhash(dockerfile + v_commit)[..12]
	if os.exec(['docker', 'image', 'inspect', tag]).exit_code != 0 {
		println('linux.vsh: building ${tag} (first run takes several minutes)')
		code := os.system_args(['docker', 'build', '--build-arg', 'V_COMMIT=${v_commit}', '-t',
			tag, docker_dir])
		if code != 0 {
			eprintln('linux.vsh: docker build failed')
			exit(1)
		}
	}
	// --init: without an init process as PID 1, xvfb-run never sees Xvfb's
	// ready signal and hangs.
	mut cmd := ['docker', 'run', '--rm', '--init', '-v', '${root}:/src/volery', '-w', '/src/volery',
		tag, 'xvfb-run', '-a', '-s', '-screen 0 1280x1024x24']
	cmd << args
	exit(os.system_args(cmd))
}
