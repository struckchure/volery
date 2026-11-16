module sprite_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.image
import volery.pkg.material
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.sprite
import volery.pkg.transform

@[volery.sprite_render.Material2d(fragment: '', alpha: .blend)]
struct SchemaMaterial2d {
	tint math.Vec4 @[material.Uniform: 0]
	mode int       @[material.Key]
}

fn (m SchemaMaterial2d) specialize(mut s pbr.MaterialSpecialization) {
	if m.mode == 1 {
		s.shader_defs << shader.def('CHECKERED')
	}
}

fn test_material2d_uses_canonical_schema_key_and_specialization() {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(image.ImagePlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(Material2dPlugin[SchemaMaterial2d]{
		shader_module: 'sprite_render::custom_material2d'
	})
	mut ctx := render.context()
	ctx.init_headless() or { panic(err) }
	m := SchemaMaterial2d{ tint: math.Vec4{1, 0.5, 0.25, 0.75}, mode: 1 }
	prepared := prepare_material2d(&m, mut ctx) or { panic(err) }
	assert prepared.alpha_mode == .blend
	assert prepared.uniforms[0].binding == 3
	assert prepared.uniforms[0].bytes.len == 16
	assert prepared.key == material.material_key(&m)
	assert prepared.shader_defs == [shader.def('CHECKERED')]
	assert pbr.material_properties(0).mesh2d != none
	assert !pbr.material_properties(0).mesh3d_enabled
}

fn test_sprite_cache_shares_unit_mesh_and_releases_unused_keys() {
	mut a := app.App.new()
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(image.ImagePlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(camera.CameraPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(SpriteRenderPlugin{})
	mut w := a.world_mut()
	mut images := w.resource_mut[asset.Assets[image.Image]]()
	texture := images.get_mut().add(image.Image.new_fill(16, 16, [u8(255), 255, 255, 255], .rgba8_unorm))
	e1 := w.spawn(sprite.Sprite.from_image(texture))
	e2 := w.spawn(sprite.Sprite.from_image(texture))
	a.update()
	mut cache := w.resource_mut[SpriteMaterialCache]()
	assert cache.get().materials.len == 1
	assert cache.get().meshes.len == 1
	mut changed := sprite.Sprite.from_image(texture)
	changed.color = color.linear_rgb(1, 0, 0)
	changed.flip_x = true
	w.insert(e2, changed) or { panic(err) }
	a.update()
	assert cache.get().materials.len == 2
	assert cache.get().meshes.len == 1
	draw := w.get[SpriteDraw](e2) or { panic('flipped sprite draw missing') }
	binding := w.get[SpriteMaterial2d](draw.child) or { panic('flipped sprite material missing') }
	materials := w.get_resource[asset.Assets[SpriteMaterial]]() or { panic('sprite material store missing') }
	flipped := materials.get(binding.handle.id) or { panic('flipped sampling data missing') }
	assert flipped.flip_x
	assert !flipped.flip_y
	uniform := sprite_material_uniform(flipped) or { panic(err) }
	assert uniform.source == [f32(1), 0, -1, 1]!
	w.despawn(e1)
	a.update()
	assert cache.get().materials.len == 1
	w.remove[sprite.Sprite](e2) or { panic(err) }
	a.update()
	assert cache.get().materials.len == 0
	assert cache.get().meshes.len == 0
	assert w.entities_with_id(w.register_component[SpriteMaterial2d]()).len == 0
}
