// Module build is the shader build step behind `tools/shaders.vsh` (spec
// §3.5, D5): it loads a directory of GLSL shaders as a module library,
// enumerates each root shader's variants from a manifest, preprocesses
// every variant with `volery.shader`, compiles it with the pinned
// sokol-shdc for every dialect (skipping variants whose stamp matches),
// and writes an index per dialect (`<dialect>/index.tsv`) plus a small V
// file whose `table()` reads variants from that directory at run time.
// (Until 2026-11-15 the V file embedded every variant's sources, which took
// render builds past V's memory limit at 23,840 variants.)
module build

import os
import math
import runtime
import crypto.sha256
import strings
import volery.pkg.shader

// Library is a directory of shaders, by module path; it resolves imports.
pub struct Library {
pub mut:
	dir     string
	prefix  string
	shaders map[string]&shader.Shader
}

// resolve_module implements `shader.ModuleResolver`.
pub fn (l &Library) resolve_module(key string) ?&shader.Shader {
	return l.shaders[key] or { return none }
}

// load_library loads every `.glsl` file under `dir`. With `prefix`
// `embedded://` (engine shaders) `dir/pbr/render/mesh.glsl` is the
// module `pbr::render::mesh`; with an asset prefix such as
// `shaders/` it is the asset module `/shaders/pbr/render/mesh`.
// `skip` lists sub-directories to ignore (generated output).
pub fn load_library(dir string, prefix string, skip []string) !Library {
	src := shader.load_sources([shader.SourceDir{dir, prefix}], skip)!
	return Library{
		dir:     dir
		prefix:  prefix
		shaders: src.shaders
	}
}

// RootSpec is a root shader's entry in the variant manifest: its file
// (relative to the library), the def axes whose product gives its
// variants, and defs added per dialect.
pub struct RootSpec {
pub mut:
	path         string
	axes         [][][]shader.ShaderDefVal
	dialect_defs map[string][]shader.ShaderDefVal
}

// parse_manifest reads a variant manifest:
//
//   # comment
//   root core_pipeline/blit.glsl
//   axis - | SRGB_TO_LINEAR | OKLAB_TO_LINEAR
//   axis VERTEX_POSITIONS
//   dialect glsl410 PER_OBJECT_BUFFER_BATCH_SIZE=64u
//
// An axis lists alternatives separated by `|`; an alternative is `-` (no
// def) or defs joined by `+` (`A+B=2`). A variant takes one alternative
// from every axis. `dialect` adds defs to every variant built for that
// dialect (device-dependent defs, as Bevy adds from device limits).
pub fn parse_manifest(text string) ![]RootSpec {
	mut out := []RootSpec{}
	for n, raw in text.split_into_lines() {
		line := raw.all_before('#').trim_space()
		if line.len == 0 {
			continue
		}
		word := line.all_before(' ')
		rest := line.all_after_first(' ').trim_space()
		if word == 'root' {
			out << RootSpec{
				path: rest
			}
			continue
		}
		if out.len == 0 {
			return error('manifest line ${n + 1}: `${word}` before any `root`')
		}
		match word {
			'axis' {
				mut axis := [][]shader.ShaderDefVal{}
				for alt in rest.split('|') {
					a := alt.trim_space()
					if a == '-' {
						axis << []shader.ShaderDefVal{}
						continue
					}
					mut defs := []shader.ShaderDefVal{}
					for d in a.split('+') {
						defs << shader.parse_def(d) or {
							return error('manifest line ${n + 1}: ${err.msg()}')
						}
					}
					axis << defs
				}
				out[out.len - 1].axes << axis
			}
			'dialect' {
				name := rest.all_before(' ')
				if _ := shader.dialect_from(name) {
				} else {
					return error('manifest line ${n + 1}: unknown dialect `${name}`')
				}
				mut defs := []shader.ShaderDefVal{}
				for d in rest.all_after_first(' ').split('+') {
					defs << shader.parse_def(d) or {
						return error('manifest line ${n + 1}: ${err.msg()}')
					}
				}
				mut cur := out[out.len - 1].dialect_defs[name] or { []shader.ShaderDefVal{} }
				cur << defs
				out[out.len - 1].dialect_defs[name] = cur
			}
			else {
				return error('manifest line ${n + 1}: unknown directive `${word}`')
			}
		}
	}
	return out
}

