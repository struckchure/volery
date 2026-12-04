#!/usr/bin/env -S v run

// check.vsh runs every repository check. Run it before each commit:
//
//   v run tools/check.vsh
//
// Steps: V version pin, layout rules, formatting, vet, build the examples
// related to the changes (`check_examples`; examples are never run here),
// `v -W test` on every directory that has tests, and a second test run with
// `-d volery_scalar_math` (no assembly) for the directories listed in
// `no_asm_test_dirs`. It exits non-zero on the first failing step and prints
// what failed.
import arrays
import crypto.sha256
import os
import runtime
import time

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

// vvm_compiler asks vvm (github.com/struckchure/vvm) for this checkout's V:
// the commit in .v-version with .v-patches/ applied, built first when it is
// missing or out of date. `--strict` refuses one with unsaved source edits.
fn vvm_compiler() !string {
	vvm := os.getenv_opt('VVM') or {
		os.find_abs_path_of_executable('vvm') or {
			return error('vvm is not on PATH; install it (README, step 2) or set VVM')
		}
	}
	res := os.exec([vvm, 'which', '--strict'])
	if res.exit_code != 0 {
		return error(res.output.trim_space())
	}
	// vvm reports on stderr; the path is the last line.
	lines := res.output.trim_space().split_into_lines()
	path := if lines.len > 0 { lines.last().trim_space() } else { '' }
	if path == '' || !os.is_file(path) {
		return error('`vvm which --strict` printed no compiler:\n${res.output.trim_space()}')
	}
	return os.real_path(path)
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

// examples_dir holds the example binaries the `examples` step builds. It is
// per checkout (a hash of the repository path), so checks of two worktrees
// running at once do not replace each other's binaries.
const examples_dir = os.join_path(os.temp_dir(), 'volery_check_examples_${sha256.hexhash(root)[..8]}')

fn example_binary(f string) string {
	return os.join_path(examples_dir, rel(f).replace('/', '_').trim_string_right('.v'))
}

// build_skipped are examples the `examples` step does not build, with the
// reason; examples/EXAMPLES.md lists them too. Remove an entry once it builds.
const build_skipped = {
	'examples/2d/text2d.v': 'reached the 10 GB compile limit before the memory cuts (097d412 reports 4.7 GB since; unverified, Phase 8 T8e-shot)'
}

// feature_examples maps an engine package to the examples of its feature, for
// packages whose examples are not in `examples/<package>/` (that directory is
// used when it exists). A package in neither builds no example: its tests
// cover it. Entries are directories or single files under `examples/`.
const feature_examples = {
	'anti_alias':         ['examples/3d/anti_aliasing.v', 'examples/3d/tonemapping.v']
	'camera_controller':  ['examples/camera']
	'diagnostic':         ['examples/diagnostics']
	'environment':        ['examples/3d', 'examples/testbed/3d.v']
	'environment_render': ['examples/3d', 'examples/testbed/3d.v']
	'gizmos_render':      ['examples/gizmos']
	'gltf_scene':         ['examples/gltf']
	'light':              ['examples/3d']
	'light_gizmos':       ['examples/gizmos/light_gizmos.v']
	'mesh':               ['examples/2d/2d_shapes.v', 'examples/2d/mesh2d.v']
	'pbr':                ['examples/3d', 'examples/testbed/3d.v']
	'post_process':       ['examples/3d/tonemapping.v', 'examples/3d/post_processing.v',
		'examples/3d/color_grading.v', 'examples/3d/depth_of_field.v', 'examples/3d/motion_blur.v',
		'examples/3d/auto_exposure.v']
	'reflect':            ['examples/reflection']
	'shader':             ['examples/shader', 'examples/shader_advanced']
	'shape':              ['examples/2d/2d_shapes.v']
	'sprite':             ['examples/2d/sprites.v']
	'sprite_render':      ['examples/2d/sprites.v', 'examples/2d/color_material.v',
		'examples/2d/mesh2d.v', 'examples/2d/text2d.v']
	'tasks':              ['examples/async_tasks']
	'text':               ['examples/ui/text.v', 'examples/ui/generic_font_families.v',
		'examples/2d/text2d.v']
	'time':               ['examples/timing']
	'ui_render':          ['examples/ui']
}

// changed_files lists the files changed since the base (`VOLERY_CHECK_BASE`,
// else the merge base with origin/main, else HEAD), including uncommitted and
// untracked files, relative to the repository.
fn changed_files() []string {
	mut base_ref := os.getenv('VOLERY_CHECK_BASE')
	if base_ref == '' {
		mb := os.exec(['git', '-C', root, 'merge-base', 'HEAD', 'origin/main'])
		base_ref = if mb.exit_code == 0 { mb.output.trim_space() } else { 'HEAD' }
	}
	mut out := []string{}
	for args in [['git', '-C', root, 'diff', '--name-only', base_ref],
		['git', '-C', root, 'ls-files', '--others', '--exclude-standard']] {
		res := os.exec(args)
		if res.exit_code != 0 {
			eprintln('cannot list changed files (${args.join(' ')}): ${res.output.trim_space()}')
			continue
		}
		for line in res.output.split_into_lines() {
			if line != '' && line !in out {
				out << line
			}
		}
	}
	return out
}

// related_examples returns the examples (relative paths) related to the
// changed files: an example whose own file or CI config / reference changed,
// and the examples of each changed engine package's feature.
fn related_examples(examples []string, changed []string) []string {
	mut roots := []string{}
	for c in changed {
		if c.starts_with('examples/') && c.ends_with('.v') {
			roots << c
		} else if c.starts_with('examples/ci/') {
			// examples/ci/<name>.ron and examples/ci/reference/<name>.png
			name := os.file_name(c).all_before('.')
			for e in examples {
				if os.file_name(e) == '${name}.v' {
					roots << e
				}
			}
		} else if c.starts_with('pkg/') {
			pkg := c.all_after('pkg/').all_before('/')
			if pkg in feature_examples {
				roots << feature_examples[pkg]
			} else if os.is_dir(os.join_path(root, 'examples', pkg)) {
				roots << 'examples/${pkg}'
			}
		}
	}
	return examples.filter(fn [roots] (e string) bool {
		return roots.any(e == it || e.starts_with(it + '/'))
	})
}

// check_examples builds the examples related to the changes (see
// related_examples); `VOLERY_CHECK_EXAMPLES=all` builds every example. Examples
// are not run here: they are not test cases. Package behaviour is covered by
// `v test`, and rendered output by tools/screenshots.vsh.
fn check_examples(files []string) bool {
	os.rmdir_all(examples_dir) or {}
	os.mkdir_all(examples_dir) or {}
	all := files.map(rel(it)).filter(it.starts_with('examples/') && it.ends_with('.v'))
	selected := if os.getenv('VOLERY_CHECK_EXAMPLES') == 'all' {
		all
	} else {
		related_examples(all, changed_files())
	}
	println('building ${selected.len} of ${all.len} examples (related to the changes; VOLERY_CHECK_EXAMPLES=all builds every one)')
	mut ok := true
	for f in selected {
		if why := build_skipped[f] {
			println('skip build ${f}: ${why}')
			continue
		}
		ok = run('build ${f}', ['-W', '-o', example_binary(f), os.join_path(root, f)]) && ok
	}
	return ok
}

// gb_per_test_job is the memory budgeted per parallel test build. Engine test
// builds peak at 1–4 GB, and the machine must stay usable while the check
// runs, so each job gets 8 GB of installed memory (half for the build, half
// left to the rest of the machine).
const gb_per_test_job = 8

// test_jobs is how many test programs build in parallel: one per
// `gb_per_test_job` of installed memory, at least 1, at most one per core.
// One per core swapped a 16 GB Mac for hours (ten builds of 1–2 GB each:
// `pkg/ecs` took 32 minutes instead of a few); it gets 2. The math tests
// (each built with cc, see math/README.md) take 143 s on 2 jobs and 81 s on
// 8 (Apple M4, 10 cores).
fn test_jobs() int {
	total := runtime.total_memory() or { return 1 }
	jobs := int(u64(total) / (u64(gb_per_test_job) << 30))
	if jobs < 1 {
		return 1
	}
	return if jobs > runtime.nr_cpus() { runtime.nr_cpus() } else { jobs }
}

// Tests build with -nocache: V's module cache, shared by the test programs
// `v test` builds in parallel, can keep an object of a module (`app`) that
// lacks a generic instance another program needs, and every later build then
// fails to link (`_ecs__World_app__MainScheduleOrder__resource`). Seen with
// the pinned V with and without .v-patches/ (PATCHES.md).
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
	// This must precede every gate (including shaders) and child V: all of
	// them run on the pinned, patched V that vvm builds, never another one.
	toolchain_watch := progress('toolchain')
	effective := vvm_compiler() or {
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
	// Parallel test builds, as many as memory affords (`test_jobs`). An
	// explicit VJOBS wins.
	if os.getenv('VJOBS') == '' {
		os.setenv('VJOBS', '${test_jobs()}', true)
	}
	// Since the 8f7ab54 pin, `v test` builds up to 32 test files of a folder
	// as one program. Its compile time grows faster than the files' size:
	// four pkg/ui/layout fixture files take 52 s batched against about 4 s
	// each alone, and the folder's 28 did not finish in 44 minutes. Build
	// each test file on its own, as on the earlier pin. An explicit value wins.
	if os.getenv('VTEST_NO_BATCH') == '' {
		os.setenv('VTEST_NO_BATCH', '1', true)
	}
	os.chdir(root)!
	// Fetches or builds SDL3 before any example that imports volery.sdl
	// builds.
	sdl3_watch := progress('deps SDL3')
	have_sdl3 := sdl3_installed()
	elapsed('deps SDL3', sdl3_watch)
	// volery.internal.wuffs, volery.internal.stb_vorbis, volery.internal.dr_wav,
	// volery.internal.glslang and volery.internal.spirv_cross link objects and libraries built by
	// tools/deps.vsh (the SPIR-V libraries take a few minutes the first time).
	wuffs_watch := progress('deps Wuffs, stb_vorbis, dr_wav, SPIR-V, text')
	wuffs_res := os.exec([@VEXE, 'run', os.join_path(root, 'tools', 'deps.vsh'), '--wuffs',
		'--stb-vorbis', '--dr-wav', '--spirv', '--text'])
	elapsed('deps Wuffs, stb_vorbis, dr_wav, SPIR-V, text', wuffs_watch)
	if wuffs_res.exit_code != 0 {
		eprintln('FAIL deps: tools/deps.vsh --wuffs --stb-vorbis --dr-wav --spirv --text:\n${wuffs_res.output}')
		exit(1)
	}
	files := v_files()
	steps := [
		'layout',
		'shaders',
		'imports',
		'format',
		'vet',
		'examples',
		'tests',
		'tests-no-asm',
	]
	for step in steps {
		watch := progress(step)
		ok := match step {
			'layout' { check_layout() }
			// The shader variant tables (shaders/gen/variants.v, which
			// `volery.render` imports, and the examples'); variants are
			// compiled at run time (runtime shader compilation plan, S5–S6).
			'shaders' { run('shaders', ['run', os.join_path(root, 'tools', 'shaders.vsh')]) }
			'imports' { check_imports(files) }
			'format' { check_format(files) }
			'vet' { check_vet(files) }
			'examples' { check_examples(files) }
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
