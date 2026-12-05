module gltf_scene

import volery.pkg.gltf
import volery.pkg.math
import volery.pkg.mesh

// Rendering preparation is deliberately separate from the pure reader. Mesh
// operations replace attribute arrays/data; clone_mesh keeps the source intact.
fn prepare_render_mesh(source &mesh.Mesh, material gltf.GltfMaterial) !mesh.Mesh {
	mut result := source.clone_mesh()
	if result.primitive_topology == .triangle_strip {
		indices := if values := result.indices() {
			values.to_u32()
		} else {
			[]u32{len: result.count_vertices(), init: u32(index)}
		}
		mut triangles := []u32{}
		for i in 2 .. indices.len {
			a := indices[i - 2]
			b := indices[i - 1]
			c := indices[i]
			if a == b || b == c || c == a {
				continue
			}
			if i % 2 == 0 {
				triangles << [a, b, c]
			} else {
				triangles << [b, a, c]
			}
		}
		result.primitive_topology = .triangle_list
		result.insert_indices(mesh.indices_u32(triangles))
	}
	if result.primitive_topology != .triangle_list {
		// Points/lines have no triangle normal. Keep topology/data honest;
		// renderer support is a separate pipeline capability.
		return result
	}
	if !result.contains_attribute(mesh.attribute_normal.id) {
		result.duplicate_vertices()
		result.compute_flat_normals()
	}
	if !result.contains_attribute(mesh.attribute_tangent.id) {
		channel := tangent_channel(material)!
		if channel != -1 {
			generate_tangents_for_channel(mut result, channel)!
		}
	}
	if source.has_morph_targets() && result.count_vertices() != source.count_vertices() {
		// Generated flat normals or tangent splits duplicate vertices; the
		// displacements are per source vertex.
		return error('gltf_scene: morph targets need authored normals (and tangents for normal maps)')
	}
	return result
}

fn texture_channel(texture gltf.TextureInfo) int {
	return if texture.transform.tex_coord == -1 {
		texture.tex_coord
	} else {
		texture.transform.tex_coord
	}
}

fn tangent_channel(material gltf.GltfMaterial) !int {
	if material.unlit {
		return -1
	}
	mut channels := []int{}
	if material.normal_texture.index != -1 {
		channels << texture_channel(material.normal_texture)
	}
	if coat := material.clearcoat {
		if coat.factor > 0 && coat.normal_texture.index != -1 {
			channels << texture_channel(coat.normal_texture)
		}
	}
	if anisotropy := material.anisotropy {
		if anisotropy.strength > 0 {
			channels << if anisotropy.texture.index != -1 {
				texture_channel(anisotropy.texture)
			} else if channels.len != 0 {
				channels[0]
			} else {
				0
			}
		}
	}
	if channels.len == 0 {
		return -1
	}
	for channel in channels {
		if channel != channels[0] || channel !in [0, 1] {
			return error('gltf_scene: one generated tangent basis cannot represent mixed texture UV channels')
		}
	}
	return channels[0]
}

fn generate_tangents_for_channel(mut target mesh.Mesh, channel int) ! {
	if channel == 0 {
		target.generate_tangents()!
		return
	}
	selected := target.attribute(mesh.attribute_uv_1) or {
		return error('gltf_scene: tangent generation requires TEXCOORD_1')
	}
	if original := target.attribute(mesh.attribute_uv_0) {
		// Mikk consumes UV0 and may split vertices. Swap both channels so every
		// original attribute follows those splits, then swap them back.
		target.insert_attribute(mesh.attribute_uv_0, selected)
		target.insert_attribute(mesh.attribute_uv_1, original)
		target.generate_tangents()!
		uv0 := target.attribute(mesh.attribute_uv_1) or { return error('missing copied UV0') }
		uv1 := target.attribute(mesh.attribute_uv_0) or { return error('missing copied UV1') }
		target.insert_attribute(mesh.attribute_uv_0, uv0)
		target.insert_attribute(mesh.attribute_uv_1, uv1)
	} else {
		target.insert_attribute(mesh.attribute_uv_0, selected)
		target.generate_tangents()!
		target.remove_attribute(mesh.attribute_uv_0.id)
	}
}

// gltf_conversion_mat4 is the half turn about Y as a matrix (Bevy's
// `GltfConvertCoordinates::conversion_mat4`).
const gltf_conversion_mat4 = math.mat4_from_scale(math.Vec3{-1, 1, -1})

// convert_mesh_coordinates turns a mesh asset half a turn about Y (Bevy's
// `ConvertCoordinates` on positions, normals, tangents and morph targets):
// x and z are negated, a tangent's handedness kept.
fn convert_mesh_coordinates(mut m mesh.Mesh) {
	for attr in [mesh.attribute_position, mesh.attribute_normal] {
		if values := m.attribute(attr) {
			if v := values.as_float3() {
				m.insert_attribute(attr, mesh.float32x3(v.map([-it[0], it[1], -it[2]]!)))
			}
		}
	}
	if values := m.attribute(mesh.attribute_tangent) {
		if v := values.as_float4() {
			m.insert_attribute(mesh.attribute_tangent, mesh.float32x4(v.map([-it[0], it[1], -it[2],
				it[3]]!)))
		}
	}
	for mut t in m.morph_targets {
		t.position = math.Vec3{-t.position.x, t.position.y, -t.position.z}
		t.normal = math.Vec3{-t.normal.x, t.normal.y, -t.normal.z}
		t.tangent = math.Vec3{-t.tangent.x, t.tangent.y, -t.tangent.z}
	}
}
