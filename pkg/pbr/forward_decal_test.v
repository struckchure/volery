module pbr

import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader
import volery.shaders.gen

// Bevy's decal quad: a unit rectangle facing +Y, with tangents.
fn test_forward_decal_mesh_faces_up_with_tangents() ! {
	m := forward_decal_mesh()!
	normals := m.attribute(mesh.attribute_normal) or { panic('no normals') }.as_float3() or {
		panic('normals')
	}
	for n in normals {
		assert f32_abs(n[0]) < 0.0001 && f32_abs(n[1] - 1) < 0.0001 && f32_abs(n[2]) < 0.0001
	}
	positions := m.attribute(mesh.attribute_position) or { panic('no positions') }.as_float3() or {
		panic('positions')
	}
	for p in positions {
		assert f32_abs(p[1]) < 0.0001
		assert f32_abs(f32_abs(p[0]) - 0.5) < 0.0001 && f32_abs(f32_abs(p[2]) - 0.5) < 0.0001
	}
	assert m.attribute(mesh.attribute_tangent) != none
}

fn f32_abs(x f32) f32 {
	return if x < 0 { -x } else { x }
}

// The extension draws with an always-passing depth test, FORWARD_DECAL, no
// prepass and no shadows (Bevy's `ForwardDecalMaterialExt`), and its
// specialization reaches the extended material's raster state.
fn test_forward_decal_extension_specialization() {
	e := ForwardDecalMaterialExt{
		depth_fade_factor: 1
	}
	s := material_specialization(&e)
	assert s.shader_defs.any(it.name == 'FORWARD_DECAL')
	compare := s.depth_compare or { panic('no depth compare') }
	assert compare == render.CompareFunction.always
	raster := s.raster_state() or { panic('no raster state') }
	assert raster.depth_compare or { render.CompareFunction.never } == .always
	assert raster.cull_mode or { render.Face.front } == .back
	prepass, shadows := extension_passes[ForwardDecalMaterialExt]()
	assert !prepass && !shadows
	// Materials without a depth compare keep the pipeline's.
	assert MaterialSpecialization{}.raster_state() == none
	assert material_raster_key(raster) != material_raster_key(MaterialRasterState{
		cull_mode: .back
	})
}

// The forward decal variant compiles on every dialect: the prepass depth in
// view 3, the extension block 5, the mesh transform in flat outputs; on GL
// 4.1 it stays within sixteen images.
fn test_forward_decal_variants_on_every_dialect() {
	t := gen.table()
	for d in shader.all_dialects() {
		mut defs := [shader.def_bool('VERTEX_POSITIONS', true),
			shader.def_bool('VERTEX_NORMALS', true), shader.def_bool('VERTEX_UVS_A', true),
			shader.def_bool('VERTEX_TANGENTS', true), shader.def_bool('MATERIAL_EXTENSION', true),
			shader.def_bool('FORWARD_DECAL', true), shader.def_bool('DEPTH_PREPASS', true),
			shader.def_bool('AREA_LIGHT_LUTS', true), shader.def_bool('LIGHT_TEXTURES', true)]
		if d == .glsl410 {
			defs << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
		}
		v := t.get('pbr::render::standard_material', d, defs) or { panic('${d}: ${err}') }
		assert v.views.any(it.slot == 3 && it.stage == .fragment)
		assert v.uniform_blocks.any(it.slot == extension_uniform_slot)
		if d == .glsl410 {
			assert v.pairs.filter(it.stage == .fragment).len <= 16
		}
	}
}
