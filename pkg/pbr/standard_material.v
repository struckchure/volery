// Renderer-independent material assets. No shader, GPU layout or pipeline is
// created here; pipeline_key describes only the material's specialization.
module pbr

import math as stdmath
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.image
import volery.pkg.math
import volery.pkg.math.libm

// AlphaMode keeps the mask threshold in StandardMaterial.alpha_cutoff.
// This data enum is distinct from material.AlphaMode in the generic renderer.
pub enum AlphaMode {
	opaque
	mask
	blend
	premultiplied
	add
	multiply
	alpha_to_coverage
}

// is_transparent identifies modes requiring sorted transparent draws.
pub fn (a AlphaMode) is_transparent() bool {
	return a in [.blend, .premultiplied, .add, .multiply]
}

// may_discard includes the single-sample alpha-to-coverage fallback.
pub fn (a AlphaMode) may_discard(msaa_samples u32) bool {
	return a == .mask || (a == .alpha_to_coverage && msaa_samples == 1)
}

// CullMode is material intent, independent of a graphics backend.
pub enum CullMode {
	back
	front
	none
}

pub enum UvChannel {
	uv0
	uv1
}

// MaterialTexture pairs an image asset with its mesh UV attribute. Apply this
// slot's transform first, then StandardMaterial.uv_transform. Keeping transforms
// per slot is necessary for glTF materials with independently mapped textures.
// identity_uv_transform is `math.affine2_identity` written out: as a field
// default, the pinned V emitted the math constant with a short C prefix
// (undeclared `math__affine2_identity`) in builds with both `ui_render` and
// `sprite_render`.
const identity_uv_transform = math.Affine2{
	matrix2: math.Mat2{
		x_axis: math.Vec2{1, 0}
		y_axis: math.Vec2{0, 1}
	}
}

pub struct MaterialTexture {
pub:
	handle    asset.Handle[image.Image]
	channel   UvChannel
	transform math.Affine2 = identity_uv_transform
}

pub enum ParallaxMappingMethod {
	occlusion
	relief
}

// StandardMaterial stores metallic-roughness PBR inputs. Colors are converted
// to linear space by consumers. Optional handles distinguish absence from id 0.
// Extension inputs and texture UV/encoding choices are data only; this type
// does not register a shader, bindings or a renderer adapter.
pub struct StandardMaterial {
pub mut:
	base_color                 color.Color = color.color_white
	base_color_texture         ?MaterialTexture
	emissive                   color.LinearRgba = color.linear_rgba_black
	emissive_texture           ?MaterialTexture
	perceptual_roughness       f32 = 0.5
	metallic                   f32
	metallic_roughness_texture ?MaterialTexture
	reflectance                f32         = 0.5
	specular_tint              color.Color = color.color_white
	specular_texture           ?MaterialTexture
	specular_color_texture     ?MaterialTexture
	specular_texture_encoding  SpecularTextureEncoding
	normal_map_texture         ?MaterialTexture
	normal_map_scale           f32 = 1
	flip_normal_map_y          bool
	occlusion_texture          ?MaterialTexture
	occlusion_strength         f32 = 1
	double_sided               bool
	cull_mode                  CullMode = .back
	unlit                      bool
	fog_enabled                bool = true
	alpha_mode                 AlphaMode
	// opaque_render_method is Bevy's: forward, deferred, or `auto` (the
	// DefaultOpaqueRendererMethod resource, forward unless set).
	opaque_render_method           OpaqueRendererMethod = .auto
	alpha_cutoff                   f32                  = 0.5
	depth_bias                     f32
	anisotropy_strength            f32
	anisotropy_rotation            f32
	anisotropy_texture             ?MaterialTexture
	clearcoat                      f32
	clearcoat_perceptual_roughness f32 = 0.5
	clearcoat_texture              ?MaterialTexture
	clearcoat_roughness_texture    ?MaterialTexture
	clearcoat_normal_texture       ?MaterialTexture
	clearcoat_normal_scale         f32 = 1
	// diffuse_transmission is the light transmitted diffusely through the
	// material, "translucency" (Bevy's): 0 none, 1 all of the diffuse
	// light; the base colour modulates it. With
	// `light.TransmittedShadowReceiver` the back lobe receives shadows.
	diffuse_transmission f32
	// specular_transmission is the light transmitted specularly, refracted
	// (Bevy's): 0 none, 1 all. It needs `ScreenSpaceTransmission` on the
	// camera to show what is behind; such materials render in the
	// transmissive phase. Bevy's transmission texture maps need its
	// `pbr_transmission_textures` feature (off by default) and are not
	// ported: no image unit is left for them (spec §3.3).
	specular_transmission f32
	// thickness of the volume beneath the surface, in local units scaled
	// by the mesh's transform: 0 is a thin shell.
	thickness f32
	// ior is the index of refraction (1.5 glass, 1.33 water, 1 air).
	ior f32 = 1.5
	// attenuation_distance is how far light travels in the medium before
	// becoming `attenuation_color` (Beer's law); infinite turns it off.
	attenuation_distance        f32         = transmission_no_attenuation
	attenuation_color           color.Color = color.color_white
	depth_map                   ?MaterialTexture
	parallax_mapping_method     ParallaxMappingMethod
	parallax_depth_scale        f32          = 0.1
	max_parallax_layer_count    f32          = 16
	relief_mapping_search_steps u32          = 5
	lightmap_exposure           f32          = 1
	uv_transform                math.Affine2 = identity_uv_transform
}

