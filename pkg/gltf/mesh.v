module gltf

import volery.pkg.mesh
import volery.pkg.math as vmath
import volery.pkg.image
import x.json2

fn floats(o map[string]json2.Any, key string) ![]f32 {
	mut out := []f32{}
	for v in json_array(o, key)! {
		out << f32(meta_number(v, key)!)
	}
	return out
}

fn (r &Reader) read_meshes(root map[string]json2.Any, material_count int) ![]GltfMesh {
	mut out := []GltfMesh{}
	for item in json_array(root, 'meshes')! {
		m := object(item)!
		mut primitives := []GltfPrimitive{}
		for raw in json_array(m, 'primitives')! {
			p := object(raw)!
			mode := integer(p, 'mode', 4)!
			if mode > 6 {
				return error('gltf: invalid primitive mode ${mode}')
			}
			material := integer(p, 'material', -1)!
			if material != -1 {
				check_index(material, material_count, 'primitive.material')!
			}
			attributes := object(p['attributes'] or { return error('gltf: missing primitive attributes') })!
			mut columns := map[string]AccessorData{}
			for semantic, index in attributes {
				columns[semantic] = r.vertex_column(int_value(index)!)!
			}
			for semantic in columns.keys() {
				if semantic.starts_with('JOINTS_') {
					pair := semantic.replace('JOINTS_', 'WEIGHTS_')
					if pair !in columns {
						return error('gltf: ${semantic} requires ${pair}')
					}
				} else if semantic.starts_with('WEIGHTS_') {
					pair := semantic.replace('WEIGHTS_', 'JOINTS_')
					if pair !in columns {
						return error('gltf: ${semantic} requires ${pair}')
					}
				}
			}
			position := columns['POSITION'] or { return error('gltf: primitive requires POSITION') }
			if position.kind != 'VEC3' || position.component_type != 5126 {
				return error('gltf: POSITION requires float VEC3 (quantization is not supported)')
			}
			if position.min.len != 3 || position.max.len != 3 {
				return error('gltf: POSITION requires min and max bounds')
			}
			topology := match mode {
				0 { mesh.PrimitiveTopology.point_list }
				1, 2 { mesh.PrimitiveTopology.line_list }
				3 { mesh.PrimitiveTopology.line_strip }
				5 { mesh.PrimitiveTopology.triangle_strip }
				else { mesh.PrimitiveTopology.triangle_list }
			}
			mut decoded := mesh.Mesh.new(topology, image.RenderAssetUsages{})
			for semantic, column in columns {
				if column.count != position.count {
					return error('gltf: primitive attribute counts differ')
				}
				insert_column(mut decoded, semantic, column)!
			}
			mut indices := []u32{}
			index_accessor := integer(p, 'indices', -1)!
			if index_accessor != -1 {
				a := r.nonvertex_column(index_accessor)!
				if a.kind != 'SCALAR' || a.component_type !in [5121, 5123, 5125] || a.normalized {
					return error('gltf: indices require unsigned nonnormalized SCALAR')
				}
				for value in a.values {
					if value >= position.count {
						return error('gltf: primitive index outside vertex count')
					}
					indices << u32(value)
				}
			} else {
				indices = []u32{len: position.count, init: u32(index)}
			}
			if (mode == 1 && indices.len % 2 != 0) || (mode == 4 && indices.len % 3 != 0)
				|| (mode in [2, 3] && indices.len < 2)
				|| (mode in [5, 6] && indices.len < 3) {
				return error('gltf: primitive count does not fit mode')
			}
			if mode == 2 {
				mut lines := []u32{}
				for i in 0 .. indices.len {
					lines << indices[i]
					lines << indices[(i + 1) % indices.len]
				}
				indices = lines.clone()
			} else if mode == 6 {
				mut triangles := []u32{}
				for i in 1 .. indices.len - 1 {
					triangles << [indices[0], indices[i], indices[i + 1]]
				}
				indices = triangles.clone()
			}
			if index_accessor != -1 || mode in [2, 6] {
				decoded.insert_indices(mesh.indices_u32(indices))
			}
			mut targets := []map[string]AccessorData{}
			for target in json_array(p, 'targets')! {
				mut target_columns := map[string]AccessorData{}
				for semantic, index in object(target)! {
					if semantic !in ['POSITION', 'NORMAL', 'TANGENT'] {
						return error('gltf: unsupported morph target semantic ${semantic}')
					}
					if semantic !in columns {
						return error('gltf: morph target ${semantic} requires base attribute')
					}
					a := r.vertex_column(int_value(index)!)!
					if a.count != position.count || a.kind != 'VEC3' || a.component_type != 5126 {
						return error('gltf: morph targets require matching float VEC3')
					}
					target_columns[semantic] = a
				}
				targets << target_columns
			}
			if targets.len > 0 {
				// Bevy's loader: the displacements become the mesh's morph
				// targets, target by target, vertex by vertex.
				decoded.set_morph_targets(morph_attributes_of(targets, position.count))!
				// The names conventionally in the mesh's extras.targetNames.
				if extras := m['extras'] {
					if extras is map[string]json2.Any {
						if names := extras['targetNames'] {
							if names is []json2.Any {
								decoded.set_morph_target_names(names.map(it.str()))
							}
						}
					}
				}
			}
			primitives << GltfPrimitive{
				mesh:       decoded
				material:   material
				extras:     meta_optional(p, 'extras')
				attributes: columns
				targets:    targets
			}
		}
		if primitives.len == 0 {
			return error('gltf: mesh must contain primitives')
		}
		weights := floats(m, 'weights')!
		decoded_mesh := GltfMesh{
			name:       text(m, 'name', '')!
			primitives: primitives
			weights:    weights
			extras:     meta_optional(m, 'extras')
		}
		target_count := mesh_morph_count(decoded_mesh)!
		if 'weights' in m && (weights.len == 0 || weights.len != target_count) {
			return error('gltf: mesh weights must match morph target count')
		}
		out << decoded_mesh
	}
	return out
}

