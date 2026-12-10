#!/usr/bin/env -S v run

// bench.vsh builds a benchmark suite with -prod and runs it:
//
//   v run tools/bench.vsh ecs                # default sizes
//   v run tools/bench.vsh ecs 10000          # iter_simple at 10k entities only
//
// Suites: ecs (ecs/bench, Phase 2), ecs-gc (ecs/bench/gc_stress.v, T14b:
// built with each `-gc` mode), ecs-spike (spikes/ecs/bench, Phase 0), math (math/bench/math.v, T5b: the spec §6
// set, SIMD-layout types against the generic f32 types), math-spike
// (math/bench, T1), math-asm
// (math/bench/asm.v, T5a: built twice, with assembly and with
// `-d volery_scalar_math`), shape (shape/bench/raycast.v, T17: the `Aabb3d`
// ray slab test, built with and without assembly). Every suite builds with `-prod -nocache`. The
// binaries go to .cache/bench/.
//
// The `examples` suite (PF3) measures window examples instead: per example
// the build time and peak memory (`v -o`, under `/usr/bin/time`), then a
// run in the bench mode (`VOLERY_BENCH_SECS`, see examples/README.md) with
// its fps, work time per frame, peak memory and CPU time:
//
//   v run tools/bench.vsh examples                  # examples/3d and examples/2d
//   v run tools/bench.vsh examples 3d_scene 2d/mesh2d
//   v run tools/bench.vsh examples --prod --secs 8 --warmup 5
//   v run tools/bench.vsh examples --bevy .ref/bevy-bench 3d_scene
//
//   --prod             optimised builds (`v -prod`; `cargo --release` for Bevy)
//   --secs N           seconds measured per run (default 8)
//   --warmup N         warm-up seconds before measuring (default 5)
//   --no-build         reuse the binaries of an earlier run
//   --no-run           build only
//   --bevy PATH        also the Bevy example of the same name, from a Bevy
//                      checkout carrying the bench patch (BENCH_SECS,
//                      BENCH_WARMUP, BENCH_WINDOW=WxH, `BENCH_FPS` line).
//                      Built with the union of the required features of
//                      every example here that has a Bevy twin, plus
//                      bevy_ci_testing, so the feature set and the cargo
//                      cache stay the same across selections. The build
//                      time is a rebuild after touching the example.
//   --build-prefix CMD, --run-prefix CMD
//                      run builds / measured runs under CMD (split on
//                      spaces), e.g. a machine-wide build limiter
//
// Results: build/bench/<stamp>.jsonl (one JSON object per build or run)
// and build/bench/<stamp>.md (a table, also printed). Binaries go to
// build/bench/bin/. Runs open windows; keep the machine otherwise idle for
// fps numbers. Memory and CPU come from `/usr/bin/time -l` (macOS) or `-v`
// (Linux, untested).
import os
import json2
import time

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))

const suites = {
	'ecs':        'pkg/ecs/bench/main.v'
	'ecs-gc':     'pkg/ecs/bench/gc_stress.v'
	'ecs-spike':  'spikes/ecs/bench/main.v'
	'math-spike': 'pkg/math/bench/generic_spike.v'
	'math-asm':   'pkg/math/bench/asm.v'
	'math':       'pkg/math/bench/math.v'
	'shape':      'pkg/shape/bench/raycast.v'
}

// Suites built and run once per flag set.
const variants = {
	'ecs-gc':   [['-gc', 'boehm_full_opt'], ['-gc', 'boehm_incr_opt']]
	'math-asm': [[]string{}, ['-d', 'volery_scalar_math']]
	'shape':    [[]string{}, ['-d', 'volery_scalar_math']]
}

