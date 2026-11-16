module gltf_scene

import volery.pkg.gltf
import volery.pkg.mesh

fn test_missing_normals_are_flat_and_source_attributes_remain_unchanged() ! {
	mut source := mesh.Mesh{}
	source.insert_attribute(mesh.attribute_position,
		mesh.float32x3([[f32(0), 0, 0]!, [f32(1), 0, 0]!, [f32(0), 1, 0]!, [f32(0), 0, 1]!]))
	source.insert_attribute(mesh.attribute_color, mesh.float32x4([
		[f32(1), 0, 0, 1]!,
		[f32(0), 1, 0, 1]!,
		[f32(0), 0, 1, 1]!,
		[f32(1), 1, 1, 1]!,
	]))
	source.insert_indices(mesh.indices_u16([u16(0), 1, 2, 0, 3, 1]))
	original_color := source.attribute(mesh.attribute_color)?.data.clone()
	result := prepare_render_mesh(&source, gltf.GltfMaterial{})!
	assert source.count_vertices() == 4
	assert !source.contains_attribute(mesh.attribute_normal.id)
	assert source.indices()?.to_u32() == [u32(0), 1, 2, 0, 3, 1]
	assert source.attribute(mesh.attribute_color)?.data == original_color
	assert result.count_vertices() == 6
	normals := result.attribute(mesh.attribute_normal)?.as_float3()?
	assert normals[..3] == [[f32(0), 0, 1]!, [f32(0), 0, 1]!, [f32(0), 0, 1]!]
	assert normals[3..] == [[f32(0), 1, 0]!, [f32(0), 1, 0]!, [f32(0), 1, 0]!]
	assert !result.contains_attribute(mesh.attribute_tangent.id)
}

fn test_uv1_mikk_generation_restores_both_original_uv_channels() ! {
	mut source := mesh.Mesh{}
	source.insert_attribute(mesh.attribute_position,
		mesh.float32x3([[f32(0), 0, 0]!, [f32(1), 0, 0]!, [f32(0), 1, 0]!]))
	source.insert_attribute(mesh.attribute_normal,
		mesh.float32x3([[f32(0), 0, 1]!, [f32(0), 0, 1]!, [f32(0), 0, 1]!]))
	uv0 := mesh.float32x2([[f32(0), 0]!, [f32(0), 1]!, [f32(1), 0]!])
	uv1 := mesh.float32x2([[f32(0), 0]!, [f32(1), 0]!, [f32(0), 1]!])
	source.insert_attribute(mesh.attribute_uv_0, uv0)
	source.insert_attribute(mesh.attribute_uv_1, uv1)
	source.insert_indices(mesh.indices_u16([u16(0), 1, 2]))
	result := prepare_render_mesh(&source, gltf.GltfMaterial{
		normal_texture: gltf.TextureInfo{ index: 0, tex_coord: 1 }
	})!
	assert !source.contains_attribute(mesh.attribute_tangent.id)
	assert result.attribute(mesh.attribute_uv_0)?.data == uv0.data
	assert result.attribute(mesh.attribute_uv_1)?.data == uv1.data
	tangents := result.attribute(mesh.attribute_tangent)?.as_float4()?
	for tangent in tangents {
		assert tangent[0] == 1 && tangent[1] == 0 && tangent[2] == 0
	}
}

fn test_triangle_strip_normalization_preserves_front_face_parity() ! {
	mut source := mesh.Mesh{ primitive_topology: .triangle_strip }
	source.insert_attribute(mesh.attribute_position, mesh.float32x3([
		[f32(0), 0, 0]!,
		[f32(1), 0, 0]!,
		[f32(0), 1, 0]!,
		[f32(1), 1, 0]!,
	]))
	result := prepare_render_mesh(&source, gltf.GltfMaterial{})!
	assert source.primitive_topology == .triangle_strip
	assert result.primitive_topology == .triangle_list
	for normal in result.attribute(mesh.attribute_normal)?.as_float3()? {
		assert normal[0] == 0 && normal[1] == 0 && normal[2] == 1
	}
}

fn test_missing_uv_and_conflicting_generated_bases_fail_without_source_mutation() {
	mut source := mesh.Mesh{}
	source.insert_attribute(mesh.attribute_position,
		mesh.float32x3([[f32(0), 0, 0]!, [f32(1), 0, 0]!, [f32(0), 1, 0]!]))
	if _ := prepare_render_mesh(&source, gltf.GltfMaterial{
		normal_texture: gltf.TextureInfo{ index: 0 }
	}) {
		assert false
	}
	assert !source.contains_attribute(mesh.attribute_normal.id)
	assert !source.contains_attribute(mesh.attribute_tangent.id)
	if _ := tangent_channel(gltf.GltfMaterial{
		normal_texture: gltf.TextureInfo{ index: 0 }
		clearcoat:      gltf.GltfClearcoat{
			factor:         1
			normal_texture: gltf.TextureInfo{ index: 1, tex_coord: 1 }
		}
	}) {
		assert false
	}
}
