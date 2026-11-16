module sprite_render

import volery.pkg.math

// map_sprite_uv is the CPU reference for sprite_material.glsl. It uses the
// same packed breakpoints as GPU preparation, including asymmetric flips.
pub fn map_sprite_uv(m SpriteMaterial, uv math.Vec2) !math.Vec2 {
	u := sprite_material_uniform(&m)!
	mut mapped := uv
	if u.destination[2] > 0.5 {
		p := math.Vec2{uv.x * m.target.x, uv.y * m.target.y}
		center_x := p.x >= u.target_x[1] && p.x < u.target_x[2]
		center_y := p.y >= u.target_y[1] && p.y < u.target_y[2]
		mapped = math.Vec2{map_slice_axis(p.x, u.target_x, u.source_x, if center_y {
			u.tile[0]
		} else {
			u.tile[1]
		}) / u.tile[2], map_slice_axis(p.y, u.target_y, u.source_y, if center_x {
			u.tile[0]
		} else {
			u.tile[1]
		}) / u.tile[3]}
	} else {
		if u.tile[0] > 1 && uv.x >= 0 && uv.x < 1 {
			mapped.x = fract_positive(uv.x * u.tile[0])
		}
		if u.tile[1] > 1 && uv.y >= 0 && uv.y < 1 {
			mapped.y = fract_positive(uv.y * u.tile[1])
		}
		mapped = mapped.clamp(math.Vec2{}, math.Vec2{1, 1})
	}
	return math.Vec2{u.source[0] + mapped.x * u.source[2], u.source[1] + mapped.y * u.source[3]}
}

fn fract_positive(x f32) f32 {
	return x - f32(int(x))
}

fn map_slice_axis(p f32, dst [4]f32, src [4]f32, stretch f32) f32 {
	region := if p < dst[1] {
		0
	} else if p < dst[2] {
		1
	} else {
		2
	}
	span := dst[region + 1] - dst[region]
	source_span := src[region + 1] - src[region]
	mut f := if span > 0 { (p - dst[region]) / span } else { f32(0) }
	f = if f < 0 {
		f32(0)
	} else if f > 1 {
		f32(1)
	} else {
		f
	}
	if region == 1 && stretch > 0 && source_span > 0 && span > source_span * stretch {
		f = fract_positive((p - dst[region]) / (source_span * stretch))
	}
	return src[region] + f * source_span
}