// morph_attributes_of converts decoded target columns to `MorphAttributes`
// (absent semantics are zero displacements).
fn morph_attributes_of(targets []map[string]AccessorData, vertex_count int) []mesh.MorphAttributes {
	mut out := []mesh.MorphAttributes{cap: targets.len * vertex_count}
	for target in targets {
		for v in 0 .. vertex_count {
			mut a := mesh.MorphAttributes{}
			if c := target['POSITION'] {
				a.position = morph_vec3(c, v)
			}
			if c := target['NORMAL'] {
				a.normal = morph_vec3(c, v)
			}
			if c := target['TANGENT'] {
				a.tangent = morph_vec3(c, v)
			}
			out << a
		}
	}
	return out
}

fn morph_vec3(c AccessorData, v int) vmath.Vec3 {
	return vmath.Vec3{f32(c.values[v * 3]), f32(c.values[v * 3 + 1]), f32(c.values[v * 3 + 2])}
}

// mesh_morph_count treats primitives without targets as zero deltas for every
// target, while requiring the same target count on primitives that define them.
fn mesh_morph_count(m GltfMesh) !int {
	mut count := 0
	for primitive in m.primitives {
		if primitive.targets.len == 0 {
			continue
		}
		if count != 0 && primitive.targets.len != count {
			return error('gltf: inconsistent primitive morph target counts')
		}
		count = primitive.targets.len
	}
	return count
}

