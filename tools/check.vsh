#!/usr/bin/env -S v run

// check.vsh runs every repository check. Run it before each commit:
//
//   v run tools/check.vsh
//
// Steps: V version pin, layout rules, formatting, vet, compile examples,
// run the examples that have a `.out` file and compare their output,
// `v -W test` on every directory that has tests, and a second test run with
// `-d volery_scalar_math` (no assembly) for the directories listed in
// `no_asm_test_dirs`. It exits non-zero on the first failing step and prints
// what failed.
import arrays
import os
import runtime
import volery.tools.toolchain

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))

// Directories never scanned: reference checkouts, other tools' worktrees
// (`.delta`), downloads, vendored C
// code, generated files, and test fixtures that are meant to fail.
const skip_dirs = ['.git', '.ref', '.cache', '.claude', '.delta', 'thirdparty', 'shaders/gen',
	'assets/shaders/gen']
const skip_parts = ['/testdata/']

fn rel(path string) string {
	return path.replace(root + '/', '')
}

fn skipped(path string) bool {
	r := rel(path)
	for d in skip_dirs {
		if r == d || r.starts_with(d + '/') {
			return true
		}
	}
	for p in skip_parts {
		if ('/' + r).contains(p) {
			return true
		}
	}
	return false
}

// v_files lists every .v and .vsh file in the repo that the checks cover.
fn v_files() []string {
	mut files := []string{}
	collect(root, mut files)
	files.sort()
	return files
}

// collect walks `dir`, pruning skipped directories instead of descending
// into them (.ref holds tens of thousands of files).
fn collect(dir string, mut files []string) {
	entries := os.ls(dir) or { return }
	for e in entries {
		path := os.join_path(dir, e)
		if skipped(path) {
			continue
		}
		if os.is_dir(path) {
			collect(path, mut files)
		} else if path.ends_with('.v') || path.ends_with('.vsh') {
			files << path
		}
	}
}

// run executes `v <args>` and reports a failure under `label`.
fn run(label string, args []string) bool {
	mut cmd := [@VEXE]
	// The pinned compiler can reuse a module object without the generic
	// specializations needed by the current program. Check every actual
	// compilation cold, rather than retrying or exempting individual tests.
	// Formatting and vet do not compile programs and reject this flag.
	if args.len > 0 && args[0] !in ['fmt', 'vet', 'version'] {
		cmd << '-nocache'
	}
	cmd << args
	res := os.exec(cmd)
	if res.exit_code != 0 {
		eprintln('FAIL ${label}\n${res.output.trim_space()}')
		return false
	}
	return true
}

fn check_version() bool {
	pinned := os.read_file(os.join_path(root, '.v-version')) or {
		eprintln('FAIL version: .v-version is missing')
		return false
	}
	pin := pinned.trim_space()
	// `v version` prints e.g. `V 0.5.2 fe88363`; the last word is the commit.
	res := os.exec([@VEXE, 'version'])
	current := res.output.trim_space().all_after_last(' ')
	if res.exit_code != 0 || current.len < 7 || !pin.starts_with(current) {
		eprintln('FAIL version: V is at `${res.output.trim_space()}`, .v-version pins ${pin}')
		return false
	}
	return true
}

fn check_layout() bool {
	// A root v.mod makes in-repo imports resolve against the repo first, so
	// volery's math, time, log, image and clipboard modules would hide vlib's.
	// Without a v.mod, V finds `volery.*` modules through the directory name.
	if os.file_name(root) != 'volery' {
		eprintln('FAIL layout: the repository must be checked out in a directory named `volery` (it is `${os.file_name(root)}`)')
		return false
	}
	if os.exists(os.join_path(root, 'v.mod')) {
		eprintln('FAIL layout: remove the root v.mod (see docs/phases/phase-00-spikes-and-skeleton.md §3.2)')
		return false
	}
	return true
}