fn main() {
	if os.args.len >= 2 && os.args[1] == 'examples' {
		bench_examples(os.args[2..])
		return
	}
	if os.args.len < 2 || os.args[1] !in suites {
		eprintln('usage: v run tools/bench.vsh <suite> [args...]; suites: ${suites.keys()}, examples')
		exit(2)
	}
	suite := os.args[1]
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	out_dir := os.join_path(root, '.cache', 'bench')
	os.mkdir_all(out_dir)!
	src := os.join_path(root, suites[suite])
	flag_sets := variants[suite] or { [[]string{}] }
	for i, flags in flag_sets {
		bin := os.join_path(out_dir, if i == 0 { suite } else { '${suite}-${i}' })
		// -nocache: V's module cache compiles imported modules to separate
		// objects, so nothing from `volery.math` (except generic instances)
		// or `libm` can be inlined into the benchmark; see math/README.md.
		mut cmd := [@VEXE, '-prod', '-nocache']
		cmd << flags
		cmd << ['-o', bin, src]
		build := os.exec(cmd)
		if build.exit_code != 0 {
			eprintln(build.output)
			exit(1)
		}
		if flags.len > 0 || i > 0 {
			println('--- ${flags.join(' ')}')
		}
		mut args := [bin]
		args << os.args[2..]
		res := os.exec(args)
		print(res.output)
		if res.exit_code != 0 {
			exit(res.exit_code)
		}
	}
}

// --- examples (PF3) ---

struct ExampleOpts {
mut:
	prod         bool
	secs         f64  = 8
	warmup       f64  = 5
	build        bool = true
	run          bool = true
	bevy         string
	build_prefix []string
	run_prefix   []string
	names        []string
}

struct Example {
	dir  string // '3d' or '2d'
	name string
}

fn (e Example) id() string {
	return '${e.dir}/${e.name}'
}

// BenchRecord is one JSON line: a build or a run of one example. -1 is an
// unknown memory or CPU value (no `/usr/bin/time`, or the run was killed).
struct BenchRecord {
mut:
	engine       string // volery or bevy
	example      string
	kind         string // build or run
	prod         bool
	ok           bool
	secs         f64 // build: wall seconds; run: measured seconds
	first_secs   f64 // bevy build: the first build, before the touch
	rss_mb       f64
	footprint_mb f64
	cpu_secs     f64 // user + sys of the whole process (warm-up included)
	wall_secs    f64
	fps          f64
	frames       int
	wait_secs    f64
	frame_ms     f64
	work_ms      f64
	window       string
	error        string
	at           string
}

struct Timed {
	secs      f64
	code      int
	out       string
	timed_out bool
}

struct Usage {
mut:
	real         f64 = -1
	rss_mb       f64 = -1
	footprint_mb f64 = -1
	cpu_secs     f64 = -1
}

fn bench_examples(args []string) {
	mut o := ExampleOpts{}
	mut i := 0
	for i < args.len {
		a := args[i]
		match a {
			'--prod' {
				o.prod = true
			}
			'--no-build' {
				o.build = false
			}
			'--no-run' {
				o.run = false
			}
			'--secs', '--warmup', '--bevy', '--build-prefix', '--run-prefix' {
				if i + 1 >= args.len {
					eprintln('${a} needs a value')
					exit(2)
				}
				i++
				v := args[i]
				match a {
					'--secs' { o.secs = v.f64() }
					'--warmup' { o.warmup = v.f64() }
					'--bevy' { o.bevy = os.real_path(v) }
					'--build-prefix' { o.build_prefix = v.fields() }
					else { o.run_prefix = v.fields() }
				}
			}
			else {
				if a.starts_with('-') {
					eprintln('unknown option ${a}')
					exit(2)
				}
				o.names << a.trim_string_right('.v')
			}
		}
		i++
	}
	if o.secs <= 0 {
		eprintln('--secs must be positive')
		exit(2)
	}
	all := list_examples()
	mut todo := []Example{}
	for e in all {
		if o.names.len == 0 || e.name in o.names || e.id() in o.names {
			todo << e
		}
	}
	for n in o.names {
		if !all.any(it.name == n || it.id() == n) {
			eprintln('no example ${n} in examples/3d or examples/2d')
			exit(2)
		}
	}
	out_dir := os.join_path(root, 'build', 'bench')
	bin_dir := os.join_path(out_dir, 'bin')
	os.mkdir_all(bin_dir) or { panic(err) }
	stamp := time.now().custom_format('YYYY-MM-DD-HHmmss')
	jsonl := os.join_path(out_dir, '${stamp}.jsonl')
	mut features := ''
	if o.bevy != '' {
		features = bevy_features(o.bevy, all)
		println('bevy features: ${features}')
	}
	mut records := []BenchRecord{}
	for e in todo {
		println('== ${e.id()}')
		mut rs := []BenchRecord{}
		bin := os.join_path(bin_dir, '${e.dir}-${e.name}' + if o.prod { '-prod' } else { '' })
		if o.build {
			rs << volery_build(o, e, bin)
		}
		if o.run && os.exists(bin) {
			rs << volery_run(o, e, bin)
		}
		if o.bevy != '' && os.exists(os.join_path(o.bevy, 'examples', e.dir, '${e.name}.rs')) {
			bbin := os.join_path(o.bevy, 'target', if o.prod { 'release' } else { 'debug' },
				'examples', e.name)
			if o.build {
				rs << bevy_build(o, e, features)
			}
			if o.run && os.exists(bbin) {
				rs << bevy_run(o, e, bbin, out_dir)
			}
		}
		for r in rs {
			line := json2.encode(r, escape_unicode: true, time_as_unix: true)
			println(line)
			os.write_file(jsonl, (os.read_file(jsonl) or { '' }) + line + '\n') or { panic(err) }
		}
		records << rs
	}
	table := markdown_table(o, todo, records)
	md := os.join_path(out_dir, '${stamp}.md')
	os.write_file(md, table) or { panic(err) }
	println('')
	print(table)
	println('\nwrote ${jsonl} and ${md}')
}

