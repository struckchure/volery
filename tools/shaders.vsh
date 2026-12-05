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
//   --dialect <name>                         # with --warm: only this dialect
//   --cache-root <dir>                       # with --warm: write the variants
//                                            # to <dir>/volery/<table's cache
//                                            # relative to the checkout>, the
//                                            # layout of an app's cache
//                                            # directory off desktop (iOS,
//                                            # Android, the web), so a build
//                                            # tool can ship them precompiled
//   --keys <file>                            # with --warm: compile the keys a
//                                            # program recorded at run time
//                                            # (VOLERY_SHADER_KEYS=<file>, see
//                                            # pkg/shader's record_key) instead
//                                            # of the manifests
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
	// --dialect may also name glsl300es, which the default warm-up skips.
	only := arg('--dialect', '')
	mut dialects := shader.all_dialects()
	if only != '' {
		d := shader.dialect_from(only) or {
			fail('--dialect ${only}: no such dialect')
			return
		}
		dialects = [d]
	}
	mut jobs := []WarmJob{}
	keys := arg('--keys', '')
	if keys != '' {
		jobs = recorded_jobs(keys, os.join_path(out, 'cache'), dialects)
	} else {
		jobs = manifest_jobs(dirs, dialects)
	}
	warm_jobs(dirs, out, jobs, only)
}

// recorded_jobs reads the keys a program recorded (`<table cache>\t<module>\t<defs>`
// lines) that belong to the table whose cache is `cache`.
fn recorded_jobs(path string, cache string, dialects []shader.Dialect) []WarmJob {
	table := cache.replace(root + '/', '')
	mut jobs := []WarmJob{}
	mut seen := map[string]bool{}
	for line in os.read_lines(path) or {
		fail('--keys ${path}: ${err}')
		return []
	} {
		f := line.split('\t')
		if f.len != 3 || f[0] != table || line in seen {
			continue
		}
		seen[line] = true
		mut defs := []shader.ShaderDefVal{}
		for d in f[2].split(',') {
			if d != '' {
				defs << shader.parse_def(d) or {
					fail('--keys ${path}: ${err}')
					return []
				}
			}
		}
		for d in dialects {
			jobs << WarmJob{f[1], defs, d}
		}
	}
	return jobs
}

// manifest_jobs enumerates the variants of the first dir's variants.manifest.
fn manifest_jobs(dirs []shader.SourceDir, dialects []shader.Dialect) []WarmJob {
	manifest := os.join_path(dirs[0].dir, 'variants.manifest')
	text := os.read_file(manifest) or { return [] }
	specs := build.parse_manifest(text) or {
		fail('${manifest}: ${err}')
		return []
	}
	mut jobs := []WarmJob{}
	for spec in specs {
		key := shader.Shader.from_glsl('', dirs[0].prefix + spec.path).module_key() or {
			fail('${spec.path}: malformed path')
			return []
		}
		for base in spec.def_sets() {
			for d in dialects {
				mut defs := base.clone()
				defs << spec.dialect_defs[d.str()] or { []shader.ShaderDefVal{} }
				jobs << WarmJob{key, defs, d}
			}
		}
	}
	return jobs
}

fn warm_jobs(dirs []shader.SourceDir, out string, jobs []WarmJob, only string) {
	mut cache := os.join_path(out, 'cache')
	cache_root := arg('--cache-root', '')
	if cache_root != '' {
		cache = os.join_path(os.real_path(cache_root), 'volery', cache.replace(root + '/', ''))
	}
	t := shader.VariantTable.from_sources(dirs, cache, compile.variant_compiler())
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
	if errs.len > 0 && only == '' {
		fail(errs.join('\n'))
	}
	// One dialect for one target (a build tool shipping its variants): a
	// variant that dialect cannot build (storage buffers on GLSL ES 3.00)
	// is one the program can never use there, so it is skipped and named.
	for e in errs {
		eprintln('shaders: skipped: ${e}')
	}
	println('warm ${jobs.len} variants in ${cache.replace(root + '/', '')}')
}

fn warm_chunk(t &shader.VariantTable, jobs []WarmJob, first int, step int) string {
	mut errs := []string{}
	for i := first; i < jobs.len; i += step {
		j := jobs[i]
		t.get(j.module, j.d, j.defs) or { errs << err.msg() }
	}
	return errs.join('\n')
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
