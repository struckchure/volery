module pbr

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.shader
import volery.pkg.image
import volery.pkg.material
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

@[Material(fragment: 'shaders/custom_material.glsl', alpha: .blend)]
struct TestMaterial {
	color     color.LinearRgba           @[material.Uniform: 0]
	color_tex ?asset.Handle[image.Image] @[material.Texture: 1; material.Sampler: 2]
	is_red    bool                       @[material.Key]
}

// Deliberately a different concrete component, with a leading field:
// extraction must use its typed reader, not cast it to MeshMaterial3d.
struct TestMaterial2d {
	marker u64 = 0xfeed
	handle asset.Handle[TestMaterial]
}

struct FreshAppMarker {}

fn read_test_material_2d_key(component voidptr) string {
	c := unsafe { &TestMaterial2d(component) }
	assert c.marker == 0xfeed
	return render.asset_key(c.handle.id)
}

fn incompatible_prepare(_ &TestMaterial, mut _ render.RenderContext) !PreparedMaterial {
	return PreparedMaterial{}
}

fn another_prepare(_ &TestMaterial, mut _ render.RenderContext) !PreparedMaterial {
	return PreparedMaterial{}
}

fn first_view_bind(_ render.ViewKey, _ &PreparedMaterial, mut _ render.TrackedRenderPass) render.DrawResult {
	return .success
}

fn another_view_bind(_ render.ViewKey, _ &PreparedMaterial, mut _ render.TrackedRenderPass) render.DrawResult {
	return .skip
}