fn list_examples() []Example {
	mut out := []Example{}
	for d in ['3d', '2d'] {
		mut files := os.ls(os.join_path(root, 'examples', d)) or { [] }
		files.sort()
		for f in files {
			if f.ends_with('.v') && !f.ends_with('_test.v') {
				out << Example{d, f.all_before_last('.v')}
			}
		}
	}
	return out
}

// window_size is the size the example asks for, so the Bevy twin opens the
// same window (BENCH_WINDOW); Bevy's default otherwise.
fn window_size(e Example) string {
	src := os.read_file(os.join_path(root, 'examples', e.dir, '${e.name}.v')) or { '' }
	key := 'WindowResolution.new('
	idx := src.index(key) or { return '1280x720' }
	args := src[idx + key.len..].all_before(')').split(',')
	if args.len != 2 {
		return '1280x720'
	}
	w := args[0].trim_space().int()
	h := args[1].trim_space().int()
	return if w > 0 && h > 0 { '${w}x${h}' } else { '1280x720' }
}

fn time_cmd() []string {
	if !os.exists('/usr/bin/time') {
		return []
	}
	$if macos {
		return ['/usr/bin/time', '-l']
	}
	return ['/usr/bin/time', '-v']
}

fn now_hms() string {
	return time.now().hhmmss()
}

// run_timed runs `cmd` in `cwd` with `env` added, output (stdout and
// stderr) to `log_path`, killing its process group after `timeout` seconds.
fn run_timed(cmd []string, cwd string, env map[string]string, timeout f64, log_path string) Timed {
	mut e := os.environ()
	for k, v in env {
		e[k] = v
	}
	mut p := os.new_process('/bin/sh')
	mut sh_args := ['-c', 'exec "\$@" > ${os.quoted_path(log_path)} 2>&1', 'sh']
	sh_args << cmd
	p.set_args(sh_args)
	p.set_work_folder(cwd)
	p.set_environment(e)
	p.use_pgroup = true
	sw := time.new_stopwatch()
	p.run()
	mut timed_out := false
	for p.is_alive() {
		if sw.elapsed().seconds() > timeout {
			p.signal_pgkill()
			timed_out = true
			break
		}
		time.sleep(50 * time.millisecond)
	}
	p.wait()
	secs := sw.elapsed().seconds()
	code := p.code
	p.close()
	return Timed{
		secs:      secs
		code:      code
		out:       os.read_file(log_path) or { '' }
		timed_out: timed_out
	}
}

