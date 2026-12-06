// Rect lights (Bevy's `RectLight`, T11n): the LTC lookup tables and a CPU
// port of Bevy's `rect_light` (bevy_pbr/src/render/pbr_lighting.wesl,
// 0.20.1), the oracle the shader is tested against.
module pbr

import math as stdmath
import volery.pkg.math
import volery.pkg.render

// Binding of the LTC tables in the forward shader (spec §3.3): a two-layer
// 64x64 rgba16f array in view 8, sampled with the linear-clamp sampler 2
// the environment array binds.
pub const area_light_luts_view_slot = 8
pub const area_light_luts_sampler_slot = 2

// area_light_luts_file returns the embedded LTC tables: Bevy's
// `ltc/ltc.ktx2` (GGX inverse-matrix and magnitude/Fresnel layers, Heitz et
// al. 2016), decoded by tools/luts.vsh.
pub fn area_light_luts_file() []u8 {
	return $embed_file('../../assets/luts/ltc.lut', .zlib).to_bytes()
}

// AreaLightLuts is the CPU copy of the LTC tables (Bevy's `AreaLightLuts`
// image), as f32 texels, layer by layer.
pub struct AreaLightLuts {
pub:
	size   int
	texels []f32 // rgba, size * size per layer, two layers
}

// area_light_luts decodes the embedded tables.
pub fn area_light_luts() !AreaLightLuts {
	l := render.parse_lut(area_light_luts_file())!
	if l.format != .rgba16_float || l.width != l.height || l.depth != 2 {
		return error('pbr: LTC tables must be a square two-layer rgba16f array')
	}
	mut texels := []f32{len: l.width * l.height * 2 * 4}
	for i in 0 .. texels.len {
		texels[i] = half_to_f32(u16(l.texels[i * 2]) | (u16(l.texels[i * 2 + 1]) << 8))
	}
	return AreaLightLuts{
		size:   l.width
		texels: texels
	}
}

fn half_to_f32(h u16) f32 {
	sign := if h & 0x8000 != 0 { f32(-1) } else { f32(1) }
	exponent := int((h >> 10) & 0x1f)
	mantissa := f32(h & 0x3ff)
	if exponent == 0 {
		return sign * mantissa * f32(stdmath.pow(2, -24))
	}
	if exponent == 31 {
		return if mantissa == 0 { sign * f32(stdmath.inf(1)) } else { f32(stdmath.nan()) }
	}
	return sign * (1 + mantissa / 1024) * f32(stdmath.pow(2, exponent - 15))
}

// sample is a bilinear, clamp-to-edge lookup at `uv` in `layer` (the GPU's
// linear sampler at level 0).
pub fn (l &AreaLightLuts) sample(uv math.Vec2, layer int) math.Vec4 {
	x := uv.x * l.size - 0.5
	y := uv.y * l.size - 0.5
	x0, y0 := int(stdmath.floor(x)), int(stdmath.floor(y))
	fx, fy := x - f32(x0), y - f32(y0)
	mut out := [4]f32{}
	for c in 0 .. 4 {
		a := l.texel(x0, y0, layer, c) * (1 - fx) + l.texel(x0 + 1, y0, layer, c) * fx
		b := l.texel(x0, y0 + 1, layer, c) * (1 - fx) + l.texel(x0 + 1, y0 + 1, layer, c) * fx
		out[c] = a * (1 - fy) + b * fy
	}
	return math.Vec4{out[0], out[1], out[2], out[3]}
}

fn (l &AreaLightLuts) texel(x int, y int, layer int, c int) f32 {
	cx := if x < 0 {
		0
	} else if x >= l.size {
		l.size - 1
	} else {
		x
	}
	cy := if y < 0 {
		0
	} else if y >= l.size {
		l.size - 1
	} else {
		y
	}
	return l.texels[((layer * l.size + cy) * l.size + cx) * 4 + c]
}

// ltc_integrate_edge is Bevy's edge integral of the LTC-transformed polygon
// (Heitz et al. 2016, Eq. 11, with the fitted theta/sin(theta)).
pub fn ltc_integrate_edge(v1 math.Vec3, v2 math.Vec3) f32 {
	x := v1.dot(v2)
	y := f32(stdmath.abs(x))
	a := 0.8543985 + (0.4965155 + 0.0145206 * y) * y
	b := 3.4175940 + (4.1616724 + y) * y
	v := a / b
	theta_sintheta := if x > 0 {
		v
	} else {
		0.5 / f32(stdmath.sqrt(stdmath.max(1 - x * x, 1e-7))) - v
	}
	return v1.cross(v2).z * theta_sintheta
}

