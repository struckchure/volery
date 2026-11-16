// Acceptance-only CPU oracle adapted from frozen post_process/{settings,tony,
// display_luts}.v. Uses canonical enums and embedded VLUT assets; no rendering.
module tone_probe

import math
import volery.pkg.render

pub const radiance = [f32(400), 200, 80]!
pub const grading_ev = f32(0.75)
pub const code_tolerance = 3

// methods includes every canonical mode, beginning with the unauthored default.
pub fn methods() []render.Tonemapping {
	return [render.Tonemapping.default(), .none, .linear, .reinhard, .reinhard_luminance, .aces_fitted,
		.agx, .somewhat_boring_display_transform, .blender_filmic, .khronos_pbr_neutral]
}

// expected_codes applies camera exposure once, then authored grading exposure
// (except for none's bypass), the selected operator and one sRGB output transfer.
pub fn expected_codes(method render.Tonemapping, exposure f32, grading f32) ![3]f32 {
	mut rgb := [radiance[0], radiance[1], radiance[2]]!
	for i in 0 .. 3 {
		rgb[i] *= exposure * if method == .none { f32(1) } else { f32(math.pow(2, grading)) }
	}
	mapped := reference_tone(rgb, method)!
	mut codes := [3]f32{}
	for i in 0 .. 3 {
		x := clamp(mapped[i], 0, 1)
		codes[i] = 255 * if x <= 0.0031308 {
			12.92 * x
		} else {
			f32(1.055 * math.pow(x, 1.0 / 2.4) - 0.055)
		}
	}
	return codes
}

fn clamp(x f32, lo f32, hi f32) f32 {
	return if x < lo {
		lo
	} else if x > hi {
		hi
	} else {
		x
	}
}

fn luminance(rgb [3]f32) f32 {
	return rgb[0] * 0.2126 + rgb[1] * 0.7152 + rgb[2] * 0.0722
}

fn matrix_mul(rgb [3]f32, rows [3][3]f32) [3]f32 {
	mut out := [3]f32{}
	for i in 0 .. 3 {
		out[i] = rows[i][0] * rgb[0] + rows[i][1] * rgb[1] + rows[i][2] * rgb[2]
	}
	return out
}

// reference_tone evaluates the operator independently of GPU shader execution.
// LUT methods decode the same authored assets with CPU trilinear interpolation.
pub fn reference_tone(rgb [3]f32, method render.Tonemapping) ![3]f32 {
	if method.uses_lut() {
		return lookup(rgb, method)
	}
	if method == .aces_fitted {
		mut v := matrix_mul(rgb, [[f32(0.59719), 0.35458, 0.04823]!, [f32(0.07600), 0.90834, 0.01566]!,
			[f32(0.02840), 0.13383, 0.83777]!]!)
		for i, x in v {
			v[i] = (x * (x + 0.0245786) - 0.000090537) /
				(x * (0.983729 * x + 0.4329510) + 0.238081)
		}
		v = matrix_mul(v, [[f32(1.60475), -0.53108, -0.07367]!, [f32(-0.10208), 1.10813, -0.00605]!,
			[f32(-0.00327), -0.07276, 1.07602]!]!)
		for i in 0 .. 3 {
			v[i] = clamp(v[i], 0, 1)
		}
		return v
	}
	if method == .somewhat_boring_display_transform {
		y := luminance(rgb)
		cb := rgb[0] * -0.1146 + rgb[1] * -0.3854 + rgb[2] * 0.5
		cr := rgb[0] * 0.5 + rgb[1] * -0.4542 + rgb[2] * -0.0458
		bt := f32(1 - math.exp(-math.sqrt(cb * cb + cr * cr) * 2.4))
		desat := f32(math.max((bt - 0.7) * 0.8, 0))
		tm_luma := f32(1 - math.exp(-y))
		mut out := [3]f32{}
		for i in 0 .. 3 {
			tm0 := rgb[i] * tm_luma / f32(math.max(y, 0.00001))
			tm1 := f32(1 - math.exp(-(rgb[i] * (1 - desat * desat) + y * desat * desat)))
			out[i] = (tm0 * (1 - bt * bt) + tm1 * bt * bt) * 0.97
		}
		return out
	}
	if method == .khronos_pbr_neutral {
		return pbr_neutral(rgb)
	}
	mut out := [rgb[0], rgb[1], rgb[2]]!
	for i, x in rgb {
		out[i] = match method {
			.reinhard { x / (1 + x) }
			.reinhard_luminance { x / (1 + luminance(rgb)) }
			else { x }
		}
	}
	return out
}

