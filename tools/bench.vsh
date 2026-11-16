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
import os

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
	if os.args.len < 2 || os.args[1] !in suites {
		eprintln('usage: v run tools/bench.vsh <suite> [args...]; suites: ${suites.keys()}')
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
