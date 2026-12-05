module frame_time_graph

import encoding.binary
import math as stdmath
import volery.pkg.asset
import volery.pkg.image
import volery.pkg.shader
import volery.shaders.gen

fn texel(img &image.Image, i int) (f32, f32) {
	off := i * 16
	r := stdmath.f32_from_bits(binary.little_endian_u32(img.data[off..off + 4]))
	g := stdmath.f32_from_bits(binary.little_endian_u32(img.data[off + 4..off + 8]))
	return r, g
}

// Bevy's `FrameTimeGraphConfigUniform::new`.
fn test_config_uniform() {
	c := FrameTimeGraphConfigUniform.new(60, 30, true)
	assert stdmath.abs(c.dt_min - f32(1.0 / 72.0)) < 1e-7
	assert stdmath.abs(c.dt_max - f32(1.0 / 30.0)) < 1e-7
	assert stdmath.abs(c.dt_min_log2 - f32(stdmath.log2(1.0 / 72.0))) < 1e-5
	assert c.proportional_width
	h := asset.Handle[image.Image]{}
	n := c.material_node(h)
	assert n.material == material_key
	assert n.params[0] == c.dt_min && n.params[3] == c.dt_max_log2
	assert FrameTimeGraphConfigUniform.new(60, 30, false).material_node(h).material == material_key_fixed
}

// Values are stored oldest first in `.r`, with their count in the first
// texel's `.g`; past the width only the newest are kept.
fn test_write_values() {
	mut img := values_image(4)
	assert img.width == 4 && img.height == 1 && img.format == .rgba32_float
	assert !img.sampler.is_default
	write_values(mut img, [f32(0.01), 0.02])
	r0, g0 := texel(&img, 0)
	r1, _ := texel(&img, 1)
	r2, _ := texel(&img, 2)
	assert r0 == 0.01 && r1 == 0.02 && r2 == 0 && g0 == 2
	write_values(mut img, [f32(1), 2, 3, 4, 5, 6])
	a, n := texel(&img, 0)
	d, _ := texel(&img, 3)
	assert a == 3 && d == 6 && n == 4
}

// Both materials compile on every dialect and read their values in view 0
// as unfilterable floats.
fn test_programs_compile() {
	t := gen.table()
	for d in shader.all_dialects() {
		for defs in [[shader.def('PROPORTIONAL_WIDTH')], []shader.ShaderDefVal{}] {
			v := t.get(shader_module, d, defs) or { panic('${d} ${defs}: ${err}') }
			views := v.views.filter(it.slot == 0)
			assert views.len == 1
			assert views[0].sample_type == .unfilterable_float
		}
	}
}
