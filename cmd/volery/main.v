// volery is the command-line tool for Volery games (Bevy CLI's `bevy`): it
// sets up game projects that vendor the engine, checks the toolchain, and
// builds and runs programs on every platform. It is a front-end: the work is
// done by vvm, `v`, the engine's tools/*.vsh and the platform tools (simctl,
// devicectl, adb, a browser), and `--dry-run` prints those commands.
//
//   v -prod -o ~/.local/bin/volery cmd/volery     # or: v run cmd/volery install
//   volery new mygame && cd mygame && volery run
//
// tasks/06-12-26-volery-cli-plan.md has the design.
import os

const usage_text = 'volery: build and run Volery games

Usage: volery <command> [options]

Projects:
  new <dir>            make a game project: src/main.v, the engine vendored in
                       volery/, the engine\'s V and patches in .v-version
      --volery <url|path>  where the engine comes from (default: this checkout
                           when run from one, else ${default_engine_url})
      --ref <commit>       engine commit or branch to check out
      --clone              plain clone instead of a git submodule
      --no-setup           skip toolchain install, deps and shaders
  sync                 copy the engine\'s V pin and patches into .v-version
  toolchain [install]  the project\'s V: pin, patches, built and clean; install
                       builds it (vvm install)

Building:
  list                 examples and demos (in the engine checkout)
  install              build this tool into --prefix (default ~/.local/bin)

  --dry-run            print changes and commands without running them
'

fn main() {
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
		'install' {
			return cmd_install(o)
		}
		else {}
	}
	ctx := detect_context(os.getwd(), o.dry_run)!
	return match o.cmd {
		'sync' { cmd_sync(ctx, o) }
		'toolchain' { cmd_toolchain(ctx, o) }
		'list' { cmd_list(ctx, o) }
		else { error('unknown command `${o.cmd}`') }
	}
}
