module pbr

import volery.pkg.asset
import volery.pkg.image
import volery.pkg.math
import volery.pkg.math.libm
import volery.pkg.render

// Lightmap associates baked linear irradiance with mesh UV1. uv_rect selects an
// atlas rectangle; StandardMaterial.lightmap_exposure stores its radiance scale.
// This is data only; no lightmap sampling or renderer bindings are installed.
pub struct Lightmap {
pub:
	image            asset.Handle[image.Image]
	uv_rect          math.Vec4 = math.Vec4{0, 0, 1, 1}
	bicubic_sampling bool      = true
}

fn lightmap_binding_key(lightmap ?Lightmap) string {
	entry := lightmap or { return 'none' }
	r := entry.uv_rect
	return '${render.asset_key(entry.image.id)}:${entry.bicubic_sampling}:${libm.f32_to_bits(r.x)}:${libm.f32_to_bits(r.y)}:${libm.f32_to_bits(r.z)}:${libm.f32_to_bits(r.w)}'
}
