module pbr

import volery.app
import volery.asset
import volery.camera
import volery.color
import volery.shader
import volery.image
import volery.material
import volery.math
import volery.mesh
import volery.render
import volery.shape
import volery.transform
import volery.window

@[Material(fragment: 'shaders/custom_material.glsl', alpha: .blend)]
struct TestMaterial {
	color     color.LinearRgba           @[material.Uniform: 0]
	color_tex ?asset.Handle[image.Image] @[material.Texture: 1; material.Sampler: 2]
	is_red    bool                       @[material.Key]
}

fn (m &TestMaterial) specialize(mut d MaterialSpecialization) {
	if m.is_red {
		d.shader_defs << shader.def_bool('IS_RED', true)
	}
}

fn f32_at(b []u8, off int) f32 {
	return unsafe { *(&f32(&b[off])) }
}

fn test_mesh_uniform_layout() {
	assert sizeof(MeshUniform) == mesh_uniform_size
	t := transform.from_xyz(1, 2, 3).with_scale(math.Vec3{2, 2, 2})
	a := t.compute_affine()
	u := MeshUniform.new(a, a, 7)
	// Rows of the 3x4 transpose: translation in the fourth column.
	assert u.world_from_local[0] == 2
	assert u.world_from_local[3] == 1
	assert u.world_from_local[7] == 2
	assert u.world_from_local[11] == 3
	// Inverse transpose of a uniform scale 2 is 0.5 on the diagonal.
	assert u.local_from_world_transpose_a[0] == 0.5
	assert u.local_from_world_transpose_a[4] == 0.5
	assert u.local_from_world_transpose_b == 0.5
	assert u.flags & mesh_flags_sign_determinant_model_3x3_bit != 0
	assert u.material_and_lightmap_bind_group_slot == 7
	b := unsafe { (&u8(&u)).vbytes(mesh_uniform_size) }
	// Word 9 (x) of the uniform batch is the first vertex index, word 9 z
	// the material slot.
	assert unsafe { *(&u32(&b[9 * 16 + 8])) } == 7
}

fn test_view_uniform_layout() {
	v := render.ExtractedView{
		clip_from_view:  math.mat4_identity
		world_from_view: math.mat4_identity
		world_position:  math.Vec3{1, 2, 3}
		viewport:        [0, 0, 640, 480]!
	}
	d := view_uniform(&v, 5)
	b := d.bytes()
	assert b.len == view_uniform_size
	assert f32_at(b, 448) == 1 // world_position
	assert f32_at(b, 456) == 3
	assert f32_at(b, 472) == 640 // viewport.z
	assert f32_at(b, 608) == 1 // colour grading balance [0][0]
	assert f32_at(b, 752) == 1 // post saturation
	assert f32_at(b, 772) == 5 // frame count
}

fn test_mesh_pipeline_key_fields() {
	f := render.ViewTargetFormat{
		color:        .rgba16_float
		depth:        .depth24_plus_stencil8
		sample_count: 4
	}
	k := MeshPipelineKey(u64(key_from_view(f, true)) | u64(key_from_primitive_topology_and_index(.triangle_list,
		mesh.IndexFormat.uint16)) | u64(key_from_alpha_mode(.blend)))
	assert k.msaa_samples() == 4
	assert k.target_format() == .rgba16_float
	assert k.depth_format() or { panic('depth') } == .depth24_plus_stencil8
	assert k.primitive_topology() == .triangle_list
	assert k.index_format() or { panic('index') } == .uint16
	assert k.blend() == mesh_key_blend_alpha
	assert k.has(mesh_key_view_projection_perspective)
	assert !k.has(mesh_key_may_discard)
	assert key_from_alpha_mode(.mask).has(mesh_key_may_discard)
	assert key_from_msaa_samples(1).msaa_samples() == 1
	// Bevy's bit positions.
	assert u64(key_from_msaa_samples(4)) == u64(2) << 25
	assert u64(key_from_target_format(.rgba8_unorm_srgb)) == u64(5) << 41
}