// def_sets returns the product of the spec's axes.
pub fn (r &RootSpec) def_sets() [][]shader.ShaderDefVal {
	mut sets := [][]shader.ShaderDefVal{len: 1}
	for axis in r.axes {
		mut next := [][]shader.ShaderDefVal{}
		for s in sets {
			for alt in axis {
				mut d := s.clone()
				d << alt
				next << d
			}
		}
		sets = next.clone()
	}
	return sets
}

// Options configure a build.
pub struct Options {
pub:
	shdc     string // the sokol-shdc binary
	out_dir  string // where variants, stamps and the V table go
	dialects []shader.Dialect = shader.all_dialects()
	force    bool // ignore stamps
	// module_name is the generated V module's name.
	module_name string = 'gen'
	log         bool   = true
	// keep_variants also returns every variant, with its sources, in
	// `Result.variants` (tests); the files are written either way.
	keep_variants bool
}

// Result summarises a build.
pub struct Result {
pub mut:
	variants []shader.ShaderVariant
	compiled int    // sokol-shdc runs
	skipped  int    // stamps that matched
	table    string // path of the generated V file
}

// build composes and compiles every variant of every root in `specs`.
pub fn build(lib &Library, specs []RootSpec, opts Options) !Result {
	mut res := Result{}
	os.mkdir_all(opts.out_dir)!
	shdc_id := os.file_name(os.dir(os.dir(opts.shdc))) + '/' + os.file_name(opts.shdc)
	// Pass 1 composes every variant (V, sequential) and lists the stale ones;
	// pass 2 runs sokol-shdc on those in parallel (one process each, no
	// shared state); pass 3 reads the reflections in manifest order, so the
	// index is the same however the compiles were scheduled.
	mut items := []BuildItem{}
	mut jobs := []CompileJob{}
	for spec in specs {
		root_key := shader.Shader.from_glsl('', lib.prefix + spec.path).module_key() or {
			return error('${spec.path}: malformed path')
		}
		root := lib.shaders[root_key] or {
			return error('manifest root `${spec.path}` not found in ${lib.dir}')
		}
		for base in spec.def_sets() {
			for dialect in opts.dialects {
				mut defs := base.clone()
				defs << spec.dialect_defs[dialect.str()] or { []shader.ShaderDefVal{} }
				canon := shader.canonical_defs(defs)
				key := shader.variant_key(root_key, canon)
				composed := shader.compose(root, shader.DefSet.from(canon, root.shader_defs),
					lib) or { return error('${spec.path} [${shader.defs_string(canon)}]: ${err.msg()}') }
				name := root_key.trim_left('/').replace('::', '_').replace('/', '_') +
					'_${key:016x}'
				dir := os.join_path(opts.out_dir, dialect.str())
				os.mkdir_all(dir)!
				src_file := os.join_path(dir, name + '.glsl')
				stamp_file := os.join_path(dir, name + '.stamp')
				yaml_file := os.join_path(dir, name + '_reflection.yaml')
				stamp := sha256.hexhash(composed.source + '\n' + shdc_id + '\n' + dialect.str())
				fresh := !opts.force && (os.read_file(stamp_file) or { '' }) == stamp
					&& os.exists(yaml_file)
				if fresh {
					res.skipped++
				} else {
					os.write_file(src_file, composed.source)!
					jobs << CompileJob{
						argv:       [opts.shdc, '--input', src_file, '--output',
							os.join_path(dir, name), '--slang', dialect.str(), '--format', 'bare_yaml',
							'--no-log-cmdline', '--tmpdir', dir]
						stamp_file: stamp_file
						stamp:      stamp
						label:      '${root_key} [${shader.defs_string(canon)}] ${dialect}'
						context:    '${spec.path} [${shader.defs_string(canon)}] (${dialect}), composed source in ${src_file}'
					}
				}
				items << BuildItem{
					spec_path: spec.path
					root_key:  root_key
					key:       key
					canon:     canon
					dialect:   dialect
					dir:       dir
					yaml_file: yaml_file
				}
			}
		}
	}
	run_compile_jobs(jobs, opts.log)!
	res.compiled = jobs.len
	mut embeds := []VariantFiles{}
	for item in items {
		spec_path, root_key, key, canon, dialect, dir, yaml_file := item.spec_path, item.root_key, item.key, item.canon, item.dialect, item.dir, item.yaml_file
		{
			{
				programs := shader.parse_reflection(os.read_file(yaml_file)!)!
				for p in programs {
					mut files := VariantFiles{
						vertex:   rel_path(opts.out_dir, dir, p.vertex_path)
						fragment: rel_path(opts.out_dir, dir, p.fragment_path)
						compute:  rel_path(opts.out_dir, dir, p.compute_path)
					}
					v := shader.ShaderVariant{
						...p.variant
						module:   root_key
						key:      key
						defs:     shader.defs_string(canon)
						vertex:   shader.StageFunc{
							...p.variant.vertex
							source: if opts.keep_variants {
								read_rel(opts.out_dir, files.vertex)!
							} else {
								''
							}
						}
						fragment: shader.StageFunc{
							...p.variant.fragment
							source: if opts.keep_variants {
								read_rel(opts.out_dir, files.fragment)!
							} else {
								''
							}
						}
						compute:  shader.StageFunc{
							...p.variant.compute
							source: if opts.keep_variants {
								read_rel(opts.out_dir, files.compute)!
							} else {
								''
							}
						}
					}
					shader.check_slots(&v)!
					for u in v.uniform_blocks {
						if dialect.is_gl() && u.glsl_uniforms.any(it.typ == .invalid) {
							return error('${spec_path} (${dialect}): uniform block `${u.struct_name}` has a member type sokol cannot upload on GL (mixed blocks allow float, vecN, int, ivecN and mat4 only)')
						}
					}
					files.variant = v
					files.yaml = rel_path(opts.out_dir, dir, yaml_file)
					embeds << files
					if opts.keep_variants {
						res.variants << v
					}
				}
			}
		}
	}
	for d in opts.dialects {
		os.mkdir_all(os.join_path(opts.out_dir, d.str()))!
		os.write_file(os.join_path(opts.out_dir, d.str(), shader.index_file_name),
			index_source(embeds, d))!
	}
	res.table = os.join_path(opts.out_dir, 'variants.v')
	os.write_file(res.table, table_source(opts.module_name))!
	return res
}