// parse_usage reads `/usr/bin/time -l` (macOS) or `-v` (GNU) output.
fn parse_usage(out string) Usage {
	mut u := Usage{}
	mut user := -1.0
	mut sys := -1.0
	for raw in out.split_into_lines() {
		l := raw.trim_space()
		f := l.fields()
		if l.ends_with('maximum resident set size') && f.len > 0 {
			u.rss_mb = f[0].f64() / 1048576
		} else if l.ends_with('peak memory footprint') && f.len > 0 {
			u.footprint_mb = f[0].f64() / 1048576
		} else if f.len >= 6 && f[1] == 'real' && f[3] == 'user' && f[5] == 'sys' {
			u.real = f[0].f64()
			user = f[2].f64()
			sys = f[4].f64()
		} else if l.starts_with('Maximum resident set size (kbytes):') {
			u.rss_mb = l.all_after_last(':').trim_space().f64() / 1024
		} else if l.starts_with('User time (seconds):') {
			user = l.all_after_last(':').trim_space().f64()
		} else if l.starts_with('System time (seconds):') {
			sys = l.all_after_last(':').trim_space().f64()
		} else if l.starts_with('Elapsed (wall clock) time') {
			// h:mm:ss or m:ss.ss
			parts := l.all_after('): ').split(':')
			mut s := 0.0
			for p in parts {
				s = s * 60 + p.f64()
			}
			u.real = s
		}
	}
	if user >= 0 && sys >= 0 {
		u.cpu_secs = user + sys
	}
	return u
}

fn tail(s string, n int) string {
	return if s.len > n { s[s.len - n..] } else { s }
}

// run_timeout is how long a measured run may take: the bench time plus
// `startup` seconds, plus an hour when a run prefix may first wait for the
// machine (a limiter that waits for other builds).
fn run_timeout(o ExampleOpts, startup f64) f64 {
	return o.secs + o.warmup + startup + if o.run_prefix.len > 0 { 3600.0 } else { 0.0 }
}

fn round2(x f64) f64 {
	return f64(i64(x * 100 + if x < 0 { -0.5 } else { 0.5 })) / 100
}

fn base_record(engine string, kind string, o ExampleOpts, e Example) BenchRecord {
	return BenchRecord{
		engine:  engine
		example: e.id()
		kind:    kind
		prod:    o.prod
		at:      now_hms()
	}
}

fn apply_usage(mut r BenchRecord, u Usage) {
	r.rss_mb = round2(u.rss_mb)
	r.footprint_mb = round2(u.footprint_mb)
	r.cpu_secs = round2(u.cpu_secs)
}

fn volery_build(o ExampleOpts, e Example, bin string) BenchRecord {
	mut cmd := o.build_prefix.clone()
	cmd << time_cmd()
	cmd << @VEXE
	if o.prod {
		cmd << '-prod'
	}
	cmd << ['-o', bin, os.join_path('examples', e.dir, '${e.name}.v')]
	t := run_timed(cmd, root, {}, 1800, bin + '.build.log')
	u := parse_usage(t.out)
	mut r := base_record('volery', 'build', o, e)
	r.ok = t.code == 0 && !t.timed_out
	r.secs = round2(if u.real >= 0 { u.real } else { t.secs })
	r.wall_secs = round2(t.secs)
	apply_usage(mut r, u)
	if !r.ok {
		r.error = if t.timed_out { 'timeout' } else { tail(t.out, 600) }
	}
	return r
}

fn volery_run(o ExampleOpts, e Example, bin string) BenchRecord {
	mut cmd := o.run_prefix.clone()
	cmd << time_cmd()
	cmd << bin
	env := {
		'VOLERY_BENCH_SECS':   '${o.secs}'
		'VOLERY_BENCH_WARMUP': '${o.warmup}'
	}
	t := run_timed(cmd, root, env, run_timeout(o, 90), bin + '.run.log')
	mut r := base_record('volery', 'run', o, e)
	r.window = window_size(e)
	r.wall_secs = round2(t.secs)
	apply_usage(mut r, parse_usage(t.out))
	mut kv := map[string]string{}
	for l in t.out.split_into_lines() {
		if l.starts_with('VOLERY_BENCH ') {
			for f in l.fields()[1..] {
				kv[f.all_before('=')] = f.all_after('=')
			}
		}
	}
	if 'fps' in kv && t.code == 0 {
		r.ok = true
		r.fps = kv['fps'].f64()
		r.frames = kv['frames'].int()
		r.secs = kv['secs'].f64()
		r.wait_secs = kv['wait_secs'].f64()
		r.frame_ms = kv['frame_ms'].f64()
		r.work_ms = kv['work_ms'].f64()
	} else {
		r.error = if t.timed_out {
			'timeout'
		} else if 'aborted' in kv {
			'aborted by the app (${kv['measured_frames']} frames measured)'
		} else {
			'exit ${t.code}: ${tail(t.out, 600)}'
		}
	}
	return r
}

