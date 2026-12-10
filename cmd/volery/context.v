module main

import os
import time

#include "@DIR/interrupt.h"

fn C.volery_watch_signals()
fn C.volery_interrupted() int
fn C.volery_terminate_group(pid int)
fn C.volery_terminal_group() int
fn C.volery_foreground(pid int) int
fn C.volery_enter_job() u32

const default_engine_url = $d('volery_engine_url', 'https://github.com/struckchure/volery.git')
const all_targets = ['macos', 'linux', 'windows', 'web', 'ios', 'android']
const desktop_targets = ['macos', 'linux', 'windows']

// Kind is where volery runs: a game project (the engine vendored in
// `volery/`) or the engine checkout itself.
enum Kind {
	project
	engine
	external // loose sources using a separately installed engine and its V pin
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
			|| os.is_file(os.join_path(dir, 'src', 'main.v'))
			|| os.is_file(os.join_path(dir, 'main.v')))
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
	if engine := installed_engine(os.vmodules_paths()) {
		return Ctx{.engine, engine, engine, host_target(), dry_run}
	}
	return error('no Volery checkout found. Run `volery new <dir>` and enter that directory, or set VOLERY_ROOT to a Volery checkout.')
}

fn installed_engine(paths []string) ?string {
	for path in paths {
		if path != '' {
			engine := os.join_path(path, 'volery')
			if is_engine(engine) {
				return os.real_path(engine)
			}
		}
	}
	return none
}

