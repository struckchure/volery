module image

import math

// Mip generation for the compressed image saver (Bevy's `ctt` generates
// them with a Lanczos3 filter, a triangle filter for normal maps). Surfaces
// are filtered as linear RGBA f32: sRGB is decoded first and encoded again.

// MipmapFilter is the downsampling filter.
pub enum MipmapFilter {
	lanczos3
	triangle
}

// Surface is one linear RGBA f32 image (one layer of one level).
pub struct Surface {
pub mut:
	width  int
	height int
	px     []f32 // RGBA, rows of `width`
}

// can_filter reports whether `f` converts to and from linear RGBA floats
// (the formats whose mips the saver can build).
pub fn can_filter(f TextureFormat) bool {
	return f in [.rgba8_unorm, .rgba8_unorm_srgb, .bgra8_unorm, .bgra8_unorm_srgb, .r8_unorm,
		.rg8_unorm, .rgba16_float, .rg16_float, .r16_float, .rgba32_float, .r32_float, .rg32_float]
}

fn srgb_decode(c f32) f32 {
	return if c <= 0.04045 { c / 12.92 } else { f32(math.pow((c + 0.055) / 1.055, 2.4)) }
}

fn srgb_encode(c f32) f32 {
	v := if c <= 0.0031308 { c * 12.92 } else { f32(1.055 * math.pow(c, 1.0 / 2.4) - 0.055) }
	return if v < 0 {
		0
	} else if v > 1 {
		1
	} else {
		v
	}
}

fn unorm8(v f32) u8 {
	c := if v < 0 {
		f32(0)
	} else if v > 1 {
		f32(1)
	} else {
		v
	}
	return u8(c * 255 + 0.5)
}

// f16 conversions (IEEE half, round to nearest; denormals flushed).
fn half_to_f32(h u16) f32 {
	sign := u32(h & 0x8000) << 16
	exp := int((h >> 10) & 0x1f)
	mant := u32(h & 0x3ff)
	bits := if exp == 0 {
		sign
	} else if exp == 31 {
		sign | 0x7f800000 | (mant << 13)
	} else {
		sign | u32(exp - 15 + 127) << 23 | (mant << 13)
	}
	return math.f32_from_bits(bits)
}

fn f32_to_half(v f32) u16 {
	bits := math.f32_bits(v)
	sign := u16((bits >> 16) & 0x8000)
	exp := int((bits >> 23) & 0xff) - 127 + 15
	mant := bits & 0x7fffff
	if exp >= 31 {
		return sign | 0x7c00
	}
	if exp <= 0 {
		return sign
	}
	mut h := u32(sign) | u32(exp) << 10 | (mant >> 13)
	if mant & 0x1000 != 0 {
		h++
	}
	return u16(h)
}

// surface_of reads layer `layer` of mip 0 of `img` as linear RGBA.
pub fn surface_of(img &Image, layer int) !Surface {
	if !can_filter(img.format) {
		return error('cannot filter ${img.format}')
	}
	w := int(img.width)
	h := int(img.height)
	n := w * h
	size := img.format.surface_size(img.width, img.height)
	base := layer * size
	d := img.data
	mut px := []f32{len: n * 4}
	for i in 0 .. n {
		mut c := [f32(0), 0, 0, 1]!
		match img.format {
			.rgba8_unorm, .rgba8_unorm_srgb, .bgra8_unorm, .bgra8_unorm_srgb {
				o := base + i * 4
				for k in 0 .. 4 {
					c[k] = f32(d[o + k]) / 255
				}
				if img.format in [.bgra8_unorm, .bgra8_unorm_srgb] {
					c[0], c[2] = c[2], c[0]
				}
				if img.format.is_srgb() {
					for k in 0 .. 3 {
						c[k] = srgb_decode(c[k])
					}
				}
			}
			.r8_unorm {
				c[0] = f32(d[base + i]) / 255
			}
			.rg8_unorm {
				c[0] = f32(d[base + i * 2]) / 255
				c[1] = f32(d[base + i * 2 + 1]) / 255
			}
			.rgba16_float, .rg16_float, .r16_float {
				ch := img.format.block_copy_size() / 2
				for k in 0 .. ch {
					o := base + (i * ch + k) * 2
					c[k] = half_to_f32(u16(d[o]) | u16(d[o + 1]) << 8)
				}
			}
			.rgba32_float, .r32_float, .rg32_float {
				ch := img.format.block_copy_size() / 4
				for k in 0 .. ch {
					o := base + (i * ch + k) * 4
					c[k] = math.f32_from_bits(u32(d[o]) | u32(d[o + 1]) << 8 | u32(d[o + 2]) << 16 | u32(d[o + 3]) << 24)
				}
			}
			else {}
		}
		for k in 0 .. 4 {
			px[i * 4 + k] = c[k]
		}
	}
	return Surface{w, h, px}
}