// Khronos PBR Neutral's published toe/compression equations (the new canonical
// operator absent from the frozen source). This is a CPU reference, not a shader.
fn pbr_neutral(rgb [3]f32) [3]f32 {
	minimum := f32(math.min(rgb[0], math.min(rgb[1], rgb[2])))
	offset := if minimum < 0.08 { minimum - 6.25 * minimum * minimum } else { f32(0.04) }
	mut out := [rgb[0] - offset, rgb[1] - offset, rgb[2] - offset]!
	peak := f32(math.max(out[0], math.max(out[1], out[2])))
	if peak < 0.76 {
		return out
	}
	new_peak := 1 - f32(0.24 * 0.24) / (peak + 0.24 - 0.76)
	desat := 1 - 1 / (0.15 * (peak - new_peak) + 1)
	for i in 0 .. 3 {
		out[i] = out[i] * (new_peak / peak) * (1 - desat) + new_peak * desat
	}
	return out
}

fn half_to_float(word u16) f32 {
	sign := if word & 0x8000 != 0 { f32(-1) } else { f32(1) }
	exponent := int((word >> 10) & 31)
	mantissa := int(word & 1023)
	return sign * if exponent == 0 {
		f32(mantissa) * f32(math.pow(2, -24))
	} else {
		f32(1024 + mantissa) * f32(math.pow(2, exponent - 25))
	}
}

fn lut_texel(lut &render.LutData, x int, y int, z int) [3]f32 {
	index := x + y * lut.width + z * lut.width * lut.height
	bytes := lut.texels
	if lut.format == .rgb9e5_ufloat {
		p := index * 4
		word := u32(bytes[p]) | u32(bytes[p + 1]) << 8 | u32(bytes[p + 2]) << 16 | u32(bytes[p + 3]) << 24
		scale := f32(math.pow(2, int(word >> 27) - 24))
		return [f32(word & 511) * scale, f32((word >> 9) & 511) * scale,
			f32((word >> 18) & 511) * scale]!
	}
	mut out := [3]f32{}
	for c in 0 .. 3 {
		p := index * 8 + c * 2
		out[c] = half_to_float(u16(bytes[p]) | u16(bytes[p + 1]) << 8)
	}
	return out
}

fn lookup(rgb [3]f32, method render.Tonemapping) ![3]f32 {
	data := match method {
		.tony_mc_mapface { render.tony_mc_mapface_lut_file() }
		.agx { render.agx_lut_file() }
		else { render.blender_filmic_lut_file() }
	}
	lut := render.parse_lut(data)!
	mut values := [rgb[0], rgb[1], rgb[2]]!
	if method == .agx {
		values = matrix_mul(rgb, [[f32(0.84247906), 0.0784336, 0.07922375]!,
			[f32(0.04232824), 0.87846864, 0.07916613]!, [f32(0.04237565), 0.0784336, 0.87914297]!]!)
	}
	mut low := [3]int{}
	mut high := [3]int{}
	mut fraction := [3]f32{}
	for i, value in values {
		mut coordinate := f32(0)
		if method == .tony_mc_mapface {
			coordinate = value / (value + 1)
		} else {
			min_ev := if method == .agx { f32(-10) } else { f32(-11) }
			max_ev := if method == .agx { f32(6.5) } else { f32(12) }
			x := if value < 0.00003051757 { value + 0.00001525878 } else { value }
			coordinate = clamp((f32(math.log2(x / 0.18)) - min_ev) / (max_ev - min_ev), 0, 1)
		}
		p := coordinate * f32(lut.width - 1)
		low[i] = int(p)
		high[i] = if low[i] < lut.width - 1 { low[i] + 1 } else { lut.width - 1 }
		fraction[i] = p - f32(low[i])
	}
	mut out := [3]f32{}
	for z in 0 .. 2 {
		for y in 0 .. 2 {
			for x in 0 .. 2 {
				sample := lut_texel(&lut, if x == 0 { low[0] } else { high[0] },
					if y == 0 { low[1] } else { high[1] }, if z == 0 { low[2] } else { high[2] })
				weight := (if x == 0 { 1 - fraction[0] } else { fraction[0] }) *
					(if y == 0 { 1 - fraction[1] } else { fraction[1] }) *
					(if z == 0 { 1 - fraction[2] } else { fraction[2] })
				for c in 0 .. 3 {
					out[c] += sample[c] * weight
				}
			}
		}
	}
	return out
}
