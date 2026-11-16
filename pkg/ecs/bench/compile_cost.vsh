#!/usr/bin/env -S v run

// compile_cost.vsh writes a program with 100 "systems", 200 query structs
// and 20 component types into .cache/compile_cost_ecs/, then times a debug
// build and a -prod build and reports binary sizes (spec §6: ≤ 10 s debug,
// trigger 20 s; Phase 0 measured 15.8 s). Each system is a struct with two
// query params, run once per frame. Run with:
//
//	v run ecs/bench/compile_cost.vsh
import os
import time

const root = os.real_path(os.join_path(os.dir(@FILE), '..', '..'))
const systems = 100
const components = 20

fn program() string {
	mut b := []string{}
	b << 'import volery.pkg.ecs\n'
	for c in 0 .. components {
		b << 'struct C${c} {\nmut:\n\tx f32\n\ty f32\n\tz f32\n}\n'
	}
	for i in 0 .. systems {
		// Q: read one component, write another. R: read two others.
		r := i % components
		w := (i + 7) % components
		e1 := (i + 3) % components
		e2 := (i + 11) % components
		b << 'struct Q${i} {\n\ta &C${r}\nmut:\n\tb &C${w}\n}\n'
		b << 'struct R${i} {\n\ta &C${e1}\n\tb &C${e2}\n}\n'
		b << 'struct S${i} {\nmut:\n\tq1 ecs.Query[Q${i}]\n\tq2 ecs.Query[R${i}]\n\tn  int\n}\n'
		b << 'fn (mut s S${i}) run() ! {\n\tfor mut m in s.q1.iter_mut() {\n\t\tm.b.x += m.a.x\n\t}\n\tfor m in s.q2.iter() {\n\t\ts.n += int(m.a.y + m.b.z)\n\t}\n}\n'
	}
	b << 'fn main() {\n\tmut w := ecs.World.new()\n\tmut systems := []ecs.SystemConfig{}'
	for c in 0 .. components {
		b << '\tw.spawn(C${c}{})'
	}
	for i in 0 .. systems {
		b << '\tsystems << ecs.system(S${i}{})'
	}
	b << '\tfor _ in 0 .. 3 {\n\t\tfor mut s in systems {\n\t\t\ts.system.run(mut w) or { panic(err) }\n\t\t}\n\t}\n\tprintln("ok")\n}\n'
	return b.join('\n')
}

fn build(src string, out string, flags []string) (f64, i64) {
	mut args := [@VEXE]
	args << flags
	args << ['-o', out, src]
	t0 := time.now()
	res := os.exec(args)
	secs := f64(time.since(t0).milliseconds()) / 1000
	if res.exit_code != 0 {
		eprintln(res.output)
		exit(1)
	}
	return secs, os.file_size(out)
}

fn main() {
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	cache := os.join_path(root, '.cache', 'compile_cost_ecs')
	os.mkdir_all(cache)!
	src := os.join_path(cache, 'main.v')
	os.write_file(src, program())!
	os.chdir(root)!
	lines := os.read_lines(src)!.len
	println('program: ${systems} systems, ${systems * 2} queries, ${components} components, ${lines} lines')
	for flags in [[]string{}, ['-prod']] {
		label := if flags.len == 0 { 'debug' } else { '-prod' }
		out := os.join_path(cache, 'main_' + label.trim_left('-'))
		// The first build fills V's cache; then the program changes so the
		// timed build really compiles it.
		build(src, out, flags)
		os.write_file(src, program() + '\n// ${time.now().unix_micro()}\n')!
		secs, size := build(src, out, flags)
		run := os.exec([out])
		println('${label}: build ${secs:.2f} s, binary ${size / 1024} KiB, run: ${run.output.trim_space()}')
	}
}