// allowlist reads the C binding allowlist from docs/modules.md: import path →
// top-level modules allowed to import it.
fn allowlist() !map[string][]string {
	doc := os.read_file(os.join_path(root, 'docs', 'modules.md'))!
	table := doc.find_between('<!-- allowlist:start -->', '<!-- allowlist:end -->')
	if table == '' {
		return error('docs/modules.md has no allowlist markers')
	}
	mut rules := map[string][]string{}
	for line in table.split_into_lines() {
		cells := line.split('|').map(it.trim_space())
		// cells: ['', '`path`', '`a`, `b`', '']
		if cells.len < 4 || !cells[1].starts_with('`') {
			continue
		}
		rules[cells[1].trim('`')] = cells[2].split(',').map(it.trim_space().trim('`'))
	}
	return rules
}

// owner returns the top-level module a file belongs to: `render/gpu/a.v` →
// `render`, `sys/sokol_gfx/a.v` → `sys.sokol_gfx`, root files → `volery`.
fn owner(path string) string {
	parts := rel(path).split('/')
	if parts.len == 1 {
		return 'volery'
	}
	if parts[0] == 'sys' && parts.len > 2 {
		return 'sys.' + parts[1]
	}
	return parts[0]
}

fn check_imports(files []string) bool {
	rules := allowlist() or {
		eprintln('FAIL imports: ${err}')
		return false
	}
	mut ok := true
	for f in files {
		r := rel(f)
		if r.starts_with('spikes/') {
			continue
		}
		me := owner(f)
		lines := os.read_lines(f) or { continue }
		for i, line in lines {
			t := line.trim_space()
			if !t.starts_with('import ') {
				continue
			}
			path := t.all_after('import ').all_before(' ').trim_space()
			if path.starts_with('volery.sys.') && path !in rules {
				eprintln('FAIL imports: ${r}:${i + 1}: `${path}` is not in the allowlist in docs/modules.md')
				ok = false
				continue
			}
			allowed := rules[path] or { continue }
			if me !in allowed && 'sys.' + path.all_after('volery.sys.') != me {
				eprintln('FAIL imports: ${r}:${i + 1}: `${me}` may not import `${path}` (allowed: ${allowed.join(', ')})')
				ok = false
			}
		}
	}
	return ok
}

fn check_format(files []string) bool {
	mut ok := true
	for f in files {
		ok = run('fmt ${rel(f)} (fix with: v fmt -w ${rel(f)})', ['fmt', '-verify', f])
			&& ok
	}
	return ok
}

fn check_vet(files []string) bool {
	// Vet the listed files, grouped by directory. Passing a directory would
	// recurse into the skipped ones (.cache/, thirdparty/, testdata/).
	mut dirs := map[string][]string{}
	for f in files {
		dirs[os.dir(f)] << f
	}
	mut ok := true
	for d, fs in dirs {
		mut args := ['vet', '-W']
		args << fs
		ok = run('vet ${rel(d)}', args) && ok
	}
	return ok
}

// examples_dir holds the example binaries the `examples` step builds and
// the `examples-run` step runs.
const examples_dir = os.join_path(os.temp_dir(), 'volery_check_examples')

fn example_binary(f string) string {
	return os.join_path(examples_dir, rel(f).replace('/', '_').trim_string_right('.v'))
}

fn check_examples(files []string) bool {
	os.rmdir_all(examples_dir) or {}
	os.mkdir_all(examples_dir) or {}
	mut ok := true
	for f in files {
		if !rel(f).starts_with('examples/') || !f.ends_with('.v') {
			continue
		}
		ok = run('build ${rel(f)}', ['-W', '-o', example_binary(f), f]) && ok
	}
	return ok
}

