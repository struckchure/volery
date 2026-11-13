// Module build is the shader build step behind `tools/shaders.vsh` (spec
// §3.5, D5): it loads a directory of GLSL shaders as a module library,
// enumerates each root shader's variants from a manifest, preprocesses
// every variant with `volery.shader`, compiles it with the pinned
// sokol-shdc for every dialect (skipping variants whose stamp matches),
// and writes a V table of `shader.ShaderVariant`s with the sources
// embedded.
module build

import os
import crypto.sha256
import strings
import volery.shader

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
	mut lib := Library{
		dir:    dir
		prefix: prefix
	}
	mut files := []string{}
	collect(dir, dir, skip, mut files)
	files.sort()
	for f in files {
		rel := f[dir.len + 1..].replace('\\', '/')
		s := shader.Shader.from_glsl(os.read_file(f)!, prefix + rel)
		key := s.module_key() or { return error('${rel}: malformed module path') }
		lib.shaders[key] = &shader.Shader{
			...s
		}
	}
	return lib
}

fn collect(root string, dir string, skip []string, mut out []string) {
	for e in os.ls(dir) or { [] } {
		p := os.join_path(dir, e)
		if os.is_dir(p) {
			if p[root.len + 1..].replace('\\', '/') !in skip {
				collect(root, p, skip, mut out)
			}
		} else if e.ends_with('.glsl') {
			out << p
		}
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
	mut embeds := []VariantFiles{}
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
					r := os.exec([opts.shdc, '--input', src_file, '--output', os.join_path(dir, name),
						'--slang', dialect.str(), '--format', 'bare_yaml', '--no-log-cmdline',
						'--tmpdir', dir])
					if r.exit_code != 0 {
						return error('${spec.path} [${shader.defs_string(canon)}] (${dialect}), composed source in ${src_file}:\n${r.output}')
					}
					os.write_file(stamp_file, stamp)!
					res.compiled++
					if opts.log {
						println('built ${root_key} [${shader.defs_string(canon)}] ${dialect}')
					}
				}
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
							source: read_rel(opts.out_dir, files.vertex)!
						}
						fragment: shader.StageFunc{
							...p.variant.fragment
							source: read_rel(opts.out_dir, files.fragment)!
						}
						compute:  shader.StageFunc{
							...p.variant.compute
							source: read_rel(opts.out_dir, files.compute)!
						}
					}
					shader.check_slots(&v)!
					for u in v.uniform_blocks {
						if dialect.is_gl() && u.glsl_uniforms.any(it.typ == .invalid) {
							return error('${spec.path} (${dialect}): uniform block `${u.struct_name}` has a member type sokol cannot upload on GL (mixed blocks allow float, vecN, int, ivecN and mat4 only)')
						}
					}
					files.variant = v
					embeds << files
					res.variants << v
				}
			}
		}
	}
	res.table = os.join_path(opts.out_dir, 'variants.v')
	os.write_file(res.table, table_source(embeds, opts.module_name))!
	return res
}

