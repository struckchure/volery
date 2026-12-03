module sprite_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.image
import volery.pkg.material
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.shader

@[volery.sprite_render.MaterialExtension2d(fragment: 'shaders/extended_material_2d.glsl')]
struct TestExtension2d {
	stripes f32                        @[material.Uniform: 100]
	pattern ?asset.Handle[image.Image] @[material.Texture: 100; material.Sampler: 100]
}

// A 2D extension binds after ColorMaterial: block 4, view 21, sampler 7.
fn test_extended_material2d_prepares_color_then_extension() ! {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(image.ImagePlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(ExtendedMaterial2dPlugin[TestExtension2d]{})
	mut ctx := render.context()
	ctx.init_headless()!
	props := pbr.material_properties(0)
	assert props.shader_module == '/shaders/extended_material_2d'
	assert props.mesh2d != none && !props.mesh3d_enabled
	m := ExtendedMaterial2d[ColorMaterial, TestExtension2d]{
		base:      ColorMaterial.from_color(color.Color(color.LinearRgba{1, 0, 0, 1}))
		extension: TestExtension2d{
			stripes: 8
		}
	}
	prepared := props.prepare(voidptr(&m), mut ctx)!
	assert prepared.uniforms.map(it.binding) == [3, 4]
	assert unsafe { *(&f32(&prepared.uniforms[1].bytes[0])) } == 8
	assert prepared.image_bindings.map(it.view_slot) == [21]
	assert prepared.image_bindings.map(it.sampler_slot) == [7]
	assert prepared.shader_defs.any(it.name == 'MATERIAL_EXTENSION')
	assert prepared.alpha_mode == .opaque
	_ = shader.def('X')
}