// check_examples_run runs every example that has a `.out` file next to it
// and compares what it prints (stdout and stderr) with that file. Log
// lines lose their timestamp first, and colours and log filters from the
// environment are turned off, so the output is the same on every run.
fn check_examples_run(files []string) bool {
	os.setenv('NO_COLOR', '1', true)
	os.unsetenv('RUST_LOG')
	os.unsetenv('VOLERY_LOG')
	// Unordered systems that log would print in a different order on the
	// multi-threaded executor; examples are compared single-threaded.
	os.setenv('VOLERY_SINGLE_THREADED', '1', true)
	mut ok := true
	for f in files {
		if !rel(f).starts_with('examples/') || !f.ends_with('.v') {
			continue
		}
		expected_file := f.trim_string_right('.v') + '.out'
		if !os.is_file(expected_file) {
			continue
		}
		expected := os.read_file(expected_file) or { '' }
		res := os.execute('${os.quoted_path(example_binary(f))} 2>&1')
		got := normalize_example_output(res.output)
		if res.exit_code != 0 || got != expected.trim_space() {
			eprintln('FAIL run ${rel(f)} (exit ${res.exit_code})\n--- expected (${rel(expected_file)})\n${expected.trim_space()}\n--- got\n${got}')
			ok = false
		}
	}
	return ok
}

// normalize_example_output drops the RFC 3339 timestamp that starts a log
// line (`2026-11-12T15:40:25.439411Z  INFO …` becomes `INFO …`) and trailing
// space.
fn normalize_example_output(out string) string {
	mut lines := []string{}
	for line in out.trim_space().split_into_lines() {
		if line.len > 28 && line[4] == `-` && line[10] == `T` && line.index('Z ') or { -1 } > 0 {
			lines << line.all_after('Z ').trim_left(' ')
		} else {
			lines << line.trim_right(' ')
		}
	}
	return lines.join('\n')
}

fn check_tests(files []string) bool {
	mut dirs := map[string]bool{}
	for f in files {
		if f.ends_with('_test.v') {
			dirs[os.dir(f)] = true
		}
	}
	have_sdl3 := sdl3_installed()
	mut ok := true
	for d, _ in dirs {
		if !have_sdl3 && needs_sdl3(d) {
			// Printed, not silent: CI without SDL3 still runs everything else.
			println('skip test ${rel(d)} (SDL3 not found by pkg-config)')
			continue
		}
		mut args := ['-W']
		if under(d, cc_test_dirs) {
			args << ['-cc', 'cc']
		}
		ok = run('test ${rel(d)}', arrays.concat(args, 'test', d)) && ok
	}
	return ok
}

// cc_test_dirs build their tests with cc rather than V's default tcc. Two
// reasons: the assembly in volery.math.libm only builds with cc (under tcc
// libm falls back to pure V), and V 0.5.2 emits C that tcc rejects for
// method calls on `@[aligned]` structs, after which it regenerates the file
// for cc anyway (every module that imports volery.math compiles those
// structs). Measured on the M4 with VJOBS=10 (T5b): `v -W test math`
// 120 s by default, 72 s with `-cc cc`. A directory's subdirectories count.
// `color`'s palette tests import `volery.color` as a cached module, and only
// a cc build links it the way programs do (T13b found a missing generic
// instance that the default build did not).
const cc_test_dirs = ['math', 'shape', 'curve', 'color']

// no_asm_test_dirs run their tests a second time with
// `-d volery_scalar_math`, so the pure-V fallbacks of every assembly path
// are tested too (roadmap Principle 7, docs/features.md).
const no_asm_test_dirs = ['math', 'shape']

fn check_no_asm_tests(files []string) bool {
	mut dirs := map[string]bool{}
	for f in files {
		if f.ends_with('_test.v') && under(os.dir(f), no_asm_test_dirs) {
			dirs[os.dir(f)] = true
		}
	}
	mut ok := true
	for d, _ in dirs {
		mut args := ['-W', '-d', 'volery_scalar_math']
		if under(d, cc_test_dirs) {
			args << ['-cc', 'cc']
		}
		ok = run('test (no assembly) ${rel(d)}', arrays.concat(args, 'test', d)) && ok
	}
	return ok
}