struct VariantFiles {
mut:
	variant  shader.ShaderVariant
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

fn quote(s string) string {
	return "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$') + "'"
}

fn stage_literal(f shader.StageFunc, file string) string {
	if file == '' {
		return 'shader.StageFunc{}'
	}
	return 'shader.StageFunc{source: \$embed_file(${quote(file)}).to_string(), entry: ${quote(f.entry)}, d3d11_target: ${quote(f.d3d11_target)}}'
}

fn stage_name(s shader.ShaderStage) string {
	return '.${s}'
}

// table_source writes the V table: one function per dialect, called from
// `variants()` for the dialects the target platform can use, so other
// dialects' sources are not embedded.
fn table_source(files []VariantFiles, module_name string) string {
	mut b := strings.new_builder(64 * 1024)
	b.writeln('// Code generated by tools/shaders.vsh (volery.shader.build); DO NOT EDIT.')
	b.writeln('module ${module_name}')
	b.writeln('')
	b.writeln('import volery.shader')
	b.writeln('')
	b.writeln('// variants returns the compiled engine shader variants of the dialects')
	b.writeln('// this platform can use.')
	b.writeln('pub fn variants() []shader.ShaderVariant {')
	b.writeln('\tmut v := []shader.ShaderVariant{}')
	b.writeln('\t\$if macos {')
	b.writeln('\t\tv << variants_metal_macos()')
	b.writeln('\t\tv << variants_glsl410()')
	b.writeln('\t} \$else \$if windows {')
	b.writeln('\t\tv << variants_hlsl5()')
	b.writeln('\t\tv << variants_glsl430()')
	b.writeln('\t} \$else {')
	b.writeln('\t\tv << variants_glsl430()')
	b.writeln('\t}')
	b.writeln('\treturn v')
	b.writeln('}')
	for d in shader.all_dialects() {
		b.writeln('')
		b.writeln('fn variants_${d}() []shader.ShaderVariant {')
		b.writeln('\tmut v := []shader.ShaderVariant{}')
		for f in files {
			if f.variant.dialect != d {
				continue
			}
			v := f.variant
			b.writeln('\tv << shader.ShaderVariant{')
			b.writeln('\t\tmodule:  ${quote(v.module)}')
			b.writeln('\t\tprogram: ${quote(v.program)}')
			b.writeln('\t\tdialect: .${d}')
			b.writeln('\t\tkey:     u64(0x${v.key:016x})')
			b.writeln('\t\tdefs:    ${quote(v.defs)}')
			b.writeln('\t\tvertex:   ${stage_literal(v.vertex, f.vertex)}')
			b.writeln('\t\tfragment: ${stage_literal(v.fragment, f.fragment)}')
			b.writeln('\t\tcompute:  ${stage_literal(v.compute, f.compute)}')
			b.writeln('\t\tattrs: [')
			for a in v.attrs {
				b.writeln('\t\t\tshader.VertexAttr{slot: ${a.slot}, base_type: .${a.base_type}, glsl_name: ${quote(a.glsl_name)}, hlsl_sem_name: ${quote(a.hlsl_sem_name)}, hlsl_sem_index: ${a.hlsl_sem_index}},')
			}
			b.writeln('\t\t]')
			b.writeln('\t\tuniform_blocks: [')
			for u in v.uniform_blocks {
				b.writeln('\t\t\tshader.UniformBlock{')
				b.writeln('\t\t\t\tstage: ${stage_name(u.stage)}, slot: ${u.slot}, size: ${u.size}, struct_name: ${quote(u.struct_name)}')
				b.writeln('\t\t\t\tmsl_buffer_n: ${u.msl_buffer_n}, hlsl_register_b_n: ${u.hlsl_register_b_n}')
				b.writeln('\t\t\t\tglsl_uniforms: [')
				for g in u.glsl_uniforms {
					b.writeln('\t\t\t\t\tshader.GlslUniform{typ: .${g.typ}, array_count: ${g.array_count}, offset: ${g.offset}, glsl_name: ${quote(g.glsl_name)}},')
				}
				b.writeln('\t\t\t\t]')
				b.writeln('\t\t\t},')
			}
			b.writeln('\t\t]')
			b.writeln('\t\tviews: [')
			for w in v.views {
				b.writeln('\t\t\tshader.ShaderView{kind: .${w.kind}, stage: ${stage_name(w.stage)}, slot: ${w.slot}, name: ${quote(w.name)}, image_type: .${w.image_type}, sample_type: .${w.sample_type}, multisampled: ${w.multisampled}, readonly: ${w.readonly}, msl_texture_n: ${w.msl_texture_n}, msl_buffer_n: ${w.msl_buffer_n}, hlsl_register_t_n: ${w.hlsl_register_t_n}, hlsl_register_u_n: ${w.hlsl_register_u_n}, glsl_binding_n: ${w.glsl_binding_n}},')
			}
			b.writeln('\t\t]')
			b.writeln('\t\tsamplers: [')
			for s in v.samplers {
				b.writeln('\t\t\tshader.ShaderSampler{stage: ${stage_name(s.stage)}, slot: ${s.slot}, name: ${quote(s.name)}, sampler_type: .${s.sampler_type}, msl_sampler_n: ${s.msl_sampler_n}, hlsl_register_s_n: ${s.hlsl_register_s_n}},')
			}
			b.writeln('\t\t]')
			b.writeln('\t\tpairs: [')
			for p in v.pairs {
				b.writeln('\t\t\tshader.TextureSamplerPair{stage: ${stage_name(p.stage)}, view_slot: ${p.view_slot}, sampler_slot: ${p.sampler_slot}, glsl_name: ${quote(p.glsl_name)}},')
			}
			b.writeln('\t\t]')
			b.writeln('\t}')
		}
		b.writeln('\treturn v')
		b.writeln('}')
	}
	return b.str()
}