fn test_material_texture_keys_and_specialize() {
	none_tex := TestMaterial{}
	assert texture_keys(&none_tex) == ['']
	h := asset.Handle[image.Image]{}
	with_tex := TestMaterial{
		color_tex: h
		is_red:    true
	}
	assert texture_keys(&with_tex) == [render.asset_key(h.id)]
	assert material_specialization(&with_tex).shader_defs.len == 1
	assert material_specialization(&none_tex).shader_defs.len == 0
	assert material.material_key(&with_tex) != material.material_key(&none_tex)
	assert material_uniform_slot(0) or { -1 } == 3
	assert material_view_slot(1) or { -1 } == 21
	assert material_sampler_slot(2) or { -1 } == 8
	if _ := material_uniform_slot(3) {
		assert false, 'uniform binding 3 is outside the material slots'
	}
}

// One test owns sokol's dummy device: the plugin, extraction of visible
// meshes with their material, and material preparation (fallback image
// for a none texture, retry while an image is not prepared).
fn test_material_plugin_extracts_and_prepares_on_dummy_device() {
	mut a := app.App.new()
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(image.ImagePlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(camera.CameraPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(MaterialPlugin[TestMaterial]{})
	mut ctx := render.context()
	ctx.init_headless() or { panic(err) }
	props := material_properties(0)
	assert props.name.ends_with('TestMaterial')
	assert props.shader_module == '/shaders/custom_material'
	assert props.alpha_mode == .blend

	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	mut meshes := w.resource_mut[asset.Assets[mesh.Mesh]]()
	cube := meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	mut mats := w.resource_mut[asset.Assets[TestMaterial]]()
	mat_none := mats.get_mut().add(TestMaterial{
		color: color.LinearRgba{0, 0, 1, 1}
	})
	mut imgs := w.resource_mut[asset.Assets[image.Image]]()
	img := imgs.get_mut().add(image.Image.new_fill(1,
		1, [u8(255), 0, 0, 255], .rgba8_unorm_srgb))
	mat_tex := mats.get_mut().add(TestMaterial{
		color:     color.LinearRgba{1, 1, 1, 1}
		color_tex: img
	})
	e1 := w.spawn(mesh.Mesh3d{cube})
	w.insert(e1, MeshMaterial3d[TestMaterial]{mat_none}) or { panic(err) }
	e2 := w.spawn(mesh.Mesh3d{cube})
	w.insert(e2, MeshMaterial3d[TestMaterial]{mat_tex}) or { panic(err) }
	w.insert(e2, transform.from_xyz(0.5, 0, 0)) or { panic(err) }
	cam := w.spawn(camera.Camera3d{})
	w.insert(cam, transform.from_xyz(0, 0, 5)) or { panic(err) }
	for _ in 0 .. 3 {
		a.update()
	}
	st := mesh_material_state()
	assert st.instances.len == 2
	i1 := st.instances[e1.to_bits()] or { panic('cube 1 not extracted') }
	assert i1.mesh_key == render.asset_key(cube.id)
	assert i1.material_key == render.asset_key(mat_none.id)
	i2 := st.instances[e2.to_bits()] or { panic('cube 2 not extracted') }
	assert i2.transform.translation.x == 0.5

	p1 := props.get_prepared(render.asset_key(mat_none.id)) or { panic('material 1 not prepared') }
	f := ctx.fallback or { panic('no fallback') }
	assert p1.bind_group.views.len == 1
	assert p1.bind_group.views[0].slot == 21
	assert p1.bind_group.views[0].view.id == f.d2.view.id
	assert p1.bind_group.samplers[0].slot == 8
	assert p1.uniforms[0].binding == 3
	assert f32_at(p1.uniforms[0].bytes, 8) == 1 // blue
	assert p1.phase() == .transparent
	p2 := props.get_prepared(render.asset_key(mat_tex.id)) or { panic('material 2 not prepared') }
	gi := render.render_assets[render.GpuImage]().get_by_key(render.asset_key(img.id)) or {
		panic('image not prepared')
	}
	assert p2.bind_group.views[0].view.id == gi.texture.view.id
}
