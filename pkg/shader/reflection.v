module shader

// YNode is a node of the YAML subset sokol-shdc's `bare_yaml` reflection
// uses: block maps, block lists of maps, and plain scalars.
@[heap]
pub struct YNode {
pub mut:
	scalar string
	keys   []string
	vals   []&YNode
	items  []&YNode
}

// get returns the child at `key`.
pub fn (n &YNode) get(key string) ?&YNode {
	for i, k in n.keys {
		if k == key {
			return n.vals[i]
		}
	}
	return none
}

// str_at returns the scalar at `key`, or ''.
pub fn (n &YNode) str_at(key string) string {
	c := n.get(key) or { return '' }
	return c.scalar
}

// int_at returns the integer at `key`, or `default`.
pub fn (n &YNode) int_at(key string, default int) int {
	c := n.get(key) or { return default }
	return if c.scalar.len > 0 { c.scalar.int() } else { default }
}

// list_at returns the list items at `key`.
pub fn (n &YNode) list_at(key string) []&YNode {
	c := n.get(key) or { return [] }
	return c.items
}

struct YLine {
	indent int
	text   string
}

// parse_yaml parses the reflection YAML.
pub fn parse_yaml(src string) !&YNode {
	mut lines := []YLine{}
	for raw in src.split_into_lines() {
		t := raw.trim_right(' \t\r')
		if t.trim_space().len == 0 || t.trim_space().starts_with('#') {
			continue
		}
		lines << YLine{t.len - t.trim_left(' ').len, t.trim_space()}
	}
	if lines.len == 0 {
		return &YNode{}
	}
	mut p := YParser{
		lines: lines
	}
	node := p.block(lines[0].indent)!
	if p.i != lines.len {
		return error('yaml: unexpected indentation at `${lines[p.i].text}`')
	}
	return node
}

struct YParser {
	lines []YLine
mut:
	i int
}

fn (mut p YParser) block(indent int) !&YNode {
	lines := p.lines
	mut n := &YNode{}
	if p.i >= lines.len || lines[p.i].indent < indent {
		return n
	}
	ind := lines[p.i].indent
	if lines[p.i].text == '-' || lines[p.i].text.starts_with('- ') {
		for p.i < lines.len && lines[p.i].indent == ind
			&& (lines[p.i].text == '-' || lines[p.i].text.starts_with('- ')) {
			if lines[p.i].text == '-' {
				p.i++
				child_indent := if p.i < lines.len && lines[p.i].indent > ind {
					lines[p.i].indent
				} else {
					ind + 1
				}
				n.items << p.block(child_indent)!
			} else {
				n.items << &YNode{
					scalar: yaml_scalar(lines[p.i].text[2..])
				}
				p.i++
			}
		}
		return n
	}
	for p.i < lines.len && lines[p.i].indent == ind {
		t := lines[p.i].text
		if !t.contains(':') {
			return error('yaml: expected `key: value`, got `${t}`')
		}
		key := t.all_before(':').trim_space()
		rest := t.all_after(':').trim_space()
		p.i++
		if rest.len > 0 {
			n.keys << key
			n.vals << &YNode{
				scalar: yaml_scalar(rest)
			}
		} else {
			child_indent := if p.i < lines.len && lines[p.i].indent > ind {
				lines[p.i].indent
			} else {
				ind + 1
			}
			n.keys << key
			n.vals << p.block(child_indent)!
		}
	}
	return n
}

fn yaml_scalar(s string) string {
	if s.len >= 2 && ((s[0] == `"` && s[s.len - 1] == `"`) || (s[0] == `'` && s[s.len - 1] == `'`)) {
		return s[1..s.len - 1]
	}
	return s
}

// ReflectedProgram is one program of one dialect from the reflection: a
// variant without sources, and the paths of the stage files sokol-shdc
// wrote.
pub struct ReflectedProgram {
pub:
	slang         string
	variant       ShaderVariant
	vertex_path   string
	fragment_path string
	compute_path  string
}

fn stage_of(s string) ShaderStage {
	return match s {
		'vertex' { .vertex }
		'fragment' { .fragment }
		'compute' { .compute }
		else { .none }
	}
}

fn uniform_type_of(s string) UniformType {
	return match s {
		'float' { .float }
		'vec2' { .float2 }
		'vec3' { .float3 }
		'vec4' { .float4 }
		'int' { .int }
		'ivec2' { .int2 }
		'ivec3' { .int3 }
		'ivec4' { .int4 }
		'mat4' { .mat4 }
		else { .invalid }
	}
}

fn func_of(n ?&YNode) (StageFunc, string) {
	f := n or { return StageFunc{}, '' }
	return StageFunc{
		entry:        f.str_at('entry_point')
		d3d11_target: f.str_at('d3d11_target')
	}, f.str_at('path')
}