// encode_surface writes a linear surface in `format`.
pub fn encode_surface(s &Surface, format TextureFormat) []u8 {
	n := s.width * s.height
	mut out := []u8{cap: format.surface_size(u32(s.width), u32(s.height))}
	for i in 0 .. n {
		mut c := [s.px[i * 4], s.px[i * 4 + 1], s.px[i * 4 + 2], s.px[i * 4 + 3]]!
		match format {
			.rgba8_unorm, .rgba8_unorm_srgb, .bgra8_unorm, .bgra8_unorm_srgb {
				if format.is_srgb() {
					for k in 0 .. 3 {
						c[k] = srgb_encode(c[k])
					}
				}
				if format in [.bgra8_unorm, .bgra8_unorm_srgb] {
					c[0], c[2] = c[2], c[0]
				}
				for k in 0 .. 4 {
					out << unorm8(c[k])
				}
			}
			.r8_unorm {
				out << unorm8(c[0])
			}
			.rg8_unorm {
				out << unorm8(c[0])
				out << unorm8(c[1])
			}
			.rgba16_float, .rg16_float, .r16_float {
				for k in 0 .. format.block_copy_size() / 2 {
					v := f32_to_half(c[k])
					out << u8(v)
					out << u8(v >> 8)
				}
			}
			.rgba32_float, .r32_float, .rg32_float {
				for k in 0 .. format.block_copy_size() / 4 {
					b := math.f32_bits(c[k])
					out << [u8(b), u8(b >> 8), u8(b >> 16), u8(b >> 24)]
				}
			}
			else {}
		}
	}
	return out
}

fn sinc(x f64) f64 {
	if x == 0 {
		return 1
	}
	return math.sin(math.pi * x) / (math.pi * x)
}

fn filter_weight(f MipmapFilter, x f64) f64 {
	ax := math.abs(x)
	return match f {
		.lanczos3 {
			if ax < 3 { sinc(x) * sinc(x / 3) } else { 0 }
		}
		.triangle {
			if ax < 1 { 1 - ax } else { 0 }
		}
	}
}

fn filter_radius(f MipmapFilter) f64 {
	return match f {
		.lanczos3 { 3 }
		.triangle { 1 }
	}
}

// resample_axis scales one axis of `src` to `dst_len` samples.
fn resample_axis(src []f32, w int, h int, dst_len int, horizontal bool, f MipmapFilter) []f32 {
	src_len := if horizontal { w } else { h }
	other := if horizontal { h } else { w }
	scale := f64(src_len) / f64(dst_len)
	support := filter_radius(f) * math.max(scale, 1)
	out_w := if horizontal { dst_len } else { w }
	mut out := []f32{len: out_w * (if horizontal { h } else { dst_len }) * 4}
	for d in 0 .. dst_len {
		center := (f64(d) + 0.5) * scale - 0.5
		lo := int(math.floor(center - support))
		hi := int(math.ceil(center + support))
		mut weights := []f64{}
		mut total := 0.0
		for s in lo .. hi + 1 {
			wt := filter_weight(f, (f64(s) - center) / math.max(scale, 1))
			weights << wt
			total += wt
		}
		for o in 0 .. other {
			mut acc := [0.0, 0, 0, 0]!
			for k in 0 .. weights.len {
				s := lo + k
				sc := if s < 0 {
					0
				} else if s >= src_len {
					src_len - 1
				} else {
					s
				}
				i := if horizontal { (o * w + sc) * 4 } else { (sc * w + o) * 4 }
				for c in 0 .. 4 {
					acc[c] += f64(src[i + c]) * weights[k]
				}
			}
			oi := if horizontal { (o * out_w + d) * 4 } else { (d * out_w + o) * 4 }
			for c in 0 .. 4 {
				out[oi + c] = f32(acc[c] / total)
			}
		}
	}
	return out
}

// downsample halves a surface (each side at least 1) with `f`.
pub fn downsample(s &Surface, f MipmapFilter) Surface {
	nw := if s.width / 2 > 0 { s.width / 2 } else { 1 }
	nh := if s.height / 2 > 0 { s.height / 2 } else { 1 }
	horiz := resample_axis(s.px, s.width, s.height, nw, true, f)
	vert := resample_axis(horiz, nw, s.height, nh, false, f)
	return Surface{nw, nh, vert}
}

// mip_count returns the full chain length of a `w` × `h` image.
pub fn mip_count(w u32, h u32) u32 {
	mut n := u32(1)
	mut m := if w > h { w } else { h }
	for m > 1 {
		m /= 2
		n++
	}
	return n
}