// transmission_no_attenuation is Bevy's default `attenuation_distance`
// (infinite: no absorption in the medium).
pub const transmission_no_attenuation = f32(stdmath.inf(1))

// uses_screen_space_specular_transmission reports whether the material
// refracts what is behind it (Bevy's): such materials read the view
// transmission texture and draw in the transmissive phase.
pub fn (m &StandardMaterial) uses_screen_space_specular_transmission() bool {
	return m.specular_transmission > 0
}

// StandardMaterial.from_color follows Bevy's conversion: translucent colors blend.
pub fn StandardMaterial.from_color(c color.Color) StandardMaterial {
	return StandardMaterial{
		base_color: c
		alpha_mode: if c.to_linear().alpha < 1 { .blend } else { .opaque }
	}
}

// pipeline_key is a local, stable material key, NOT Bevy's GPU bit layout.
// Bits: alpha 0..2, cull 3..4, unlit/double-sided/fog 5..7;
// texture presence 8..12 and UV1 13..17 (base, emissive, metallic-roughness,
// normal, occlusion); anisotropy/clearcoat/specular-texture/depth-texture 18..21;
// depth UV1 22, specular UV1 23, normal-Y flip 24, log2(samples) 25..27,
// relief 28, diffuse transmission 29, specular transmission 30 (Bevy's
// `DIFFUSE_TRANSMISSION`, `SPECULAR_TRANSMISSION`). High 32 bits store exact
// finite depth-bias f32 bits.
// Uniform values and texture identity do not specialize, except that nonzero
// anisotropy/clearcoat enable their extension paths; absent UVs do not.
// Double-sided lighting and culling are deliberately independent, as in Bevy.
pub fn (m StandardMaterial) pipeline_key(msaa_samples u32) !u64 {
	if stdmath.is_nan(m.depth_bias) || stdmath.is_inf(m.depth_bias, 0) {
		return error('pbr: depth bias must be finite')
	}
	sample_bits := match msaa_samples {
		1 { u64(0) }
		2 { u64(1) }
		4 { u64(2) }
		8 { u64(3) }
		16 { u64(4) }
		else { return error('pbr: samples must be 1, 2, 4, 8 or 16') }
	}
	mut key := u64(m.alpha_mode) | (u64(m.cull_mode) << 3)
	key |= u64(m.unlit) << 5
	key |= u64(m.double_sided) << 6
	key |= u64(m.fog_enabled) << 7
	textures := [m.base_color_texture, m.emissive_texture, m.metallic_roughness_texture,
		m.normal_map_texture, m.occlusion_texture]
	for i, texture in textures {
		if t := texture {
			key |= u64(1) << (8 + i)
			key |= u64(t.channel) << (13 + i)
		}
	}
	key |= u64(m.anisotropy_strength > 0) << 18
	key |= u64(m.clearcoat > 0) << 19
	if t := m.specular_texture {
		key |= u64(1) << 20
		key |= u64(t.channel) << 23
	}
	if t := m.depth_map {
		key |= u64(1) << 21
		key |= u64(t.channel) << 22
		key |= u64(m.parallax_mapping_method == .relief) << 28
	}
	if _ := m.normal_map_texture {
		key |= u64(m.flip_normal_map_y) << 24
	}
	key |= sample_bits << 25
	key |= u64(m.diffuse_transmission > 0) << 29
	key |= u64(m.uses_screen_space_specular_transmission()) << 30
	// Canonicalize negative zero so equivalent biases share a key.
	bias := if m.depth_bias == 0 { f32(0) } else { m.depth_bias }
	return key | (u64(libm.f32_to_bits(bias)) << 32)
}