// ltc_integrate_quad integrates the quad `points` seen from `p` with normal
// `n` and view `v` under the inverse LTC matrix `minv` ([t.x, t.y, t.z, t.w]
// of Bevy's `mat3x3(t.x,0,t.y, 0,1,0, t.z,0,t.w)`), clipped to the upper
// hemisphere.
pub fn ltc_integrate_quad(n math.Vec3, v math.Vec3, p math.Vec3, minv math.Vec4, points [4]math.Vec3) f32 {
	t1 := (v - n.mul_scalar(v.dot(n))).normalize()
	t2 := n.cross(t1).neg()
	mut l := [4]math.Vec3{}
	for i in 0 .. 4 {
		w := points[i] - p
		local := math.Vec3{t1.dot(w), t2.dot(w), n.dot(w)}
		l[i] = math.Vec3{minv.x * local.x + minv.z * local.z, local.y, minv.y * local.x +
			minv.w * local.z}
	}
	mut clipped := [5]math.Vec3{}
	mut count := 0
	for i in 0 .. 4 {
		a := l[i]
		b := l[(i + 1) % 4]
		if a.z >= 0 {
			clipped[count] = a
			count++
		}
		if (a.z >= 0) != (b.z >= 0) {
			clipped[count] = a.lerp(b, a.z / (a.z - b.z))
			count++
		}
	}
	if count == 0 {
		return 0
	}
	for i in 0 .. count {
		clipped[i] = clipped[i].normalize()
	}
	mut sum := f32(0)
	for i in 0 .. count {
		sum += ltc_integrate_edge(clipped[i], clipped[(i + 1) % count])
	}
	return sum
}

// rect_light_corners returns the rectangle's corners in Bevy's order.
pub fn rect_light_corners(l PhysicalLight) [4]math.Vec3 {
	hw := l.direction.mul_scalar(l.width * 0.5)
	hh := l.up.mul_scalar(l.height * 0.5)
	return [l.position + hw - hh, l.position - hw - hh, l.position - hw + hh, l.position + hw + hh]!
}

// rect_light_reference is the CPU form of Bevy's `rect_light` (single
// layer: no clearcoat), unexposed, with the same F0 as the point lights.
pub fn rect_light_reference(l PhysicalLight, position math.Vec3, n math.Vec3, v math.Vec3, base math.Vec3, metallic f32, pr f32, reflectance f32) math.Vec3 {
	luts := area_light_luts() or { return math.Vec3{} }
	delta := l.position - position
	x := delta.length_squared() * l.inverse_range_squared
	smooth := f32(stdmath.max(1 - x * x, 0))
	range_falloff := smooth * smooth
	corners := rect_light_corners(l)
	light_normal := l.up.cross(l.direction)
	if light_normal.dot(position - corners[0]) <= 0 {
		return math.Vec3{}
	}
	m := f32(stdmath.max(0, stdmath.min(metallic, 1)))
	nv := f32(stdmath.max(n.dot(v), 0.0001))
	uv := math.Vec2{pr, f32(stdmath.sqrt(1 - nv))}.mul_scalar(63.0 / 64.0).add_scalar(0.5 / 64.0)
	t1 := luts.sample(uv, 0)
	t2 := luts.sample(uv, 1)
	spec := ltc_integrate_quad(n, v, position, t1, corners)
	diff := ltc_integrate_quad(n, v, position, math.Vec4{1, 0, 0, 1}, corners)
	f0 := math.Vec3{0.16 * reflectance * reflectance, 0.16 * reflectance * reflectance, 0.16 * reflectance * reflectance}.lerp(base,
		m)
	spec_weight := f0.mul_scalar(t2.x) + (math.Vec3{1, 1, 1} - f0).mul_scalar(t2.y)
	diffuse := base.mul_scalar(1 - m)
	return (spec_weight.mul_scalar(spec) + diffuse.mul_scalar(diff)) * l.radiance.mul_scalar(range_falloff)
}

// create_area_light_luts_texture uploads the LTC tables as a two-layer 2D
// array (Bevy's `area_light_luts` image).
fn create_area_light_luts_texture() !render.Texture {
	l := render.parse_lut(area_light_luts_file())!
	return render.create_texture(render.TextureDescriptor{
		label:     'area_light_luts'
		width:     l.width
		height:    l.height
		layers:    l.depth
		format:    l.format
		dimension: .d2_array
	}, l.texels)
}

// area_light_luts_view_key returns `mesh_key_area_light_luts` for a view
// whose light table has a rect light this frame.
fn area_light_luts_view_key(view u64) MeshPipelineKey {
	st := physical_lighting_state() or { return mesh_key_none }
	snapshot := st.cpu_snapshots[view] or { return mesh_key_none }
	if snapshot.lights.any(it.kind == .rect) {
		return mesh_key_area_light_luts
	}
	return mesh_key_none
}
