module sprite_render

import volery.pkg.app
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.shader

// MaterialExtension2d names a 2D extension's fragment shader (Bevy's
// `MaterialExtension2d::fragment_shader`); empty keeps ColorMaterial's.
// Users write `@[volery.sprite_render.MaterialExtension2d(fragment: 'shaders/x.glsl')]`.
// The shader may import `sprite_render::color_material_functions` to reuse
// ColorMaterial's steps, then change the colour.
@[attribute]
pub struct MaterialExtension2d {
pub:
	fragment string
}

// ExtendedMaterial2d is a 2D base material with an extension (Bevy's
// `ExtendedMaterial2d<B, E>`). Volery extends `ColorMaterial`: add
// `ExtendedMaterial2dPlugin[E]` and use
// `CustomMeshMaterial2d[ExtendedMaterial2d[ColorMaterial, E]]`. The extension
// binds as in 3D (`pbr.ExtendedMaterial`), in the slots ColorMaterial leaves
// free (`color_extension_slots`).
pub struct ExtendedMaterial2d[B, E] {
pub mut:
	base      B
	extension E
}

// color_extension_slots are ColorMaterial's free slots: uniform block 4,
// views 21-23, sampler 7 (sampler 5 is the in-shader tonemapping LUT's in 2D).
pub const color_extension_slots = pbr.ExtensionSlots{
	uniform:    4
	view_first: 21
	view_count: 3
	sampler:    7
}

// ExtendedMaterial2dPlugin adds `ExtendedMaterial2d[ColorMaterial, E]` (Bevy's
// `Material2dPlugin::<ExtendedMaterial2d<ColorMaterial, E>>`).
pub struct ExtendedMaterial2dPlugin[E] {}

// build registers the extended material with the 2D material pipeline.
pub fn (p ExtendedMaterial2dPlugin[E]) build(mut a app.App) {
	mut fragment := ''
	$for at in E.attributes {
		$if at is MaterialExtension2d {
			fragment = at.fragment
		}
		if at.name == 'MaterialExtension2d_fragment' {
			fragment = at.arg
		}
	}
	module_name := if fragment == '' {
		'sprite_render::color_material'
	} else {
		shader.Shader.from_glsl('', fragment).module_key() or {
			panic('sprite_render: extension ${E.name}: malformed shader path `${fragment}`')
		}
	}
	mut w := a.world_mut()
	component := w.register_component[CustomMeshMaterial2d[ExtendedMaterial2d[ColorMaterial, E]]]()
	a.add_plugins(pbr.MaterialPlugin[ExtendedMaterial2d[ColorMaterial, E]]{
		shader_module:   module_name
		prepare:         prepare_extended_color[E]
		register_mesh3d: false
		mesh2d:          pbr.MaterialComponentReader{
			component: component
			asset_key: material2d_asset_key[ExtendedMaterial2d[ColorMaterial, E]]
		}
	})
}

// prepare_extended_color prepares the ColorMaterial base, then the
// extension's block, images and key, with MATERIAL_EXTENSION defined.
fn prepare_extended_color[E](m &ExtendedMaterial2d[ColorMaterial, E], mut ctx render.RenderContext) !pbr.PreparedMaterial {
	base := prepare_color_material(&m.base, mut ctx)!
	ext := pbr.prepare_material_extension(&m.extension, color_extension_slots, mut ctx)!
	mut uniforms := base.uniforms.clone()
	uniforms << ext.uniforms
	mut images := base.image_bindings.clone()
	images << ext.image_bindings
	mut defs := base.shader_defs.clone()
	defs << shader.def_bool('MATERIAL_EXTENSION', true)
	defs << ext.shader_defs
	return pbr.PreparedMaterial{
		...base
		uniforms:       uniforms
		image_bindings: images
		key:            base.key ^ (ext.key * 0x100000001b3)
		shader_defs:    defs
	}
}
