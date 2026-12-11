// volery is the command-line tool for Volery games (Bevy CLI's `bevy`): it
// sets up game projects that vendor the engine, checks the toolchain, and
// builds and runs programs on every platform. It is a front-end: the work is
// done by vvm, `v`, the engine's tools/*.vsh and the platform tools (simctl,
// devicectl, adb, a browser), and `--dry-run` prints those commands.
//
//   v -prod -o ~/.local/bin/volery cmd/volery     # or: v run cmd/volery install
//   volery new mygame && cd mygame && volery run
//
// tasks/archive/06-12-26-volery-cli-plan.md has the design.
import os
import time

const release_tag = $d('volery_release_tag', 'development')
const release_commit = $d('volery_release_commit', '')

// build_timestamp is when this CLI was compiled, in seconds since the Unix epoch.
const build_timestamp = @BUILD_TIMESTAMP

const usage_text = 'volery: build and run Volery games

Usage: volery <command> [options]

Projects:
  new <dir>            make a game project: starter code in src/, the engine in
                       volery/, the engine\'s V and patches in .v-version
      --volery <url|path>  engine source (default: ${default_engine_url})
      --ref <commit>       override the engine revision bundled with a release
      --clone              plain clone instead of a git submodule
      --no-setup           defer vendor submodules, toolchain, deps and shaders
  sync                 copy the engine\'s V pin and patches into .v-version
  toolchain [install]  the project\'s V: pin, patches, built and clean; install
                       builds it (vvm install)

Building:
  doctor               check the tools and installed dependencies for --target
  deps                 build native libraries and generate shader tables
      --with <a,b>         desktop extras: tracy, texcomp, basis, exr
  build [<program>]    build a program (game projects default to src/)
  run [<program>]      build and run a program
  serve [<program>|<dir>]  serve a built web program on localhost
  clean [<program>]    remove build output for --target
  list                 examples and demos (in the engine checkout)
  install              build this tool into --prefix (default ~/.local/bin)
  version              show the CLI version, default engine revision and build time

  --target <t>         macos, linux, windows, web, ios, android (default: host)
  --release | --debug  choose a build profile
  --gl                 use the desktop OpenGL backend
  --env K=V            set a program environment variable (repeatable)
  --timeout <s>        stop the running program after s seconds
  --no-build           reuse the existing build with run
  --nocache            build without reusing a verified executable
  --no-setup           skip automatic dependency and shader preparation on build/run
  -- <args>            pass arguments to the desktop program
Web: --port <n>, --headless, --open (opt in), --precompiled-shaders,
     --shader-keys <file> [--shader-keys-only], --closure-pool <n>
iOS: --simulator <name|udid>, --device --udid <id>, --bundle-id <id>, --landscape
Android: --serial <id>, --package <name>, --landscape
  --dry-run            print changes and commands without running them
'

fn main() {
	$if windows {
		if os.args.len >= 3 && os.args[1] == job_worker_flag {
			C.volery_watch_signals()
			status := C.volery_enter_job()
			if status != 0 {
				eprintln('volery: could not start Windows process job (error ${status})')
				exit(1)
			}
			mut child := os.new_process(os.args[2])
			child.set_args(os.args[3..])
			child.wait()
			exit(child.code)
		}
	}
	$if macos {
		// The fallback compiler is not the patched V that this project pinned.
		os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	}
	if os.args.len == 4 && os.args[1] == web_worker_flag {
		run_web_worker(os.args[2], os.args[3].int()) or {
			eprintln('volery: ${err}')
			exit(1)
		}
		return
	}
	opts := parse_args(os.args[1..]) or {
		eprintln('volery: ${err}')
		eprintln('run `volery help` for the commands')
		exit(2)
	}
	code := dispatch(opts) or {
		eprintln('volery: ${err}')
		exit(1)
	}
	exit(code)
}

fn dispatch(o Opts) !int {
	match o.cmd {
		'', 'help', '-h', '--help' {
			print(usage_text)
			return 0
		}
		'new' {
			return cmd_new(o)
		}
		'version', '--version' {
			println('volery ${release_tag}')
			if release_commit != '' {
				println('engine ${release_commit}')
			}
			println('built ${time.unix(build_timestamp.i64()).format_ss()} UTC')
			return 0
		}
		'install' {
			return cmd_install(o)
		}
		'build', 'run' {
			ctx := build_context(os.getwd(), o)!
			return cmd_build(ctx, o, o.cmd == 'run')
		}
		'clean' {
			ctx := build_context(os.getwd(), o)!
			return cmd_clean(ctx, o)
		}
		'serve' {
			arg := program_arg(o)!
			if arg != '' && os.is_file(os.join_path(arg, 'index.html')) {
				return serve_web(os.real_path(arg), o, false, o.dry_run)
			}
		}
		else {}
	}
	ctx := detect_context(os.getwd(), o.dry_run)!
	return match o.cmd {
		'sync' { cmd_sync(ctx, o) }
		'toolchain' { cmd_toolchain(ctx, o) }
		'list' { cmd_list(ctx, o) }
		'doctor' { cmd_doctor(ctx, o) }
		'deps' { cmd_deps(ctx, o) }
		'serve' { cmd_serve(ctx, o) }
		else { error('unknown command `${o.cmd}`') }
	}
}
