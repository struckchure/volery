#!/usr/bin/env -S v run

// T1 compile-cost check: a program that uses 50 methods on four aliases of
// one generic vector (Vec3T[f32], [f64], [i32], [u32]) against the same
// program written as four concrete structs. Each build changes the source
// first, so V's build cache cannot serve it (Phase 0 finding).
//
//   v run math/bench/compile_cost.vsh
import os
import time

const methods = 50
const types = [['f32', 'F'], ['f64', 'D'], ['i32', 'I'], ['u32', 'U']]

fn method_body(t string, i int) string {
	return '{x: a.x * b.x + ${t}(${i}), y: a.y + b.y * ${t}(${i % 7 + 1}), z: a.z - b.z + ${t}(${i % 3})}'
}

fn generic_src(stamp string) string {
	mut b := []string{}
	b << '// ${stamp}\nmodule main\n\nstruct Vec3T[T] {\nmut:\n\tx T\n\ty T\n\tz T\n}\n'
	for t in types {
		b << 'type ${t[1]}Vec3 = Vec3T[${t[0]}]'
	}
	for i in 0 .. methods {
		b << '\nfn (a Vec3T[T]) m${i}(b Vec3T[T]) Vec3T[T] {\n\treturn Vec3T[T]${method_body('T', i)}\n}'
	}
	b << '\nfn main() {'
	for t in types {
		b << '\tmut v_${t[1].to_lower()} := ${t[1]}Vec3{1, 2, 3}'
		for i in 0 .. methods {
			b << '\tv_${t[1].to_lower()} = v_${t[1].to_lower()}.m${i}(v_${t[1].to_lower()})'
		}
		b << '\tprintln(v_${t[1].to_lower()}.x)'
	}
	b << '}'
	return b.join('\n')
}

fn concrete_src(stamp string) string {
	mut b := []string{}
	b << '// ${stamp}\nmodule main\n'
	for t in types {
		n := '${t[1]}Vec3'
		b << '\nstruct ${n} {\nmut:\n\tx ${t[0]}\n\ty ${t[0]}\n\tz ${t[0]}\n}'
		for i in 0 .. methods {
			b << '\nfn (a ${n}) m${i}(b ${n}) ${n} {\n\treturn ${n}${method_body(t[0], i)}\n}'
		}
	}
	b << '\nfn main() {'
	for t in types {
		b << '\tmut v_${t[1].to_lower()} := ${t[1]}Vec3{1, 2, 3}'
		for i in 0 .. methods {
			b << '\tv_${t[1].to_lower()} = v_${t[1].to_lower()}.m${i}(v_${t[1].to_lower()})'
		}
		b << '\tprintln(v_${t[1].to_lower()}.x)'
	}
	b << '}'
	return b.join('\n')
}

fn build_ms(dir string, name string, src string) i64 {
	path := os.join_path(dir, name + '.v')
	os.write_file(path, src) or { panic(err) }
	t0 := time.now()
	res := os.exec([@VEXE, '-o', os.join_path(dir, name), path])
	ms := (time.now() - t0).milliseconds()
	if res.exit_code != 0 {
		eprintln(res.output)
		exit(1)
	}
	return ms
}

fn main() {
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	out := os.join_path(os.dir(os.dir(os.dir(@FILE))), '.cache', 'compile_cost_math')
	os.mkdir_all(out) or { panic(err) }
	mut g := []i64{}
	mut c := []i64{}
	for i in 0 .. 3 {
		stamp := '${time.now().unix_micro()} ${i}'
		g << build_ms(out, 'generic', generic_src(stamp))
		c << build_ms(out, 'concrete', concrete_src(stamp))
	}
	g.sort()
	c.sort()
	println('| Build (debug, 50 methods × 4 types) | Median of 3 |')
	println('|---|---|')
	println('| Generic `Vec3T[T]` + 4 aliases | ${g[1]} ms |')
	println('| 4 concrete structs | ${c[1]} ms |')
}