// under reports whether `dir` is one of `roots` (relative to the repository)
// or inside one.
fn under(dir string, roots []string) bool {
	r := rel(dir)
	for root_dir in roots {
		if r == root_dir || r.starts_with(root_dir + '/') {
			return true
		}
	}
	return false
}

// sdl3_installed reports whether pkg-config finds SDL3 (volery.sys.sdl3
// links it through #pkgconfig). A pkg-config that does not search
// Homebrew's directory gets it added to `PKG_CONFIG_PATH`, for this run and
// the builds it starts.
fn sdl3_installed() bool {
	if os.exec(['pkg-config', '--exists', 'sdl3']).exit_code == 0 {
		return true
	}
	brew := '/opt/homebrew/lib/pkgconfig'
	if os.is_dir(brew) {
		old := os.getenv('PKG_CONFIG_PATH')
		os.setenv('PKG_CONFIG_PATH', if old == '' { brew } else { '${old}:${brew}' }, true)
		return os.exec(['pkg-config', '--exists', 'sdl3']).exit_code == 0
	}
	return false
}

// needs_sdl3 reports whether a test directory is the SDL3 binding or
// imports it.
fn needs_sdl3(dir string) bool {
	if rel(dir) == 'sys/sdl3' {
		return true
	}
	for f in os.ls(dir) or { []string{} } {
		if f.ends_with('.v') {
			text := os.read_file(os.join_path(dir, f)) or { '' }
			if text.contains('import volery.sys.sdl3') {
				return true
			}
		}
	}
	return false
}

fn main() {
	// Do not let ambient compiler flags/root redirects reach the reexec or gates.
	for key in ['VFLAGS', 'VEXE', 'VROOT'] {
		os.unsetenv(key)
	}
	// This must precede every gate (including version/shaders) and child V.
	// A path plus a fully checked receipt, never an environment marker, decides
	// whether this is already the effective compiler.
	effective := toolchain.resolve(root, @VEXE) or {
		eprintln('FAIL toolchain: ${err}')
		exit(1)
	}
	// Also applies while compiling the second checker, before its main runs.
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	if os.real_path(@VEXE) != effective {
		exit(os.system_args([effective, '-nocache', 'run', @FILE]))
	}
	// On macOS, V's driver retries a failed build with an older bundled
	// compiler. That hides regressions, so checks always run without it.
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	// `v test` defaults to 2 parallel jobs here; the math tests (each built
	// with cc, see math/README.md) take 143 s that way and 81 s on 8 jobs
	// (Apple M4, 10 cores). An explicit VJOBS wins.
	if os.getenv('VJOBS') == '' {
		os.setenv('VJOBS', '${runtime.nr_cpus()}', true)
	}
	os.chdir(root)!
	// Sets PKG_CONFIG_PATH before any example that imports volery.sdl builds.
	sdl3_installed()
	files := v_files()
	steps := [
		'version',
		'layout',
		'shaders',
		'imports',
		'format',
		'vet',
		'examples',
		'examples-run',
		'tests',
		'tests-no-asm',
	]
	for step in steps {
		ok := match step {
			'version' { check_version() }
			'layout' { check_layout() }
			// Engine shader variants and shaders/gen/variants.v, which
			// `volery.render` imports (spec §3.5); unchanged ones are skipped.
			'shaders' { run('shaders', ['run', os.join_path(root, 'tools', 'shaders.vsh')]) }
			'imports' { check_imports(files) }
			'format' { check_format(files) }
			'vet' { check_vet(files) }
			'examples' { check_examples(files) }
			'examples-run' { check_examples_run(files) }
			'tests' { check_tests(files) }
			'tests-no-asm' { check_no_asm_tests(files) }
			else { false }
		}
		if !ok {
			eprintln('check failed at step: ${step}')
			exit(1)
		}
		println('ok   ${step}')
	}
	println('all checks passed (${files.len} V files)')
}
