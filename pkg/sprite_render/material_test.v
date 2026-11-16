module sprite_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

fn test_color_material_no_texture_preparation() {
	mut ctx := render.RenderContext{}
	for mode in [AlphaMode2d.opaque, .mask, .blend] {
		m := ColorMaterial{
			color:      color.linear_rgba(0.2, 0.6, 0.9, 0.25)
			alpha_mode: mode
		}
		p := prepare_color_material(&m, mut ctx) or { panic(err) }
		assert p.uniforms.len == 1
		assert p.uniforms[0].binding == 3
		assert p.uniforms[0].bytes.len == 64
		bytes := p.uniforms[0].bytes
		assert unsafe { *(&f32(&bytes[0])) } == f32(0.2)
		assert unsafe { *(&f32(&bytes[12])) } == f32(0.25)
		assert p.alpha_mode.str() == mode.str()
		assert p.bind_group.views.len == 0
		assert p.bind_group.samplers.len == 0
	}
	assert ColorMaterial.from_color(color.linear_rgba(1, 0, 0, 1)).alpha_mode == .opaque
	assert ColorMaterial.from_color(color.linear_rgba(1, 0, 0, 0.5)).alpha_mode == .blend
	assert ColorMaterial{}.alpha_mode == .blend
}

fn test_color_material_extracts_through_canonical_assets_and_domain_reader() {
	mut a := app.App.new()
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(image.ImagePlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(camera.CameraPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(ColorMaterialPlugin{})
	mut ctx := render.context()
	ctx.init_headless() or { panic(err) }
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	mut meshes := w.resource_mut[asset.Assets[mesh.Mesh]]()
	quad := meshes.get_mut().add(mesh.rectangle(shape.Rectangle{}))
	mut materials := w.resource_mut[asset.Assets[ColorMaterial]]()
	mat := materials.get_mut().add(ColorMaterial.from_color(color.linear_rgb(0.2, 0.6, 0.9)))
	e := w.spawn(mesh.Mesh2d{quad})
	w.insert(e, MeshMaterial2d{mat}) or { panic(err) }
	w.spawn(camera.Camera2d{})
	for _ in 0 .. 3 {
		a.update()
	}
	st := pbr.mesh_material_state()
	assert st.instances.len == 0
	inst := st.instances_2d[e.to_bits()] or { panic('Mesh2d not extracted') }
	assert inst.mesh_key == render.asset_key(quad.id)
	assert inst.material_key == render.asset_key(mat.id)
	props := pbr.material_properties(inst.material_type)
	assert !props.mesh3d_enabled
	assert props.mesh2d != none
	prepared := props.get_prepared(inst.material_key) or { panic('ColorMaterial not prepared') }
	assert prepared.material_type == inst.material_type
	assert prepared.alpha_mode == .opaque
}

fn test_color_texture_preparation_retains_identity_not_gpu_handles() {
	mut ctx := render.RenderContext{}
	handle := asset.handle_from_uuid[image.Image]('color-material-texture')
	p := prepare_color_material(&ColorMaterial{
		texture:      handle
		alpha_mode:   .mask
		uv_transform: math.affine2_from_cols(math.Vec2{2, 3}, math.Vec2{4, 5}, math.Vec2{6, 7})
	}, mut ctx) or { panic(err) }
	assert p.image_bindings.len == 1
	assert p.image_bindings[0].image_key == render.asset_key(handle.id)
	assert p.image_bindings[0].view_slot == 20
	assert p.image_bindings[0].sampler_slot == 6
	assert p.bind_group.views.len == 0
	assert p.bind_group.samplers.len == 0
	bytes := p.uniforms[0].bytes
	assert unsafe { *(&f32(&bytes[16])) } == f32(2)
	assert unsafe { *(&f32(&bytes[20])) } == f32(4)
	assert unsafe { *(&f32(&bytes[24])) } == f32(6)
	assert unsafe { *(&f32(&bytes[32])) } == f32(3)
}
