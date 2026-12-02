#!/usr/bin/env -S v run

// check.vsh runs every repository check. Run it before each commit:
//
//   v run tools/check.vsh
//
// Steps: V version pin, layout rules, formatting, vet, compile examples,
// run the examples in `run_examples` (each must exit 0),
// `v -W test` on every directory that has tests, and a second test run with
// `-d volery_scalar_math` (no assembly) for the directories listed in
// `no_asm_test_dirs`. It exits non-zero on the first failing step and prints
// what failed.
import arrays
import crypto.sha256
import os
import runtime
import time
import volery.tools.toolchain

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))

// Directories never scanned: reference checkouts, other tools' worktrees
// (`.delta`), downloads, vendored C
// code, generated files, and test fixtures that are meant to fail.
const skip_dirs = ['.git', '.ref', '.cache', '.claude', '.delta', 'vendor', 'shaders/gen',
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

fn progress(label string) time.StopWatch {
	println('start ${label}')
	return time.new_stopwatch()
}

fn elapsed(label string, watch time.StopWatch) {
	println('time ${label}: ${watch.elapsed().milliseconds()} ms')
}

// timed_run adds per-directory progress to both normal and scalar test runs.
fn timed_run(label string, args []string) bool {
	watch := progress(label)
	ok := run(label, args)
	elapsed(label, watch)
	return ok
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

// owner returns the module a file belongs to: `pkg/render/gpu/a.v` →
// `render`, `internal/sokol_gfx/a.v` → `internal.sokol_gfx`, root files →
// `volery`, other top-level directories (`tools/…`) → their name.
fn owner(path string) string {
	parts := rel(path).split('/')
	if parts.len == 1 {
		return 'volery'
	}
	if parts[0] in ['pkg', 'internal'] && parts.len > 2 {
		return if parts[0] == 'pkg' { parts[1] } else { 'internal.' + parts[1] }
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
			if path.starts_with('volery.internal.') && path !in rules {
				eprintln('FAIL imports: ${r}:${i + 1}: `${path}` is not in the allowlist in docs/modules.md')
				ok = false
				continue
			}
			allowed := rules[path] or { continue }
			if me !in allowed && 'internal.' + path.all_after('volery.internal.') != me {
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
	// recurse into the skipped ones (.cache/, vendor/, testdata/).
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
// the `examples-run` step runs. It is per checkout (a hash of the repository
// path), so checks of two worktrees running at once do not replace each
// other's binaries.
const examples_dir = os.join_path(os.temp_dir(), 'volery_check_examples_${sha256.hexhash(root)[..8]}')

fn example_binary(f string) string {
	return os.join_path(examples_dir, rel(f).replace('/', '_').trim_string_right('.v'))
}

// build_skipped are examples the `examples` step does not build, with the
// reason; examples/EXAMPLES.md lists them too. Remove an entry once it builds.
const build_skipped = {
	'examples/2d/text2d.v': 'reached the 10 GB compile limit before the memory cuts (097d412 reports 4.7 GB since; unverified, Phase 8 T8e-shot)'
}

fn check_examples(files []string) bool {
	os.rmdir_all(examples_dir) or {}
	os.mkdir_all(examples_dir) or {}
	mut ok := true
	for f in files {
		if !rel(f).starts_with('examples/') || !f.ends_with('.v') {
			continue
		}
		if why := build_skipped[rel(f)] {
			println('skip build ${rel(f)}: ${why}')
			continue
		}
		ok = run('build ${rel(f)}', ['-W', '-o', example_binary(f), f]) && ok
	}
	return ok
}

// run_examples are the examples `examples-run` runs: they print and exit by
// themselves (headless, or a scripted session in a window). Each must exit
// with status 0. (Until 2026-11-15 their output was also compared with a
// `.out` file beside each one.)
const run_examples = [
	'examples/app/drag_and_drop.v',
	'examples/app/headless.v',
	'examples/app/plugin.v',
	'examples/app/plugin_group.v',
	'examples/app/settings.v',
	'examples/asset/custom_asset.v',
	'examples/audio/audio.v',
	'examples/async_tasks/async_compute.v',
	'examples/diagnostics/log_diagnostics.v',
	'examples/ecs/change_detection.v',
	'examples/ecs/component_hooks.v',
	'examples/ecs/delayed_commands.v',
	'examples/ecs/ecs_guide.v',
	'examples/ecs/entity_disabling.v',
	'examples/ecs/error_handling.v',
	'examples/ecs/fallible_params.v',
	'examples/ecs/fixed_timestep.v',
	'examples/ecs/hierarchy.v',
	'examples/ecs/immutable_components.v',
	'examples/ecs/message.v',
	'examples/ecs/observers.v',
	'examples/ecs/one_shot_systems.v',
	'examples/ecs/parallel_query.v',
	'examples/ecs/relationships.v',
	'examples/ecs/removal_detection.v',
	'examples/ecs/run_conditions.v',
	'examples/ecs/startup_system.v',
	'examples/ecs/system_param.v',
	'examples/ecs/system_stepping.v',
	'examples/hello_world.v',
	'examples/input/char_input_events.v',
	'examples/input/keyboard_input.v',
	'examples/input/keyboard_input_events.v',
	'examples/input/keyboard_modifiers.v',
	'examples/input/mouse_grab.v',
	'examples/input/mouse_input.v',
	'examples/input/mouse_input_events.v',
	'examples/input/touch_input.v',
	'examples/input/touch_input_events.v',
	'examples/reflection/custom_attributes.v',
	'examples/reflection/dynamic_types.v',
	'examples/reflection/generic_reflection.v',
	'examples/reflection/reflection.v',
	'examples/reflection/reflection_types.v',
	'examples/reflection/serialization.v',
	'examples/reflection/type_data.v',
	'examples/state/computed_states.v',
	'examples/state/custom_transitions.v',
	'examples/state/states.v',
	'examples/state/sub_states.v',
	'examples/timing/time.v',
	'examples/timing/timers.v',
	'examples/timing/virtual_time.v',
	'examples/window/clear_color.v',
	'examples/window/window_settings.v',
]

// check_examples_run runs every example in `run_examples`. Colours and log
// filters from the environment are turned off, and schedules run
// single-threaded, as a reader running them by hand would see them.
fn check_examples_run(files []string) bool {
	// Set for the examples only: the tests after this step need real worker
	// threads (asset lifetime tests block on a worker, and deadlock when
	// spawned work runs inline).
	saved := ['NO_COLOR', 'RUST_LOG', 'VOLERY_LOG', 'VOLERY_SINGLE_THREADED'].map(fn (k string) []string {
		return [k, os.getenv_opt(k) or { '\x00' }]
	})
	defer {
		for kv in saved {
			if kv[1] == '\x00' {
				os.unsetenv(kv[0])
			} else {
				os.setenv(kv[0], kv[1], true)
			}
		}
	}
	os.setenv('NO_COLOR', '1', true)
	os.unsetenv('RUST_LOG')
	os.unsetenv('VOLERY_LOG')
	os.setenv('VOLERY_SINGLE_THREADED', '1', true)
	mut ok := true
	for f in files {
		if rel(f) !in run_examples {
			continue
		}
		res := os.exec([example_binary(f)])
		if res.exit_code != 0 {
			eprintln('FAIL run ${rel(f)} (exit ${res.exit_code})\n${res.output.trim_space()}')
			ok = false
		}
	}
	return ok
}

// Tests build with -nocache: V's module cache, shared by the test programs
// `v test` builds in parallel, can keep an object of a module (`app`) that
// lacks a generic instance another program needs, and every later build then
// fails to link (`_ecs__World_app__MainScheduleOrder__resource`). Seen with
// the pinned V with and without tools/compiler-patches (PATCHES.md).
fn check_tests(files []string, have_sdl3 bool) bool {
	dirs := test_files_by_dir(files, [])
	mut ok := true
	for d, tests in dirs {
		if !have_sdl3 && needs_sdl3(d) {
			// Printed, not silent: CI without SDL3 still runs everything else.
			println('skip test ${rel(d)} (no SDL3)')
			continue
		}
		mut args := ['-W', '-nocache']
		if under(d, cc_test_dirs) {
			args << ['-cc', 'cc']
		}
		ok = timed_run('test ${rel(d)}', arrays.concat(arrays.concat(args, 'test'), ...tests)) && ok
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
const cc_test_dirs = ['pkg/math', 'pkg/shape', 'pkg/curve', 'pkg/color']

// no_asm_test_dirs run their tests a second time with
// `-d volery_scalar_math`, so the pure-V fallbacks of every assembly path
// are tested too (roadmap Principle 7, docs/features.md).
const no_asm_test_dirs = ['pkg/math', 'pkg/shape']

fn check_no_asm_tests(files []string) bool {
	dirs := test_files_by_dir(files, no_asm_test_dirs)
	mut ok := true
	for d, tests in dirs {
		mut args := ['-W', '-nocache', '-d', 'volery_scalar_math']
		if under(d, cc_test_dirs) {
			args << ['-cc', 'cc']
		}
		ok = timed_run('test (no assembly) ${rel(d)}', arrays.concat(arrays.concat(args,
			'test'), ...tests)) && ok
	}
	return ok
}

// test_files_by_dir groups the `_test.v` files by directory (only those under
// `roots`, unless it is empty). Each directory's own files are passed to
// `v test` rather than the directory: `v test <dir>` recurses, so a parent
// such as pkg/shader would re-run every subdirectory's tests (the 30-minute
// pkg/shader/build variant test ran twice per check).
fn test_files_by_dir(files []string, roots []string) map[string][]string {
	mut dirs := map[string][]string{}
	for f in files {
		if f.ends_with('_test.v') && (roots.len == 0 || under(os.dir(f), roots)) {
			dirs[os.dir(f)] << f
		}
	}
	return dirs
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

// sdl3_installed reports whether SDL3 is there for volery.internal.sdl3: the
// pinned SDL3 in vendor/bin/sdl3, downloaded (macOS, Windows) or built from
// vendor/SDL (Linux) here if missing (tools/deps.vsh).
fn sdl3_installed() bool {
	res := os.exec([@VEXE, 'run', os.join_path(root, 'tools', 'deps.vsh'), '--sdl3-path'])
	if res.exit_code != 0 {
		eprintln('tools/deps.vsh --sdl3-path failed:\n${res.output}')
	}
	return res.exit_code == 0
}

// needs_sdl3 reports whether a test directory is the SDL3 binding or
// imports it.
fn needs_sdl3(dir string) bool {
	if rel(dir) == 'internal/sdl3' {
		return true
	}
	for f in os.ls(dir) or { []string{} } {
		if f.ends_with('.v') {
			text := os.read_file(os.join_path(dir, f)) or { '' }
			if text.contains('import volery.internal.sdl3') {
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
	toolchain_watch := progress('toolchain')
	effective := toolchain.resolve(root, @VEXE) or {
		eprintln('FAIL toolchain: ${err}')
		elapsed('toolchain', toolchain_watch)
		exit(1)
	}
	elapsed('toolchain', toolchain_watch)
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
	// Fetches or builds SDL3 before any example that imports volery.sdl
	// builds.
	sdl3_watch := progress('deps SDL3')
	have_sdl3 := sdl3_installed()
	elapsed('deps SDL3', sdl3_watch)
	// volery.internal.wuffs, volery.internal.stb_vorbis, volery.internal.glslang
	// and volery.internal.spirv_cross link objects and libraries built by
	// tools/deps.vsh (the SPIR-V libraries take a few minutes the first time).
	wuffs_watch := progress('deps Wuffs, stb_vorbis, SPIR-V, text')
	wuffs_res := os.exec([@VEXE, 'run', os.join_path(root, 'tools', 'deps.vsh'), '--wuffs',
		'--stb-vorbis', '--spirv', '--text'])
	elapsed('deps Wuffs, stb_vorbis, SPIR-V, text', wuffs_watch)
	if wuffs_res.exit_code != 0 {
		eprintln('FAIL deps: tools/deps.vsh --wuffs --stb-vorbis --spirv --text:\n${wuffs_res.output}')
		exit(1)
	}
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
		watch := progress(step)
		ok := match step {
			'version' { check_version() }
			'layout' { check_layout() }
			// The shader variant tables (shaders/gen/variants.v, which
			// `volery.render` imports, and the examples'); variants are
			// compiled at run time (runtime shader compilation plan, S5–S6).
			'shaders' { run('shaders', ['run', os.join_path(root, 'tools', 'shaders.vsh')]) }
			'imports' { check_imports(files) }
			'format' { check_format(files) }
			'vet' { check_vet(files) }
			'examples' { check_examples(files) }
			'examples-run' { check_examples_run(files) }
			'tests' { check_tests(files, have_sdl3) }
			'tests-no-asm' { check_no_asm_tests(files) }
			else { false }
		}
		elapsed(step, watch)
		if !ok {
			eprintln('check failed at step: ${step}')
			exit(1)
		}
		println('ok   ${step}')
	}
	println('all checks passed (${files.len} V files)')
}
