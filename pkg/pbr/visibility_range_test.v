module pbr

import volery.shaders.gen
import volery.pkg.camera
import volery.pkg.math
import volery.pkg.shader

// T11ah: the range rides in the mesh uniform's padding as four halves.
fn test_f32_to_f16_bits() {
	assert f32_to_f16_bits(0) == 0
	assert f32_to_f16_bits(1) == 0x3c00
	assert f32_to_f16_bits(-2) == 0xc000
	assert f32_to_f16_bits(3) == 0x4200
	assert f32_to_f16_bits(0.5) == 0x3800
	assert f32_to_f16_bits(65504) == 0x7bff
	assert f32_to_f16_bits(1.0e6) == 0x7c00 // past the largest half: infinity
	assert f32_to_f16_bits(1.0e-9) == 0 // subnormal: flushed
	// 1 + 2^-11 is halfway between 1 and the next half: ties to even.
	assert f32_to_f16_bits(1.00048828125) == 0x3c00
	assert f32_to_f16_bits(1.0014648) == 0x3c02
}

fn test_mesh_uniform_visibility_range() {
	mut u := MeshUniform.new(math.Affine3A{}, math.Affine3A{}, 0)
	flags := u.flags
	u.set_visibility_range(camera.VisibilityRange{
		start_margin: camera.DistanceRange{3, 4}
		end_margin:   camera.DistanceRange{8, 9}
	})
	assert u.flags == flags
	assert u.visibility_range == [u32(0x4200) | u32(0x4400) << 16, u32(0x4800) | u32(0x4880) << 16]!
	u.set_visibility_range(camera.VisibilityRange{
		use_aabb: true
	})
	assert u.flags & mesh_flags_aabb_based_visibility_range_bit != 0
	assert sizeof(MeshUniform) == mesh_uniform_size
	// Only crossfading ranges take the dithered pipeline.
	assert !RenderMeshInstance{}.has_crossfading_visibility_range()
	assert !RenderMeshInstance{
		visibility_range: camera.VisibilityRange.abrupt(0, 5)
	}.has_crossfading_visibility_range()
	assert RenderMeshInstance{
		visibility_range: camera.VisibilityRange{
			end_margin: camera.DistanceRange{3, 4}
		}
	}.has_crossfading_visibility_range()
}

// The dithered forward and default mesh programs compile on every dialect,
// GL 4.1's uniform batch included, and add no binding.
fn test_visibility_range_dither_compiles() {
	t := gen.table()
	for d in [shader.Dialect.metal_macos, .glsl410, .glsl430, .hlsl5] {
		mut defs := [shader.def_bool('VERTEX_POSITIONS', true),
			shader.def_bool('VERTEX_NORMALS', true)]
		if d == .glsl410 {
			defs << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
		}
		for module in ['pbr::render::standard_material', 'pbr::render::mesh'] {
			plain := t.get(module, d, defs) or { panic('${module} ${d}: ${err}') }
			mut dither_defs := defs.clone()
			dither_defs << shader.def_bool('VISIBILITY_RANGE_DITHER', true)
			dithered := t.get(module, d, dither_defs) or { panic('${module} ${d} dither: ${err}') }
			assert dithered.views.len == plain.views.len, '${module} ${d}'
			assert dithered.uniform_blocks.len == plain.uniform_blocks.len, '${module} ${d}'
		}
	}
}

// Shadows and prepasses draw an auxiliary mesh only in range of the view's
// camera (Bevy's views draw the entities in their `VisibleEntityRanges`).
fn test_auxiliary_mesh_in_visibility_range() {
	assert AuxiliaryMesh{}.in_visibility_range(math.Vec3{100, 0, 0})
	m := AuxiliaryMesh{
		visibility_range: camera.VisibilityRange{
			start_margin: camera.DistanceRange{3, 4}
			end_margin:   camera.DistanceRange{8, 9}
		}
		range_position:   math.vec3a(0, 1, 0)
	}
	assert !m.in_visibility_range(math.Vec3{0, 3, 0})
	assert m.in_visibility_range(math.Vec3{0, 6, 0})
	assert !m.in_visibility_range(math.Vec3{0, 11, 0})
}
