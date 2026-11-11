#!/usr/bin/env -S v run

// linux.vsh runs a command in the Linux GL container (Mesa llvmpipe, Xvfb,
// SDL3 from source, V at the pin), with the repo mounted at /src/volery:
//
//   v run tools/linux.vsh -- v -d volery_gl run spikes/sdl3_sokol -- --frames 120
//   v run tools/linux.vsh -- v run tools/check.vsh
//   v run tools/linux.vsh --amd64 -- v -W test math
//
// `--amd64` runs an x86-64 image under emulation (Docker's
// `--platform linux/amd64`; Rosetta under OrbStack or Docker Desktop on
// Apple silicon), so amd64 assembly paths are tested before a push. It is
// slower: the first build takes much longer, and so do compiles.
//
// The image is built on first use and rebuilt when the Dockerfile or the V
// pin changes (its tag holds a hash of both). Commands run under xvfb-run.
import os
import crypto.sha256

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const docker_dir = os.join_path(root, 'tools', 'docker', 'linux-gl')

fn main() {
	mut args := os.args[1..].clone()
	mut platform := ''
	if args.len > 0 && args[0] == '--amd64' {
		platform = 'linux/amd64'
		args = args[1..].clone()
	}
	if args.len > 0 && args[0] == '--' {
		args = args[1..].clone()
	}
	if args.len == 0 {
		eprintln('usage: v run tools/linux.vsh [--amd64] -- <command> [args]')
		exit(2)
	}
	v_commit := os.read_file(os.join_path(root, '.v-version')) or { panic(err) }.trim_space()
	dockerfile := os.read_file(os.join_path(docker_dir, 'Dockerfile')) or { panic(err) }
	mut tag := 'volery-linux-gl:' + sha256.hexhash(dockerfile + v_commit)[..12]
	mut platform_args := []string{}
	if platform != '' {
		tag += '-amd64'
		platform_args = ['--platform', platform]
	}
	if os.exec(['docker', 'image', 'inspect', tag]).exit_code != 0 {
		println('linux.vsh: building ${tag} (first run takes several minutes)')
		mut build := ['docker', 'build']
		build << platform_args
		build << ['--build-arg', 'V_COMMIT=${v_commit}', '-t', tag, docker_dir]
		code := os.system_args(build)
		if code != 0 {
			eprintln('linux.vsh: docker build failed')
			exit(1)
		}
	}
	// --init: without an init process as PID 1, xvfb-run never sees Xvfb's
	// ready signal and hangs.
	mut cmd := ['docker', 'run', '--rm', '--init']
	cmd << platform_args
	cmd << ['-v', '${root}:/src/volery', '-w', '/src/volery', tag, 'xvfb-run', '-a', '-s',
		'-screen 0 1280x1024x24']
	cmd << args
	exit(os.system_args(cmd))
}
