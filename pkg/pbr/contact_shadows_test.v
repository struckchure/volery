module pbr

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.shape
import volery.pkg.transform
import volery.shaders.gen

fn contact_test_f32(bytes []u8, index int) f32 {
	return unsafe { *(&f32(&bytes[index * 4])) }
}

// ContactShadows has Bevy's defaults and requires the depth prepass.
fn test_contact_shadows_defaults_and_required_depth_prepass() ! {
	cs := ContactShadows{}
	assert cs.linear_steps == 16 && cs.thickness == f32(0.1) && cs.length == f32(0.3)
	mut world := ecs.World.new()
	view := world.spawn(ContactShadows{})
	assert world.get[environment.DepthPrepass](view) != none
}

// The view's settings and each light's flag reach the packed lighting:
// block 6 reserved.yzw and texel 3's y of the light record.
fn test_contact_shadows_extracted_and_packed() ! {
	mut world := ecs.World.new()
	view := world.spawn(ContactShadows{
		linear_steps: 8
		thickness:    0.25
		length:       0.5
	})
	world.spawn(light.DirectionalLight{
		illuminance:             1
		contact_shadows_enabled: true
	})
	point := world.spawn(light.PointLight{
		intensity: 1
		range:     2
	})
	world.insert(point, transform.GlobalTransform{
		affine: math.affine3a_from_translation(math.Vec3{0, 0, -3})
	})!
	data := extract_physical_lighting(mut world, view, camera.Projection{}, math.mat4_identity)!
	cs := data.contact_shadows or { panic('expected the view ContactShadows') }
	assert cs.linear_steps == 8
	assert data.lights.len == 2
	assert data.lights[0].contact_shadows && !data.lights[1].contact_shadows
	packed := pack_physical_lighting(data)!
	assert packed.uniform[13] == 8 && packed.uniform[14] == f32(0.25)
		&& packed.uniform[15] == f32(0.5)
	values := packed.texture.data
	assert contact_test_f32(values, 13) == 1 // light 0, texel 3, y
	assert contact_test_f32(values, 16 + 13) == 0

	// Without the component: steps 0 (off).
	other := world.spawn_empty()
	plain := pack_physical_lighting(extract_physical_lighting(mut world, other, camera.Projection{},
		math.mat4_identity)!)!
	assert plain.uniform[13] == 0 && plain.uniform[14] == 0 && plain.uniform[15] == 0
}

fn test_contact_shadows_reject_invalid_settings() {
	if _ := pack_physical_lighting(PhysicalLighting{
		contact_shadows: ContactShadows{
			thickness: -1
		}
	})
	{
		assert false
	}
}

// The forward program with contact shadows compiles on every dialect and
// reads the prepass depth in view 3 (sampler 0): one more fragment image,
// 12 of GL 4.1's 16 without the extension-image defs.
fn test_contact_shadows_standard_material_variants() {
	t := gen.table()
	for d in shader.all_dialects() {
		mut defs := [shader.def_bool('VERTEX_POSITIONS', true),
			shader.def_bool('VERTEX_NORMALS', true), shader.def_bool('DEPTH_PREPASS', true),
			shader.def_bool('CONTACT_SHADOWS', true)]
		if d == .glsl410 {
			defs << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
		}
		v := t.get('pbr::render::standard_material', d, defs) or { panic('${d}: ${err}') }
		assert v.views.any(it.slot == prepass_view_slots[0] && it.stage == .fragment)
		assert !v.views.any(it.slot == prepass_view_slots[1])
		assert v.views.filter(it.kind == .texture && it.stage == .fragment).len == 12
		assert v.uniform_blocks.any(it.slot == shader.ub_globals && it.stage == .fragment)
		assert v.uniform_blocks.any(it.slot == physical_light_uniform_slot && it.size == 128)
		// Contact shadows alone (no depth prepass) add nothing.
		no_depth := defs.filter(it.name != 'DEPTH_PREPASS')
		w := t.get('pbr::render::standard_material', d, no_depth) or { panic('${d}: ${err}') }
		assert !w.views.any(it.slot == prepass_view_slots[0])
	}
}

// The view key carries Bevy's DEPTH_PREPASS and CONTACT_SHADOWS bits into
// the mesh pipeline's defs.
fn test_contact_shadows_key_defs() ! {
	mut a := app.App.new()
	a.add_plugins(render.RenderPlugin{})
	layout := mesh.cuboid(shape.Cuboid{}).get_mesh_vertex_buffer_layout()
	base := u64(key_from_view(render.ViewTargetFormat{}, true)) | u64(key_from_primitive_topology_and_index(.triangle_list,
		mesh.IndexFormat.uint16))
	desc := MeshPipeline{}.specialize(base | u64(mesh_key_depth_prepass) | u64(mesh_key_contact_shadows),
		&layout)!
	assert desc.shader_defs.any(it.name == 'DEPTH_PREPASS')
	assert desc.shader_defs.any(it.name == 'CONTACT_SHADOWS')
	plain := MeshPipeline{}.specialize(base, &layout)!
	assert !plain.shader_defs.any(it.name == 'CONTACT_SHADOWS' || it.name == 'DEPTH_PREPASS')
}