fn build_context(start string, o Opts) !Ctx {
	arg := o.positional[0] or { '' }
	if ctx := context_at(start, o.dry_run) {
		return ctx
	}
	if (arg != '' && (os.is_file(arg) || os.is_dir(arg))) || o.cmd == 'clean' {
		override := os.getenv('VOLERY_ROOT')
		engine := if override != '' {
			if !is_engine(override) {
				return error('VOLERY_ROOT must point to a Volery engine checkout: ${override}')
			}
			os.real_path(override)
		} else {
			installed_engine(os.vmodules_paths()) or {
				return error('found ${arg}, but no Volery engine. Set VOLERY_ROOT to a Volery checkout named `volery`, or run `volery new <dir>`.')
			}
		}
		if os.file_name(engine) != 'volery' {
			return error('the engine checkout must be named `volery`: ${engine}')
		}
		return Ctx{.external, os.real_path(start), engine, host_target(), o.dry_run}
	}
	return detect_context(start, o.dry_run)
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

fn (c &Ctx) compiler_env(env map[string]string) map[string]string {
	mut out := env.clone()
	parent := os.dir(c.engine)
	search := os.vmodules_paths()
	// V searches VMODULES before falling back to ancestor directories.
	out['VMODULES'] = [parent, ...search.filter(it != parent)].join(os.path_delimiter)
	return out
}

fn is_vvm_compile(args []string) bool {
	return args.len >= 2 && args[0] == 'vvm' && args[1] == 'v'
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
	cleanup bool              // run even after Ctrl-C (terminate remote apps)
	detach  bool              // the user's default browser may outlive its opener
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
	for k in env.keys() {
		parts << '${k}=<set>'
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
	mut p := supervised_process(exe, args[1..], ro.detach)
	p.set_work_folder(dir)
	env := if is_vvm_compile(args) { c.compiler_env(ro.env) } else { ro.env }
	set_child_env(mut p, env)
	timing := time.new_stopwatch()
	defer {
		trace_timing(args.join(' '), timing)
	}
	return wait_process(mut p, ro.timeout, args[0], ro.cleanup, !ro.detach)
}

fn set_child_env(mut p os.Process, overrides map[string]string) {
	if overrides.len > 0 {
		mut env := os.environ()
		for k, v in overrides {
			env[k] = v
		}
		p.set_environment(env)
	}
}

const job_worker_flag = '--internal-windows-job-worker'

fn supervised_process(exe string, args []string, detach bool) &os.Process {
	$if windows {
		if !detach {
			mut p := os.new_process(os.executable())
			p.use_pgroup = true
			p.set_args([job_worker_flag, exe, ...args])
			return p
		}
	}
	mut p := os.new_process(exe)
	p.use_pgroup = true
	p.set_args(args)
	return p
}

fn stop_process_tree(mut p os.Process) {
	$if windows {
		p.signal_kill() // killing the supervisor closes the job handle
	} $else {
		p.signal_pgkill()
	}
}

// wait_process starts `p` and waits for it, killing it after `timeout`
// seconds, or on Ctrl-C. Use a process group so V's C compiler (or Chrome's
// renderer processes) do not outlive the command.
fn wait_process(mut p os.Process, timeout int, name string, cleanup bool, foreground bool) !int {
	C.volery_watch_signals()
	if !cleanup && C.volery_interrupted() != 0 {
		return 130
	}
	mut parent_group := 0
	$if !windows {
		if foreground {
			parent_group = C.volery_terminal_group()
		}
	}
	defer {
		$if !windows {
			if parent_group > 0 {
				C.volery_foreground(parent_group)
			}
		}
	}
	$if !windows {
		if parent_group > 0 {
			// Avoid a race where the child reads before we hand it the terminal.
			p.run_stopped()!
			if C.volery_foreground(p.pid) != 0 {
				stop_process_tree(mut p)
				p.wait()
				p.close()
				return error('could not give ${name} terminal input')
			}
			p.signal_continue()
		} else {
			p.run()
		}
	} $else {
		p.run()
	}
	sw := time.new_stopwatch()
	for p.is_alive() {
		interrupted := !cleanup && C.volery_interrupted() != 0
		timed_out := timeout > 0 && sw.elapsed() >= i64(timeout) * time.second
		if interrupted || timed_out {
			if timed_out {
				eprintln('volery: ${name} still running after ${timeout} s; stopping it')
			}
			C.volery_terminate_group(p.pid)
			time.sleep(300 * time.millisecond)
			stop_process_tree(mut p)
			p.wait()
			p.close()
			return if interrupted { 130 } else { 124 }
		}
		time.sleep(50 * time.millisecond)
	}
	p.wait()
	code := p.code
	p.close()
	return code
}

// capture runs `args` without echoing and returns its exit code and output
// (never dry: doctor and the run steps read real state).
fn capture(args []string) (int, string) {
	return capture_with_timeout(args, 25 * time.second)
}

fn capture_with_timeout(args []string, timeout time.Duration) (int, string) {
	return capture_in(args, timeout, '', {})
}

// trace_timing prints how long a step took when VOLERY_TIMINGS is set.
fn trace_timing(label string, sw time.StopWatch) {
	if os.getenv('VOLERY_TIMINGS') != '' {
		eprintln('[timing] ${sw.elapsed().milliseconds():6} ms  ${label}')
	}
}

fn capture_in(args []string, timeout time.Duration, dir string, env map[string]string) (int, string) {
	exe := find_exe(args[0]) or { return 127, '' }
	timing := time.new_stopwatch()
	defer {
		trace_timing(args.join(' '), timing)
	}
	C.volery_watch_signals()
	mut p := supervised_process(exe, args[1..], false)
	if dir != '' {
		p.set_work_folder(dir)
	}
	set_child_env(mut p, env)
	p.set_redirect_stdio_merged()
	p.run()
	sw := time.new_stopwatch()
	mut output := []string{}
	for p.is_alive() {
		chunk := p.stdout_read()
		if chunk != '' {
			output << chunk
		} else {
			time.sleep(20 * time.millisecond)
		}
		if sw.elapsed() >= timeout || C.volery_interrupted() != 0 {
			stop_process_tree(mut p)
			p.wait()
			p.close()
			return if C.volery_interrupted() != 0 { 130 } else { 124 }, '${args[0]} interrupted or timed out'
		}
	}
	for {
		chunk := p.stdout_read()
		if chunk == '' {
			break
		}
		output << chunk
	}
	p.wait()
	code := p.code
	p.close()
	return code, output.join('')
}

fn (c &Ctx) capture(args []string) (int, string) {
	env := if is_vvm_compile(args) { c.compiler_env({}) } else { map[string]string{} }
	return capture_in(args, 25 * time.second, c.root, env)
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