fn insert_column(mut m mesh.Mesh, source_semantic string, a AccessorData) ! {
	semantic := canonical_semantic(source_semantic)!
	if semantic == '' {
		return
	}
	mut attribute := mesh.attribute_position
	mut width := 0
	match semantic {
		'POSITION' { width = 3 }
		'NORMAL' {
			attribute = mesh.attribute_normal
			width = 3
		}
		'TANGENT' {
			attribute = mesh.attribute_tangent
			width = 4
		}
		'TEXCOORD_0' {
			attribute = mesh.attribute_uv_0
			width = 2
		}
		'TEXCOORD_1' {
			attribute = mesh.attribute_uv_1
			width = 2
		}
		'COLOR_0' {
			attribute = mesh.attribute_color
			width = a.components
		}
		'WEIGHTS_0' {
			attribute = mesh.attribute_joint_weight
			width = 4
		}
		'JOINTS_0' {
			if a.kind != 'VEC4' || a.component_type !in [5121, 5123] || a.normalized {
				return error('gltf: JOINTS_0 requires unsigned byte/short VEC4')
			}
			if source_semantic != semantic {
				return
			}
			mut values := [][4]u16{}
			for i in 0 .. a.count {
				values << [u16(a.values[i * 4]), u16(a.values[i * 4 + 1]), u16(a.values[i * 4 + 2]),
					u16(a.values[i * 4 + 3])]!
			}
			m.try_insert_attribute(mesh.attribute_joint_index, mesh.uint16x4(values))!
			return
		}
		else { return }
	}
	if a.kind != 'VEC${width}' || width !in [2, 3, 4]
		|| (semantic == 'COLOR_0' && width !in [3, 4]) {
		return error('gltf: invalid ${semantic} accessor shape')
	}
	if semantic in ['NORMAL', 'TANGENT'] && a.component_type != 5126 {
		return error('gltf: ${semantic} requires float components')
	}
	if semantic in ['TEXCOORD_0', 'TEXCOORD_1', 'COLOR_0', 'WEIGHTS_0']
		&& !(a.component_type == 5126 || (a.component_type in [5121, 5123] && a.normalized)) {
		return error('gltf: ${semantic} requires float or normalized unsigned components')
	}
	if semantic in ['COLOR_0', 'WEIGHTS_0'] {
		for value in a.values {
			if value < 0 || value > 1 {
				return error('gltf: ${source_semantic} values must be in [0, 1]')
			}
		}
	}
	if semantic == 'TANGENT' {
		for i in 0 .. a.count {
			if a.values[i * 4 + 3] !in [f64(-1), 1] {
				return error('gltf: TANGENT.w must be -1 or 1')
			}
		}
	}
	if source_semantic != semantic {
		return
	}
	if width == 2 {
		mut values := [][2]f32{}
		for i in 0 .. a.count {
			values << [f32(a.values[i * 2]), f32(a.values[i * 2 + 1])]!
		}
		m.try_insert_attribute(attribute, mesh.float32x2(values))!
	} else if width == 3 && semantic != 'COLOR_0' {
		mut values := [][3]f32{}
		for i in 0 .. a.count {
			values << [f32(a.values[i * 3]), f32(a.values[i * 3 + 1]), f32(a.values[i * 3 + 2])]!
		}
		m.try_insert_attribute(attribute, mesh.float32x3(values))!
	} else {
		mut values := [][4]f32{}
		for i in 0 .. a.count {
			values << [f32(a.values[i * width]), f32(a.values[i * width + 1]),
				f32(a.values[i * width + 2]),
				if width == 4 { f32(a.values[i * width + 3]) } else { f32(1) }]!
		}
		m.try_insert_attribute(attribute, mesh.float32x4(values))!
	}
}

// Higher standard sets remain decoded in attributes but obey the same format
// rules as the sets supported by Mesh. Application-defined semantics start "_".
fn canonical_semantic(name string) !string {
	if name.starts_with('_') {
		return ''
	}
	if name in ['POSITION', 'NORMAL', 'TANGENT'] {
		return name
	}
	for prefix in ['TEXCOORD_', 'COLOR_', 'JOINTS_', 'WEIGHTS_'] {
		if name.starts_with(prefix) {
			suffix := name[prefix.len..]
			if suffix.len == 0 || suffix.len > 9 || (suffix.len > 1 && suffix[0] == `0`) {
				return error('gltf: invalid indexed semantic ${name}')
			}
			for c in suffix.bytes() {
				if c < `0` || c > `9` {
					return error('gltf: invalid indexed semantic ${name}')
				}
			}
			if name == 'TEXCOORD_1' {
				return name
			}
			return '${prefix}0'
		}
	}
	return error('gltf: invalid attribute semantic ${name}')
}