// BuildItem is one variant of one dialect, in manifest order.
struct BuildItem {
	spec_path string
	root_key  string
	key       u64
	canon     []shader.ShaderDefVal
	dialect   shader.Dialect
	dir       string
	yaml_file string
}

// CompileJob is one sokol-shdc run for a stale variant.
struct CompileJob {
	argv       []string
	stamp_file string
	stamp      string
	label      string // for the build log
	context    string // for errors
}

// run_compile_jobs runs sokol-shdc for every job on `VJOBS` (default: all
// cores) threads. A variant's stamp is written only after it compiled, so an
// interrupted or failed build recompiles exactly what is missing.
fn run_compile_jobs(jobs []CompileJob, log bool) ! {
	if jobs.len == 0 {
		return
	}
	n := math.min(runtime.nr_jobs(), jobs.len)
	mut threads := []thread string{}
	for w in 0 .. n {
		threads << spawn compile_chunk(jobs, w, n, log)
	}
	errs := threads.wait().filter(it != '')
	if errs.len > 0 {
		return error(errs[0])
	}
}

fn compile_chunk(jobs []CompileJob, first int, step int, log bool) string {
	for i := first; i < jobs.len; i += step {
		job := jobs[i]
		r := os.exec(job.argv)
		if r.exit_code != 0 {
			return '${job.context}:\n${r.output}'
		}
		os.write_file(job.stamp_file, job.stamp) or { return '${job.stamp_file}: ${err}' }
		if log {
			println('built ${job.label}')
		}
	}
	return ''
}

struct VariantFiles {
mut:
	variant  shader.ShaderVariant
	yaml     string
	vertex   string
	fragment string
	compute  string
}

