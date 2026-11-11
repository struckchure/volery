#!/usr/bin/env -S v run

// bench.vsh builds a benchmark suite with -prod and runs it:
//
//   v run tools/bench.vsh ecs                # default sizes
//   v run tools/bench.vsh ecs 10000          # iter_simple at 10k entities only
//
// Suites: ecs (spikes/ecs/bench), math-spike (math/bench, T1). The binary goes
// to .cache/bench/.
import os

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))

const suites = {
	'ecs':        'spikes/ecs/bench/main.v'
	'math-spike': 'math/bench/generic_spike.v'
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
	bin := os.join_path(out_dir, suite)
	src := os.join_path(root, suites[suite])
	build := os.exec([@VEXE, '-prod', '-o', bin, src])
	if build.exit_code != 0 {
		eprintln(build.output)
		exit(1)
	}
	mut args := [bin]
	args << os.args[2..]
	res := os.exec(args)
	print(res.output)
	exit(res.exit_code)
}