// parse_reflection reads sokol-shdc's `bare_yaml` reflection into one
// `ReflectedProgram` per dialect and program. GL uniform names get the
// block's instance name (`view.clip_from_world`) unless the block was
// flattened to one array, as sokol-shdc's C output does.
pub fn parse_reflection(src string) ![]ReflectedProgram {
	root := parse_yaml(src)!
	mut out := []ReflectedProgram{}
	for sh in root.list_at('shaders') {
		slang := sh.str_at('slang')
		dialect := dialect_from(slang) or { return error('reflection: unknown slang `${slang}`') }
		for p in sh.list_at('programs') {
			vertex, vpath := func_of(p.get('vertex_func'))
			fragment, fpath := func_of(p.get('fragment_func'))
			compute, cpath := func_of(p.get('compute_func'))
			mut attrs := []VertexAttr{}
			for a in p.list_at('attrs') {
				attrs << VertexAttr{
					slot:           a.int_at('slot', 0)
					base_type:      match a.str_at('base_type') {
						'Int', 'Sint' { AttrBaseType.sint }
						'Uint', 'UInt' { AttrBaseType.uint }
						else { AttrBaseType.float }
					}
					glsl_name:      a.str_at('glsl_name')
					hlsl_sem_name:  a.str_at('hlsl_sem_name')
					hlsl_sem_index: a.int_at('hlsl_sem_index', 0)
				}
			}
			mut ubs := []UniformBlock{}
			for u in p.list_at('uniform_blocks') {
				struct_name := u.str_at('struct_name')
				inst := u.str_at('inst_name')
				members := u.list_at('glsl_uniforms')
				flattened := members.len == 1 && members[0].str_at('glsl_name') == struct_name
				mut gl := []GlslUniform{}
				for m in members {
					name := m.str_at('glsl_name')
					gl << GlslUniform{
						typ:         uniform_type_of(m.str_at('type'))
						array_count: m.int_at('array_count', 0)
						offset:      m.int_at('offset', 0)
						glsl_name:   if flattened || inst.len == 0 {
							name
						} else {
							'${inst}.${name}'
						}
					}
				}
				ubs << UniformBlock{
					stage:             stage_of(u.str_at('stage'))
					slot:              u.int_at('slot', 0)
					size:              u.int_at('size', 0)
					struct_name:       struct_name
					msl_buffer_n:      u.int_at('msl_buffer_n', -1)
					hlsl_register_b_n: u.int_at('hlsl_register_b_n', -1)
					glsl_uniforms:     gl
				}
			}
			mut views := []ShaderView{}
			for v in p.list_at('views') {
				if t := v.get('texture') {
					views << ShaderView{
						kind:              .texture
						stage:             stage_of(t.str_at('stage'))
						slot:              t.int_at('slot', 0)
						name:              t.str_at('name')
						image_type:        match t.str_at('type') {
							'cube' { ImageType.cube }
							'3d' { ImageType.dim_3d }
							'array' { ImageType.array }
							else { ImageType.dim_2d }
						}
						sample_type:       match t.str_at('sample_type') {
							'unfilterable_float' { SampleType.unfilterable_float }
							'sint' { SampleType.sint }
							'uint' { SampleType.uint }
							'depth' { SampleType.depth }
							else { SampleType.float }
						}
						multisampled:      t.str_at('multisampled') == 'true'
						msl_texture_n:     t.int_at('msl_texture_n', -1)
						hlsl_register_t_n: t.int_at('hlsl_register_t_n', -1)
					}
				} else if s := v.get('storage_buffer') {
					views << ShaderView{
						kind:              .storage_buffer
						stage:             stage_of(s.str_at('stage'))
						slot:              s.int_at('slot', 0)
						name:              s.str_at('struct_name')
						readonly:          s.str_at('readonly') == 'true'
						msl_buffer_n:      s.int_at('msl_buffer_n', -1)
						hlsl_register_t_n: s.int_at('hlsl_register_t_n', -1)
						hlsl_register_u_n: s.int_at('hlsl_register_u_n', -1)
						glsl_binding_n:    s.int_at('glsl_binding_n', -1)
					}
				} else if s := v.get('storage_image') {
					views << ShaderView{
						kind:              .storage_image
						stage:             stage_of(s.str_at('stage'))
						slot:              s.int_at('slot', 0)
						name:              s.str_at('name')
						readonly:          s.str_at('readonly') == 'true'
						msl_texture_n:     s.int_at('msl_texture_n', -1)
						hlsl_register_u_n: s.int_at('hlsl_register_u_n', -1)
						glsl_binding_n:    s.int_at('glsl_binding_n', -1)
					}
				}
			}
			mut samplers := []ShaderSampler{}
			for s in p.list_at('samplers') {
				samplers << ShaderSampler{
					stage:             stage_of(s.str_at('stage'))
					slot:              s.int_at('slot', 0)
					name:              s.str_at('name')
					sampler_type:      match s.str_at('sampler_type') {
						'nonfiltering' { SamplerType.nonfiltering }
						'comparison' { SamplerType.comparison }
						else { SamplerType.filtering }
					}
					msl_sampler_n:     s.int_at('msl_sampler_n', -1)
					hlsl_register_s_n: s.int_at('hlsl_register_s_n', -1)
				}
			}
			mut pairs := []TextureSamplerPair{}
			for s in p.list_at('texture_sampler_pairs') {
				pairs << TextureSamplerPair{
					stage:        stage_of(s.str_at('stage'))
					view_slot:    s.int_at('view_slot', 0)
					sampler_slot: s.int_at('sampler_slot', 0)
					glsl_name:    s.str_at('glsl_name')
				}
			}
			out << ReflectedProgram{
				slang:         slang
				vertex_path:   vpath
				fragment_path: fpath
				compute_path:  cpath
				variant:       ShaderVariant{
					program:        p.str_at('name')
					dialect:        dialect
					vertex:         vertex
					fragment:       fragment
					compute:        compute
					attrs:          attrs
					uniform_blocks: ubs
					views:          views
					samplers:       samplers
					pairs:          pairs
				}
			}
		}
	}
	return out
}
