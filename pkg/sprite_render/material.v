// I3's concrete Mesh2d adapter. GPU work is owned by the canonical pbr
// material phases; this module owns only material data and preparation.
module sprite_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.image
import volery.pkg.material
import volery.pkg.math
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.shader

pub enum AlphaMode2d {
	opaque
	mask
	blend
}

// ColorMaterial uses the canonical mesh phases, including textured alpha masks.
pub struct ColorMaterial {
pub mut:
	color        color.Color = color.color_white
	texture      ?asset.Handle[image.Image]
	alpha_mode   AlphaMode2d  = .blend
	alpha_cutoff f32          = 0.5
	uv_transform math.Affine2 = math.affine2_identity
}

// ColorMaterial.from_color selects opaque or blend rendering from the tint's linear alpha.
pub fn ColorMaterial.from_color(tint color.Color) ColorMaterial {
	return ColorMaterial{
		color:      tint
		alpha_mode: if tint.to_linear().alpha < 1 { .blend } else { .opaque }
	}
}

// ColorMaterial.from_texture creates a white-tinted, straight-alpha material for an image.
pub fn ColorMaterial.from_texture(texture asset.Handle[image.Image]) ColorMaterial {
	return ColorMaterial{ texture: texture }
}

// validate rejects nonfinite tint, cutoff and affine UV inputs before packing.
pub fn (m ColorMaterial) validate() ! {
	c := m.color.to_linear()
	if !math.Vec4{c.red, c.green, c.blue, c.alpha}.is_finite() {
		return error('ColorMaterial: color must be finite')
	}
	if !math.Vec2{m.alpha_cutoff, 0}.is_finite() {
		return error('ColorMaterial: alpha cutoff must be finite')
	}
	if !m.uv_transform.is_finite() {
		return error('ColorMaterial: UV transform must be finite')
	}
}

// A concrete component, not a reinterpretation of MeshMaterial3d.
pub struct MeshMaterial2d {
pub:
	handle asset.Handle[ColorMaterial]
}

pub struct ColorMaterialPlugin {}

// build registers ColorMaterial's preparation and concrete MeshMaterial2d reader
// with the canonical mesh material pipeline.
pub fn (p ColorMaterialPlugin) build(mut a app.App) {
	mut w := a.world_mut()
	component := w.register_component[MeshMaterial2d]()
	a.add_plugins(pbr.MaterialPlugin[ColorMaterial]{
		shader_module:   'sprite_render::color_material'
		prepare:         prepare_color_material
		register_mesh3d: false
		mesh2d:          pbr.MaterialComponentReader{
			component: component
			asset_key: color_material_asset_key
		}
	})
}

fn color_material_asset_key(component voidptr) string {
	c := unsafe { &MeshMaterial2d(component) }
	return render.asset_key(c.handle.id)
}

// Four vec4s in canonical material block3. The affine transform is stored as
// two rows, avoiding backend-specific mat3 padding.
struct ColorMaterialUniform {
	color [4]f32
	uv_x  [4]f32
	uv_y  [4]f32
	alpha [4]f32
}

fn prepare_color_material(m &ColorMaterial, mut _ render.RenderContext) !pbr.PreparedMaterial {
	m.validate()!
	c := m.color.to_linear()
	t := m.uv_transform
	u := ColorMaterialUniform{
		color: [c.red, c.green, c.blue, c.alpha]!
		uv_x:  [t.matrix2.x_axis.x, t.matrix2.y_axis.x, t.translation.x, f32(0)]!
		uv_y:  [t.matrix2.x_axis.y, t.matrix2.y_axis.y, t.translation.y, f32(0)]!
		alpha: [m.alpha_cutoff, f32(m.alpha_mode), f32(0), f32(0)]!
	}
	mut defs := []shader.ShaderDefVal{}
	mut images := []pbr.MaterialImageBinding{}
	if texture := m.texture {
		images << pbr.MaterialImageBinding{
			image_key:    render.asset_key(texture.id)
			view_slot:    shader.view_material_first
			sampler_slot: shader.sampler_material_first
			dimension:    .d2
		}
		defs << shader.def('COLOR_TEXTURE')
	}
	bytes := unsafe { (&u8(&u)).vbytes(int(sizeof(ColorMaterialUniform))).clone() }
	return pbr.PreparedMaterial{
		uniforms:       [
			material.UniformBlock{
				binding: shader.ub_material_first
				bytes:   bytes
			},
		]
		image_bindings: images
		alpha_mode:     match m.alpha_mode {
			.opaque { .opaque }
			.mask { .mask }
			.blend { .blend }
		}
		shader_defs:    defs
	}
}