// rel_path makes a stage file path (as sokol-shdc wrote it into the
// reflection) relative to the output directory.
fn rel_path(out_dir string, dir string, p string) string {
	if p == '' {
		return ''
	}
	abs := if os.is_abs_path(p) { p } else { os.join_path(dir, os.file_name(p)) }
	return abs[out_dir.len + 1..].replace('\\', '/')
}

fn read_rel(out_dir string, rel string) !string {
	if rel == '' {
		return ''
	}
	return os.read_file(os.join_path(out_dir, rel))!
}

// index_source is a dialect's index.tsv: one line per variant, with its
// key, module, program, canonical defs and files (`-` for none), read by
// `shader.VariantTable.on_disk`.
fn index_source(files []VariantFiles, d shader.Dialect) string {
	mut b := strings.new_builder(256 * 1024)
	b.writeln('# Generated by tools/shaders.vsh (volery.pkg.shader.build); DO NOT EDIT.')
	b.writeln('# key\tmodule\tprogram\tdefs\treflection\tvertex\tfragment\tcompute')
	for f in files {
		v := f.variant
		if v.dialect != d {
			continue
		}
		fields := ['${v.key:016x}', v.module, v.program, v.defs, f.yaml, f.vertex, f.fragment,
			f.compute].map(if it == '' { '-' } else { it })
		b.writeln(fields.join('\t'))
	}
	return b.str()
}

// table_source is the V file of an output directory: `table()` reads the
// variants beside it on demand, so programs embed nothing.
fn table_source(module_name string) string {
	mut b := strings.new_builder(1024)
	b.writeln('// Code generated by tools/shaders.vsh (volery.pkg.shader.build); DO NOT EDIT.')
	b.writeln('module ${module_name}')
	b.writeln('')
	b.writeln('import os')
	b.writeln('import volery.pkg.shader')
	b.writeln('')
	b.writeln('// table returns the shader variants compiled into this directory. Each')
	b.writeln('// variant is read from <dialect>/ the first time it is asked for.')
	b.writeln('pub fn table() shader.VariantTable {')
	b.writeln('\treturn shader.VariantTable.on_disk(os.dir(@FILE))')
	b.writeln('}')
	return b.str()
}

// write_source_table writes `<out_dir>/variants.v`, module `module_name`,
// whose `table()` compiles variants at run time from the shaders in `dirs`
// (`shader.VariantTable.from_sources` with `volery.pkg.shader.compile`),
// keeping them in `<out_dir>/cache/`. Paths are written relative to the
// generated file, so the checkout can move. Returns the file's path.
pub fn write_source_table(out_dir string, module_name string, dirs []shader.SourceDir) !string {
	os.mkdir_all(out_dir)!
	out := os.real_path(out_dir)
	mut b := strings.new_builder(1024)
	b.writeln('// Code generated by tools/shaders.vsh (volery.pkg.shader.build); DO NOT EDIT.')
	b.writeln('module ${module_name}')
	b.writeln('')
	b.writeln('import os')
	b.writeln('import volery.pkg.shader')
	b.writeln('import volery.pkg.shader.compile')
	b.writeln('')
	b.writeln('// table returns the shader variants of the sources below, compiled the')
	b.writeln('// first time each is asked for and kept in cache/ for later runs.')
	b.writeln('pub fn table() shader.VariantTable {')
	b.writeln('	here := os.dir(@FILE)')
	b.writeln('	return shader.VariantTable.from_sources([')
	for d in dirs {
		rel := relative_path(out, os.real_path(d.dir))
		b.writeln("		shader.SourceDir{os.join_path(here, '${rel}'), '${d.prefix}'},")
	}
	b.writeln("	], os.join_path(here, 'cache'), compile.variant_compiler())")
	b.writeln('}')
	path := os.join_path(out_dir, 'variants.v')
	os.write_file(path, b.str())!
	return path
}

// relative_path is `to` relative to `from` (both absolute), `/`-separated.
fn relative_path(from string, to string) string {
	f := from.replace('\\', '/').split('/').filter(it != '')
	t := to.replace('\\', '/').split('/').filter(it != '')
	mut i := 0
	for i < f.len && i < t.len && f[i] == t[i] {
		i++
	}
	mut parts := []string{len: f.len - i, init: '..'}
	parts << t[i..]
	return if parts.len == 0 { '.' } else { parts.join('/') }
}