fn cargo() string {
	if p := os.find_abs_path_of_executable('cargo') {
		return p
	}
	return os.join_path(os.home_dir(), '.cargo', 'bin', 'cargo')
}

// bevy_features is the union of the Cargo `required-features` of every
// example here with a Bevy twin, plus bevy_ci_testing (it carries the
// bench patch's frame counter).
fn bevy_features(bevy string, all []Example) string {
	want := all.map(it.name)
	toml := os.read_file(os.join_path(bevy, 'Cargo.toml')) or {
		eprintln('no Cargo.toml in ${bevy}')
		exit(2)
	}
	mut feats := ['bevy_ci_testing']
	mut in_example := false
	mut name := ''
	mut collecting := false
	mut acc := ''
	for raw in toml.split_into_lines() {
		l := raw.trim_space()
		if collecting {
			acc += l
			if l.contains(']') {
				collecting = false
				add_features(mut feats, acc, name, want)
			}
			continue
		}
		if l.starts_with('[') {
			in_example = l == '[[example]]'
			name = ''
			continue
		}
		if !in_example {
			continue
		}
		if l.starts_with('name') && l.contains('=') {
			name = l.all_after('=').trim_space().trim('"')
		} else if l.starts_with('required-features') {
			acc = l.all_after('=')
			if acc.contains(']') {
				add_features(mut feats, acc, name, want)
			} else {
				collecting = true
			}
		}
	}
	feats.sort()
	return feats.join(',')
}

fn add_features(mut feats []string, list string, name string, want []string) {
	if name !in want {
		return
	}
	for part in list.all_after('[').all_before(']').split(',') {
		f := part.trim_space().trim('"')
		if f != '' && f !in feats {
			feats << f
		}
	}
}

fn bevy_build(o ExampleOpts, e Example, features string) BenchRecord {
	mut cmd := [cargo(), 'build', '--example', e.name, '--features', features]
	if o.prod {
		cmd << '--release'
	}
	log_path := os.join_path(root, 'build', 'bench', 'bin', 'bevy-${e.dir}-${e.name}.build.log')
	mut r := base_record('bevy', 'build', o, e)
	// First bring the example up to date (may rebuild Bevy itself), then
	// time a rebuild after touching only the example.
	mut first_cmd := o.build_prefix.clone()
	first_cmd << cmd
	first := run_timed(first_cmd, o.bevy, {}, 7200, log_path)
	r.first_secs = round2(first.secs)
	if first.code != 0 || first.timed_out {
		r.error = if first.timed_out { 'timeout' } else { tail(first.out, 600) }
		return r
	}
	now := time.now().unix()
	os.utime(os.join_path(o.bevy, 'examples', e.dir, '${e.name}.rs'), now, now) or {}
	mut timed_cmd := o.build_prefix.clone()
	timed_cmd << time_cmd()
	timed_cmd << cmd
	t := run_timed(timed_cmd, o.bevy, {}, 7200, log_path)
	u := parse_usage(t.out)
	r.ok = t.code == 0 && !t.timed_out
	r.secs = round2(if u.real >= 0 { u.real } else { t.secs })
	r.wall_secs = round2(t.secs)
	apply_usage(mut r, u)
	if !r.ok {
		r.error = if t.timed_out { 'timeout' } else { tail(t.out, 600) }
	}
	return r
}

