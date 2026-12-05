module pbr

import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.shader
import volery.pkg.transform
import volery.shaders.gen

// The skinned and morphed vertex stage (skinning.glsl, morph.glsl) compiles
// for the storage-buffer backends, with the joints, weights and targets at
// the mesh group's views 17-19, and leaves unskinned variants unchanged.
fn test_skinned_and_morphed_mesh_variants_compile() {
	t := gen.table()
	base := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS', true)]
	for module_name in ['pbr::render::mesh', 'pbr::render::standard_material'] {
		for d in [shader.Dialect.metal_macos, .hlsl5, .glsl430] {
			plain := t.get(module_name, d, base) or { panic('${module_name} ${d}: ${err}') }
			assert !plain.views.any(it.slot in [17, 18, 19])
			mut skinned_defs := base.clone()
			skinned_defs << shader.def_bool('SKINNED', true)
			skinned := t.get(module_name, d, skinned_defs) or {
				panic('${module_name} ${d} skinned: ${err}')
			}
			assert skinned.views.any(it.slot == 17 && it.kind == .storage_buffer)
			mut morph_defs := base.clone()
			morph_defs << shader.def_bool('MORPH_TARGETS', true)
			morphed := t.get(module_name, d, morph_defs) or {
				panic('${module_name} ${d} morphed: ${err}')
			}
			assert morphed.views.any(it.slot == 18 && it.kind == .storage_buffer)
			assert morphed.views.any(it.slot == 19 && it.kind == .storage_buffer)
			mut both := skinned_defs.clone()
			both << shader.def_bool('MORPH_TARGETS', true)
			both << shader.def_bool('VERTEX_TANGENTS', true)
			b := t.get(module_name, d, both) or { panic('${module_name} ${d} both: ${err}') }
			assert b.views.filter(it.slot in [17, 18, 19]).len == 3
		}
	}
}

// GL 4.1 (SKINS_USE_UNIFORM_BUFFERS, T11i): the joints, weights and
// targets are data textures in views 17-19 (last frame's joints and
// weights in 16 and 15 for motion vectors), read in the vertex stage
// through sampler 3, which no fragment stage uses; the lightmap reads
// through sampler 0.
fn test_gl41_skinned_and_morphed_variants_use_data_textures() {
	t := gen.table()
	gl := [shader.def_bool('SKINS_USE_UNIFORM_BUFFERS', true), shader.def_bool('SKINNED', true),
		shader.def_bool('MORPH_TARGETS', true)]
	batch := shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
	mut forward := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS', true),
		shader.def_bool('VERTEX_UVS_A', true), shader.def_bool('VERTEX_UVS_B', true),
		shader.def_bool('VERTEX_TANGENTS', true), batch]
	forward << gl
	mut prepass := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_UVS_A', true),
		shader.def_bool('NORMAL_PREPASS', true), shader.def_bool('VERTEX_TANGENTS', true),
		shader.def_bool('MOTION_VECTOR_PREPASS', true)]
	prepass << gl
	mut shadow := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_UVS_A', true)]
	shadow << gl
	for module_name, defs in {
		'pbr::render::standard_material': forward
		'pbr::render::mesh':              forward
		'pbr::render::prepass':           prepass
		'pbr::render::shadow':            shadow
	} {
		v := t.get(module_name, .glsl410, defs) or { panic('${module_name}: ${err}') }
		mut slots := [17, 18, 19]
		if module_name == 'pbr::render::prepass' {
			slots << [15, 16]
		}
		for slot in slots {
			assert v.views.any(it.slot == slot && it.kind == .texture && it.stage == .vertex), '${module_name} view ${slot}'
			assert v.pairs.any(it.view_slot == slot && it.sampler_slot == 3 && it.stage == .vertex), '${module_name} pair ${slot}'
		}
		assert v.samplers.filter(it.slot == 3).all(it.stage == .vertex), module_name
		assert !v.views.any(it.kind == .storage_buffer), module_name
	}
	// Without skinning the GL 4.1 forward shader samples the lightmap (view
	// 14) through sampler 0 and leaves sampler 3 unused.
	plain := t.get('pbr::render::standard_material', .glsl410, [
		shader.def_bool('VERTEX_POSITIONS', true),
		shader.def_bool('VERTEX_UVS_B', true),
		batch,
	]) or { panic(err) }
	assert plain.pairs.any(it.view_slot == 14 && it.sampler_slot == 0)
	assert !plain.samplers.any(it.slot == 3)
}

fn translate(x f32) math.Mat4 {
	return math.mat4_from_translation(math.vec3(x, 0, 0))
}

// Joint matrices are `joint world * inverse bind pose`, at the skin's
// offset in the frame's buffer (Bevy's `extract_skins`).
fn test_extract_skin_joint_matrices_and_offsets() {
	mut w := ecs.World.new()
	mut poses := asset.Assets.new[mesh.SkinnedMeshInverseBindposes]()
	ib := poses.add(mesh.SkinnedMeshInverseBindposes{[translate(-1), translate(-2)]})
	w.insert_resource(poses)
	j0 := w.spawn(transform.global_from_xyz(3, 0, 0))
	j1 := w.spawn(transform.global_from_xyz(5, 0, 0))
	e := w.spawn(mesh.SkinnedMesh{ib, [j0, j1]})
	plain := w.spawn(transform.GlobalTransform{})
	mut d := SkinMorphData{}
	d.clear()
	d.init(w)
	assert d.extract_skin(w, plain) == no_index
	assert d.extract_skin(w, e) == 0
	assert d.extract_skin(w, e) == 2
	assert d.joints.len == 4
	assert d.joints[0].transform_point3(math.Vec3{}).x == 2 // 3 - 1
	assert d.joints[1].transform_point3(math.Vec3{}).x == 3 // 5 - 2
}

fn skinned_quad() mesh.Mesh {
	mut m := mesh.Mesh.new(.triangle_list, image.RenderAssetUsages{})
	m.insert_attribute(mesh.attribute_position, mesh.float32x3([[f32(0), 0, 0]!, [f32(1), 0, 0]!,
		[f32(0), 1, 0]!, [f32(1), 1, 0]!]))
	m.insert_attribute(mesh.attribute_joint_index, mesh.uint16x4([[u16(0), 0, 0, 0]!,
		[u16(0), 0, 0, 0]!, [u16(1), 0, 0, 0]!, [u16(1), 0, 0, 0]!]))
	m.insert_attribute(mesh.attribute_joint_weight, mesh.float32x4([
		[f32(1), 0, 0, 0]!,
		[f32(1), 0, 0, 0]!,
		[f32(1), 0, 0, 0]!,
		[f32(1), 0, 0, 0]!,
	]))
	return m
}

// The culling box follows the joints (Bevy's skinned mesh bounds).
fn test_skinned_mesh_bounds_follow_joints() {
	m := skinned_quad()
	layout := m.get_mesh_vertex_buffer_layout()
	assert skinned_layout(&layout)
	b := skinned_mesh_bounds(&m, [math.mat4_identity, math.mat4_identity]) or { panic('none') }
	assert b.joints == [0, 1]
	rest := b.world_bounds([math.mat4_identity, math.mat4_identity], math.mat4_identity) or {
		panic('none')
	}
	assert rest.center.to_vec3() == math.vec3(0.5, 0.5, 0)
	moved := b.world_bounds([math.mat4_identity, translate(10)], math.mat4_identity) or {
		panic('none')
	}
	assert moved.center.x == 5.5 && moved.half_extents.x == 5.5
}