// Pure typed preparation for the fresh-context registration regression.
// It neither initializes nor needs a GPU device or fallback image.
fn fresh_app_prepare(m &TestMaterial, mut _ render.RenderContext) !PreparedMaterial {
	mut uniforms := []material.UniformBlock{}
	for block in material.pack_uniforms(m) {
		uniforms << material.UniformBlock{
			binding: material_uniform_slot(block.binding)!
			bytes:   block.bytes
		}
	}
	return PreparedMaterial{
		uniforms:   uniforms
		alpha_mode: .opaque
	}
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
	compatible := MaterialPlugin[TestMaterial]{}
	compatible.validate_contract(props, props.shader_module) or { panic(err) }
	if _ := compatible.validate_contract(props, 'another::shader') {
		assert false, 'different shaders cannot share a material type'
	}
	incompatible := MaterialPlugin[TestMaterial]{ prepare: incompatible_prepare }
	if _ := incompatible.validate_contract(props, props.shader_module) {
		assert false, 'different prepare callbacks cannot share a material type'
	}
	custom_props := &MaterialProperties{
		...props
		custom_prepare: voidptr(&MaterialPrepareFn[TestMaterial]{ f: incompatible_prepare })
	}
	incompatible.validate_contract(custom_props, props.shader_module) or { panic(err) }
	other_callback := MaterialPlugin[TestMaterial]{ prepare: another_prepare }
	if _ := other_callback.validate_contract(custom_props, props.shader_module) {
		assert false, 'two distinct typed callbacks cannot silently share a contract'
	}
	assert props.bind_view == none
	view_props := &MaterialProperties{
		...props
		bind_view: first_view_bind
	}
	with_view := MaterialPlugin[TestMaterial]{ bind_view: first_view_bind }
	with_view.validate_contract(view_props, props.shader_module) or { panic(err) }
	if _ := compatible.validate_contract(view_props, props.shader_module) {
		assert false, 'a view binding callback cannot silently be removed'
	}
	if _ := with_view.validate_contract(props, props.shader_module) {
		assert false, 'a view binding callback cannot silently be added'
	}
	other_view := MaterialPlugin[TestMaterial]{ bind_view: another_view_bind }
	if _ := other_view.validate_contract(view_props, props.shader_module) {
		assert false, 'distinct view binding callbacks cannot share a contract'
	}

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
	component_2d := w.register_component[TestMaterial2d]()
	types_before := material_types.len
	a.add_plugins(MaterialPlugin[TestMaterial]{
		register_mesh3d: false
		mesh2d:          MaterialComponentReader{component_2d, read_test_material_2d_key}
	})
	// Compatible domain registration preserves both type id and assets.
	a.add_plugins(MaterialPlugin[TestMaterial]{})
	assert material_types.len == types_before
	assert material_type_of[TestMaterial]() == props.material_type
	assert mats.get_mut().get(mat_none.id) != none
	quad := meshes.get_mut().add(mesh.rectangle(shape.Rectangle{}))
	e1 := w.spawn(mesh.Mesh3d{cube})
	w.insert(e1, MeshMaterial3d[TestMaterial]{mat_none}) or { panic(err) }
	w.insert(e1, mesh.Mesh2d{quad}) or { panic(err) }
	w.insert(e1, TestMaterial2d{ handle: mat_tex }) or { panic(err) }
	e2 := w.spawn(mesh.Mesh3d{cube})
	w.insert(e2, MeshMaterial3d[TestMaterial]{mat_tex}) or { panic(err) }
	w.insert(e2, transform.from_xyz(0.5, 0, 0)) or { panic(err) }
	cam := w.spawn(camera.Camera3d{})
	w.insert(cam, transform.from_xyz(0, 0, 5)) or { panic(err) }
	w.spawn(camera.Camera2d{})
	only_2d := w.spawn(mesh.Mesh2d{cube})
	w.insert(only_2d, TestMaterial2d{ handle: mat_none }) or { panic(err) }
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
	assert st.instances_2d.len == 2
	assert only_2d.to_bits() !in st.instances
	i1_2d := st.instances_2d[e1.to_bits()] or { panic('dual mesh not extracted for 2D') }
	assert i1_2d.mesh_key == render.asset_key(quad.id)
	assert i1_2d.mesh_key != i1.mesh_key
	assert i1_2d.material_key == render.asset_key(mat_tex.id)
	assert i1.material_key != i1_2d.material_key

	p1 := props.get_prepared(render.asset_key(mat_none.id)) or { panic('material 1 not prepared') }
	f := ctx.fallback or { panic('no fallback') }
	assert p1.image_bindings.len == 1
	assert p1.image_bindings[0].image_key == ''
	resolved_none := resolve_material_bind_group(&p1, '') or { panic(err) }
	assert resolved_none.views[0].slot == 21
	assert resolved_none.views[0].view.id == f.d2.view.id
	assert resolved_none.samplers[0].slot == 8
	assert p1.uniforms[0].binding == 3
	assert f32_at(p1.uniforms[0].bytes, 8) == 1 // blue
	assert p1.phase() == .transparent
	p2 := props.get_prepared(render.asset_key(mat_tex.id)) or { panic('material 2 not prepared') }
	gi := render.render_assets[render.GpuImage]().get_by_key(render.asset_key(img.id)) or {
		panic('image not prepared')
	}
	assert p2.image_bindings[0].image_key == render.asset_key(img.id)
	resolved_image := resolve_material_bind_group(&p2, '') or { panic(err) }
	assert resolved_image.views[0].view.id == gi.texture.view.id
	// Image GPU lifetime is independent of material preparation. The same
	// prepared value must resolve a replacement, and never bind its old view.
	imgs.get_mut().insert(img.id, image.Image.new_fill(1,
		1, [u8(0), 255, 0, 255], .rgba8_unorm_srgb))
	for _ in 0 .. 2 {
		a.update()
	}
	reloaded := render.render_assets[render.GpuImage]().get(img.id) or { panic('replacement image missing') }
	assert reloaded.texture.view.id != gi.texture.view.id
	resolved_reload := resolve_material_bind_group(&p2, '') or { panic(err) }
	assert resolved_reload.views[0].view.id == reloaded.texture.view.id
	if _ := resolve_material_bind_group(&p2, render.asset_key(img.id)) {
		assert false, 'active target feedback must be rejected before binding'
	} else {
		assert err.msg().contains('active render target')
	}
	imgs.get_mut().remove(img.id) or { panic('image missing') }
	for _ in 0 .. 2 {
		a.update()
	}
	if _ := resolve_material_bind_group(&p2, '') {
		assert false, 'removed image must not resolve an invalid old handle'
	} else {
		assert err is render.RetryNextUpdate
	}

	// Sequential fresh apps have distinct RenderContexts. Idempotence is
	// scoped to that context, not to a process-global material type name.
	// The first app above proves scheduled GPU preparation. The second
	// context stays uninitialized: only registration and pure dispatch run.
	old_context := voidptr(ctx)
	old_render_store := voidptr(render.render_assets[MaterialAsset[TestMaterial]]())
	old_asset_store := voidptr(mats.get_mut().store)
	old_component := props.component
	mut next := app.App.new()
	mut next_world := next.world_mut()
	// Perturb registration order so stale component ids cannot pass by luck.
	next_world.register_component[FreshAppMarker]()
	next.add_plugins(transform.TransformPlugin{})
	next.add_plugins(asset.AssetPlugin{})
	next.add_plugins(image.ImagePlugin{})
	next.add_plugins(mesh.MeshPlugin{})
	next.add_plugins(camera.CameraPlugin{})
	next.add_plugins(render.RenderPlugin{})
	next.add_plugins(MaterialPlugin[TestMaterial]{
		shader_module: 'fresh::contract'
		prepare:       fresh_app_prepare
		bind_view:     first_view_bind
	})
	mut next_ctx := render.context()
	assert voidptr(next_ctx) != old_context
	assert !next_ctx.device.ready
	assert next_ctx.fallback == none
	assert material_types.len == 1
	next_props := material_properties(material_type_of[TestMaterial]())
	assert next_props.shader_module == 'fresh::contract'
	registered_bind := next_props.bind_view or { panic('fresh app view binding was not registered') }
	assert voidptr(registered_bind) == voidptr(first_view_bind)
	assert next_props.component == next_world.register_component[MeshMaterial3d[TestMaterial]]()
	assert next_props.component != old_component
	assert next_props.mesh2d == none // Domain attachments are world-local too.
	assert next.is_plugin_added[render.RenderAssetPlugin[TestMaterial, MaterialAsset[TestMaterial]]]()
	assert voidptr(render.render_assets[MaterialAsset[TestMaterial]]()) != old_render_store
	mut next_materials := next_world.resource_mut[asset.Assets[TestMaterial]]()
	assert voidptr(next_materials.get_mut().store) != old_asset_store
	assert next_materials.get_mut().len() == 0
	second_mat := next_materials.get_mut().add(TestMaterial{ color: color.LinearRgba{0, 1, 0, 1} })
	// Same-app duplicates still preserve this newly installed store.
	next.add_plugins(MaterialPlugin[TestMaterial]{
		shader_module: 'fresh::contract'
		prepare:       fresh_app_prepare
		bind_view:     first_view_bind
	})
	assert next_materials.get_mut().contains(second_mat.id)
	assert next_props.get_prepared(render.asset_key(second_mat.id)) == none
	value := next_materials.get_mut().get(second_mat.id) or { panic('fresh app asset missing') }
	second_prepared := next_props.prepare(voidptr(value), mut next_ctx) or { panic(err) }
	assert second_prepared.material_type == next_props.material_type
	assert second_prepared.alpha_mode == .opaque
	assert f32_at(second_prepared.uniforms[0].bytes, 4) == 1
	assert f32_at(second_prepared.uniforms[0].bytes, 8) == 0
	assert !next_ctx.device.ready
	assert mats.get_mut().len() == 2 // The first CPU store was not reset.
}