fn bevy_run(o ExampleOpts, e Example, bin string, out_dir string) BenchRecord {
	mut cmd := o.run_prefix.clone()
	cmd << time_cmd()
	cmd << bin
	size := window_size(e)
	env := {
		'BENCH_SECS':        '${o.secs}'
		'BENCH_WARMUP':      '${o.warmup}'
		'BENCH_WINDOW':      size
		// A missing file: bevy_ci_testing then runs with an empty config,
		// so it neither takes screenshots nor exits early.
		'CI_TESTING_CONFIG': os.join_path(out_dir, 'no-ci-config.ron')
	}
	log_path := os.join_path(out_dir, 'bin', 'bevy-${e.dir}-${e.name}.run.log')
	t := run_timed(cmd, o.bevy, env, run_timeout(o, 120), log_path)
	mut r := base_record('bevy', 'run', o, e)
	r.window = size
	r.wall_secs = round2(t.secs)
	apply_usage(mut r, parse_usage(t.out))
	for l in t.out.split_into_lines() {
		// BENCH_FPS <fps> frames <n> secs <s>
		f := l.fields()
		if f.len >= 6 && f[0] == 'BENCH_FPS' {
			r.fps = f[1].f64()
			r.frames = f[3].int()
			r.secs = f[5].f64()
			r.frame_ms = if r.frames > 0 {
				round2(r.secs * 1000 / f64(r.frames))
			} else {
				0
			}
			r.ok = t.code == 0
		}
	}
	if !r.ok {
		r.error = if t.timed_out { 'timeout' } else { 'exit ${t.code}: ${tail(t.out, 600)}' }
	}
	return r
}

fn cell(x f64, digits int) string {
	if x < 0 {
		return '-'
	}
	return match digits {
		0 { '${x:.0f}' }
		1 { '${x:.1f}' }
		else { '${x:.2f}' }
	}
}

fn find_record(records []BenchRecord, engine string, kind string, id string) ?BenchRecord {
	for r in records {
		if r.engine == engine && r.kind == kind && r.example == id {
			return r
		}
	}
	return none
}

// engine_cells is one engine's columns: build s, build MB, fps, frame ms,
// work ms, run MB, CPU s.
fn engine_cells(records []BenchRecord, engine string, id string) []string {
	mut c := []string{len: 7, init: ''}
	if b := find_record(records, engine, 'build', id) {
		if b.ok {
			c[0] = cell(b.secs, 1)
			c[1] = cell(b.rss_mb, 0)
		} else {
			c[0] = 'fail'
		}
	}
	if r := find_record(records, engine, 'run', id) {
		if r.ok {
			c[2] = cell(r.fps, 0)
			c[3] = cell(r.frame_ms, 2)
			c[4] = if engine == 'volery' { cell(r.work_ms, 2) } else { '' }
			c[5] = cell(r.rss_mb, 0)
			c[6] = cell(r.cpu_secs, 1)
		} else {
			c[2] = 'fail'
		}
	}
	return c
}

fn markdown_table(o ExampleOpts, todo []Example, records []BenchRecord) string {
	mut sb := []string{}
	mode := if o.prod { 'optimised (-prod / --release)' } else { 'debug' }
	sb << '# Example bench, ${time.now().format_ss()}'
	sb << ''
	sb << 'Builds: ${mode}. Runs: ${o.warmup} s warm-up, ${o.secs} s measured, no vsync. Build MB and run MB are peak resident memory; CPU s is user + sys of the whole run, warm-up included; work ms is the frame time without the wait for the display.'
	sb << ''
	mut head := ['Example', 'V build s', 'V build MB', 'V fps', 'V frame ms', 'V work ms', 'V run MB',
		'V CPU s']
	if o.bevy != '' {
		head << ['Bevy build s', 'Bevy build MB', 'Bevy fps', 'Bevy frame ms', 'Bevy run MB',
			'Bevy CPU s']
	}
	sb << '| ' + head.join(' | ') + ' |'
	sb << '|' + head.map(if it == 'Example' { ' --- ' } else { ' ---: ' }).join('|') + '|'
	for e in todo {
		mut row := [e.id()]
		row << engine_cells(records, 'volery', e.id())
		if o.bevy != '' {
			b := engine_cells(records, 'bevy', e.id())
			row << [b[0], b[1], b[2], b[3], b[5], b[6]]
		}
		sb << '| ' + row.join(' | ') + ' |'
	}
	mut failures := []string{}
	for r in records {
		if !r.ok {
			failures << '- ${r.engine} ${r.kind} ${r.example}: ${r.error.replace('\n', ' ').limit(300)}'
		}
	}
	if failures.len > 0 {
		sb << ''
		sb << 'Failures:'
		sb << ''
		sb << failures
	}
	return sb.join('\n') + '\n'
}
