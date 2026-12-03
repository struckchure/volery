#!/usr/bin/env -S v run

// shaders.vsh sets up the shader variant tables. Variants are compiled at
// run time (tasks/archive/15-11-26-runtime-shader-compilation-plan.md, S5–S6):
// the first time a program asks for a variant, `volery.pkg.shader.compile`
// composes and compiles it, and keeps it in the table's cache/ for later
// runs. This writes the tables:
//
//   shaders/gen/variants.v         module `gen`, the engine's shaders/
//   assets/shaders/gen/variants.v  module `gen`, the examples' assets/shaders
//                                  (asset paths `shaders/…`) over the engine's
//
//   v run tools/shaders.vsh                  # write the tables
//   v run tools/shaders.vsh --warm           # also compile every variant of
//                                            # the variants.manifest files now
//   v run tools/shaders.vsh --spike-headers  # sokol-shdc C headers for the
//                                            # Phase 0 spike (spikes/sdl3_sokol)
//
// A program's own shaders get a table the same way:
//
//   v run tools/shaders.vsh --src <dir> --prefix shaders/ --out <dir> --module <name> [--warm]
//
// (`--prefix` is the asset path of `<dir>`, so `<dir>/x.glsl` is the module
// `/shaders/x`; engine modules can be imported.)
//
// variants.manifest is a warm-up list: `--warm` compiles the variants it
// enumerates (every dialect) so a program's first frames do not; VJOBS
// sets the threads. sokol-shdc builds nothing here any more, except the
// spike's headers; `tools/shader_parity.vsh` uses it as the reference.
import os
import runtime
import crypto.sha256
import volery.pkg.shader
import volery.pkg.shader.build
import volery.pkg.shader.compile

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const src_dir = os.join_path(root, 'shaders')
const gen_dir = os.join_path(src_dir, 'gen')

fn arg(name string, default string) string {
	i := os.args.index(name)
	if i >= 0 && i + 1 < os.args.len {
		return os.args[i + 1]
	}
	return default
}

fn fail(msg string) {
	eprintln('shaders: ${msg}')
	exit(1)
}

// table writes the table of `dirs` into `out` and, with --warm, compiles
// the variants listed in `manifest` (the first dir's).
fn table(dirs []shader.SourceDir, out string, module_name string, warm bool) {
	path := build.write_source_table(out, module_name, dirs) or {
		fail(err.msg())
		return
	}
	println('table ${path.replace(root + '/', '')}')
	if warm {
		warm_up(dirs, out)
	}
}

struct WarmJob {
	module string
	defs   []shader.ShaderDefVal
	d      shader.Dialect
}

fn warm_up(dirs []shader.SourceDir, out string) {
	manifest := os.join_path(dirs[0].dir, 'variants.manifest')
	text := os.read_file(manifest) or { return }
	specs := build.parse_manifest(text) or {
		fail('${manifest}: ${err}')
		return
	}
	mut jobs := []WarmJob{}
	for spec in specs {
		key := shader.Shader.from_glsl('', dirs[0].prefix + spec.path).module_key() or {
			fail('${spec.path}: malformed path')
			return
		}
		for base in spec.def_sets() {
			for d in shader.all_dialects() {
				mut defs := base.clone()
				defs << spec.dialect_defs[d.str()] or { []shader.ShaderDefVal{} }
				jobs << WarmJob{key, defs, d}
			}
		}
	}
	t := shader.VariantTable.from_sources(dirs, os.join_path(out, 'cache'), compile.variant_compiler())
	n := if os.getenv('VJOBS') != '' { os.getenv('VJOBS').int() } else { runtime.nr_jobs() }
	threads := if n < 1 { 1 } else { n }
	mut ts := []thread string{}
	for i in 0 .. threads {
		ts << spawn warm_chunk(&t, jobs, i, threads)
	}
	mut errs := []string{}
	for th in ts {
		e := th.wait()
		if e != '' {
			errs << e
		}
	}
	if errs.len > 0 {
		fail(errs.join('\n'))
	}
	println('warm ${jobs.len} variants in ${os.join_path(out, 'cache').replace(root + '/', '')}')
}

fn warm_chunk(t &shader.VariantTable, jobs []WarmJob, first int, step int) string {
	for i := first; i < jobs.len; i += step {
		j := jobs[i]
		t.get(j.module, j.d, j.defs) or { return err.msg() }
	}
	return ''
}

// spike_headers compiles shaders/*.glsl with sokol-shdc into C headers for
// the Phase 0 spike: shaders/gen/<name>.h (Metal, HLSL 5, GLSL 4.30) and
// <name>.glsl410.h (GL on macOS), skipping those whose stamp matches.
fn spike_headers() {
	res := os.exec([@VEXE, 'run', os.join_path(root, 'tools', 'deps.vsh'), '--path'])
	if res.exit_code != 0 {
		fail('tools/deps.vsh failed:\n${res.output}')
	}
	shdc := res.output.trim_space().all_after_last('\n').trim_space()
	outputs := [['.h', 'metal_macos:hlsl5:glsl430'], ['.glsl410.h', 'glsl410']]
	os.mkdir_all(gen_dir) or { panic(err) }
	mut sources := (os.ls(src_dir) or { []string{} }).filter(it.ends_with('.glsl')).map(os.join_path(src_dir,
		it)).filter(os.is_file(it))
	sources.sort()
	for src in sources {
		name := os.file_name(src).all_before_last('.')
		mut text := os.read_file(src) or { panic(err) }
		text += '\n' + shdc.replace('\\', '/').all_after('/sokol-shdc/')
		stamp := sha256.hexhash(text)
		stamp_file := os.join_path(gen_dir, name + '.stamp')
		if (os.read_file(stamp_file) or { '' }) == stamp
			&& outputs.all(os.exists(os.join_path(gen_dir, name + it[0]))) {
			println('skip ${name} (unchanged)')
			continue
		}
		for o in outputs {
			r := os.exec([shdc, '--input', src, '--output', os.join_path(gen_dir, name + o[0]),
				'--slang', o[1]])
			if r.exit_code != 0 {
				fail('${os.file_name(src)} (${o[1]}):\n${r.output}')
			}
		}
		os.write_file(stamp_file, stamp) or { panic(err) }
		println('built ${name}')
	}
}

fn main() {
	warm := '--warm' in os.args
	if '--spike-headers' in os.args {
		spike_headers()
		return
	}
	engine := shader.SourceDir{src_dir, 'embedded://'}
	if '--src' in os.args {
		src := os.real_path(arg('--src', src_dir))
		mut dirs := [shader.SourceDir{src, arg('--prefix', 'shaders/')}]
		if src != src_dir {
			dirs << engine
		}
		table(dirs, arg('--out', os.join_path(src, 'gen')), arg('--module', 'gen'), warm)
		return
	}
	table([engine], gen_dir, 'gen', warm)
	assets_src := os.join_path(root, 'assets', 'shaders')
	if os.exists(assets_src) {
		table([shader.SourceDir{assets_src, 'shaders/'}, engine], os.join_path(assets_src,
			'gen'), 'gen', warm)
	}
}
