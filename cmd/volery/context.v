module main

import os
import time

const default_engine_url = 'https://github.com/struckchure/volery.git'
const all_targets = ['macos', 'linux', 'windows', 'web', 'ios', 'android']
const desktop_targets = ['macos', 'linux', 'windows']

// Kind is where volery runs: a game project (the engine vendored in
// `volery/`) or the engine checkout itself.
enum Kind {
	project
	engine
}

// Ctx is the place commands run in.
struct Ctx {
	kind    Kind
	root    string // the working directory of every command: the project root, or the engine checkout
	engine  string // the engine checkout: <root>/volery, or root
	host    string // macos, linux or windows
	dry_run bool
}

fn host_target() string {
	$if macos {
		return 'macos'
	} $else $if windows {
		return 'windows'
	} $else {
		return 'linux'
	}
}

// is_engine is true for an engine checkout: its tools and V pin.
fn is_engine(dir string) bool {
	return os.is_file(os.join_path(dir, 'tools', 'platform.vsh'))
		&& os.is_file(os.join_path(dir, '.v-version')) && os.is_dir(os.join_path(dir, 'pkg'))
}

// Also recognize a project before `sync` has written its V pin.
fn is_project(dir string) bool {
	return is_engine(os.join_path(dir, 'volery'))
		&& (os.is_file(os.join_path(dir, '.v-version'))
			|| os.is_file(os.join_path(dir, 'src', 'main.v')))
}

// detect_context finds the project or engine checkout containing `start`.
// Inside a project's vendored engine it is still the project: commands run
// from the project root, where vvm picks the project's V.
fn detect_context(start string, dry_run bool) !Ctx {
	if ctx := context_at(start, dry_run) {
		return ctx
	}
	if ctx := context_at(os.getenv('VOLERY_ROOT'), dry_run) {
		return ctx
	}
	return error('not in a Volery game project or engine checkout (make one with `volery new <dir>`, or set VOLERY_ROOT)')
}

fn context_at(start string, dry_run bool) ?Ctx {
	if start == '' || !os.is_dir(start) {
		return none
	}
	mut dir := os.real_path(start)
	for {
		if is_project(dir) {
			return Ctx{.project, dir, os.join_path(dir, 'volery'), host_target(), dry_run}
		}
		if is_engine(dir) {
			parent := os.dir(dir)
			if os.file_name(dir) == 'volery' && is_project(parent) {
				return Ctx{.project, parent, dir, host_target(), dry_run}
			}
			return Ctx{.engine, dir, dir, host_target(), dry_run}
		}
		up := os.dir(dir)
		if up == dir || up == '' {
			break
		}
		dir = up
	}
	return none
}

// tool is the path of an engine tool, relative to the root when possible
// (shorter commands to read).
fn (c &Ctx) tool(name string) string {
	return c.rel(os.join_path(c.engine, 'tools', name))
}

// rel is `path` relative to the root when it lies inside it.
fn (c &Ctx) rel(path string) string {
	if path.starts_with(c.root + os.path_separator) {
		return path[c.root.len + 1..]
	}
	return path
}

// target is `--target`, else the host.
fn (c &Ctx) target(o Opts) string {
	return if o.target == '' { c.host } else { o.target }
}

// RunOpts are how a command runs.
struct RunOpts {
	env     map[string]string // added to the environment
	dir     string            // working directory (default: the root)
	timeout int               // seconds; 0: none
	quiet   bool              // do not echo the command
}

// shell_quote quotes one argument for printing.
fn shell_quote(a string) string {
	if a == '' {
		return "''"
	}
	for ch in a {
		if !(ch.is_letter() || ch.is_digit() || ch in [`-`, `_`, `.`, `/`, `=`, `:`, `,`, `@`,
			`+`]) {
			return "'" + a.replace("'", "'\\''") + "'"
		}
	}
	return a
}

fn command_line(args []string, env map[string]string) string {
	mut parts := []string{}
	for k, v in env {
		parts << '${k}=${shell_quote(v)}'
	}
	for a in args {
		parts << shell_quote(a)
	}
	return parts.join(' ')
}

// run runs `args` with the terminal (stdin, stdout, stderr inherited) and
// returns its exit code; with --dry-run it only prints the command. A
// timeout kills it and returns 124.
fn (c &Ctx) run(args []string, ro RunOpts) !int {
	dir := if ro.dir == '' { c.root } else { ro.dir }
	if !ro.quiet || c.dry_run {
		prefix := if dir == c.root { '' } else { '(cd ${shell_quote(c.rel(dir))}) ' }
		println('\$ ${prefix}${command_line(args, ro.env)}')
	}
	if c.dry_run {
		return 0
	}
	exe := find_exe(args[0]) or { return error('`${args[0]}` not found on PATH') }
	mut p := os.new_process(exe)
	p.set_args(args[1..])
	p.set_work_folder(dir)
	if ro.env.len > 0 {
		mut env := os.environ()
		for k, v in ro.env {
			env[k] = v
		}
		p.set_environment(env)
	}
	return wait_process(mut p, ro.timeout, args[0])
}

// wait_process starts `p` and waits for it, killing it after `timeout`
// seconds. Ctrl-C reaches the child through the terminal; volery waits
// for it to exit instead of dying first.
fn wait_process(mut p os.Process, timeout int, name string) int {
	os.signal_ignore(.int)
	p.run()
	if timeout > 0 {
		deadline := time.now().add_seconds(timeout)
		for p.is_alive() {
			if time.now() > deadline {
				eprintln('volery: ${name} still running after ${timeout} s; stopping it')
				p.signal_term()
				for _ in 0 .. 30 {
					if !p.is_alive() {
						break
					}
					time.sleep(100 * time.millisecond)
				}
				if p.is_alive() {
					p.signal_kill()
				}
				p.wait()
				p.close()
				return 124
			}
			time.sleep(100 * time.millisecond)
		}
	}
	p.wait()
	code := p.code
	p.close()
	return code
}

// capture runs `args` without echoing and returns its exit code and output
// (never dry: doctor and the run steps read real state).
fn capture(args []string) (int, string) {
	exe := find_exe(args[0]) or { return 127, '' }
	res := os.exec([exe, ...args[1..]])
	return res.exit_code, res.output
}

fn (c &Ctx) capture(args []string) (int, string) {
	cwd := os.getwd()
	os.chdir(c.root) or { return 1, err.msg() }
	defer {
		os.chdir(cwd) or {}
	}
	return capture(args)
}

// find_exe is `name` resolved on PATH (or itself when it has a directory).
fn find_exe(name string) ?string {
	if name.contains('/') || name.contains('\\') {
		return if os.exists(name) { name } else { none }
	}
	p := os.find_abs_path_of_executable(name) or { return none }
	return p
}

fn have(name string) bool {
	return find_exe(name) != none
}

// check runs `args` and fails when it does not exit 0.
fn (c &Ctx) check(args []string, ro RunOpts) ! {
	code := c.run(args, ro)!
	if code != 0 {
		return error('`${command_line(args, {})}` exited with ${code}')
	}
}
