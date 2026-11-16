module image

import math as stdmath
import compress.zlib
import hash.crc32
import volery.internal.wuffs

// decode_tga decodes a TGA (uncompressed or RLE; true-colour, grey or
// colour-mapped) to RGBA8, with Wuffs.
pub fn decode_tga(b []u8) !Image {
	return from_wuffs(wuffs.decode(.tga, b)!)
}

// decode_qoi decodes a QOI image to RGBA8, with Wuffs.
pub fn decode_qoi(b []u8) !Image {
	return from_wuffs(wuffs.decode(.qoi, b)!)
}

// from_wuffs makes an RGBA8 image (`rgba8_unorm_srgb`, the caller sets the
// format) of Wuffs' output.
fn from_wuffs(d wuffs.Decoded) Image {
	return Image{
		width:  u32(d.width)
		height: u32(d.height)
		format: .rgba8_unorm_srgb
		data:   d.rgba
	}
}

// decode_hdr decodes a Radiance RGBE (`.hdr`) image to `rgba32_float`, as
// Bevy does.
pub fn decode_hdr(b []u8) !Image {
	mut pos := 0
	mut w := 0
	mut h := 0
	// Header lines until an empty line, then the resolution line.
	for {
		nl := b[pos..].index(`\n`)
		if nl < 0 {
			return error('hdr: bad header')
		}
		line := b[pos..pos + nl].bytestr()
		pos += nl + 1
		if line == '' {
			rl := b[pos..].index(`\n`)
			if rl < 0 {
				return error('hdr: missing resolution')
			}
			res := b[pos..pos + rl].bytestr().split(' ')
			pos += rl + 1
			if res.len != 4 || res[0] != '-Y' || res[2] != '+X' {
				return error('hdr: unsupported orientation ${res}')
			}
			h = res[1].int()
			w = res[3].int()
			break
		}
	}
	mut rgbe := []u8{len: w * h * 4}
	for y in 0 .. h {
		row := y * w * 4
		if w >= 8 && w < 32768 && pos + 4 <= b.len && b[pos] == 2 && b[pos + 1] == 2
			&& b[pos + 2] & 0x80 == 0 {
			pos += 4
			for c in 0 .. 4 {
				mut x := 0
				for x < w {
					count := int(b[pos])
					pos++
					if count > 128 {
						v := b[pos]
						pos++
						for _ in 0 .. count - 128 {
							rgbe[row + x * 4 + c] = v
							x++
						}
					} else {
						for _ in 0 .. count {
							rgbe[row + x * 4 + c] = b[pos]
							pos++
							x++
						}
					}
				}
			}
		} else {
			for x in 0 .. w {
				for c in 0 .. 4 {
					rgbe[row + x * 4 + c] = b[pos]
					pos++
				}
			}
		}
	}
	mut out := []u8{len: w * h * 16}
	for i in 0 .. w * h {
		e := rgbe[i * 4 + 3]
		mut rgb := [f32(0), 0, 0]!
		if e != 0 {
			f := f32(stdmath.ldexp(1.0, int(e) - (128 + 8)))
			rgb = [f32(rgbe[i * 4]) * f, f32(rgbe[i * 4 + 1]) * f, f32(rgbe[i * 4 + 2]) * f]!
		}
		vals := [rgb[0], rgb[1], rgb[2], f32(1.0)]
		for k, v in vals {
			bits := stdmath.f32_bits(v)
			o := i * 16 + k * 4
			out[o] = u8(bits)
			out[o + 1] = u8(bits >> 8)
			out[o + 2] = u8(bits >> 16)
			out[o + 3] = u8(bits >> 24)
		}
	}
	return Image{
		width:  u32(w)
		height: u32(h)
		format: .rgba32_float
		data:   out
	}
}

// encode_png encodes an RGBA8 image as PNG (Bevy's `ImageSaver`, used by
// screenshots): one IDAT chunk, filter 0 rows, zlib from vlib (pure V).
pub fn encode_png(img &Image) ![]u8 {
	if img.format !in [.rgba8_unorm_srgb, .rgba8_unorm] {
		return error('png: only RGBA8 images can be encoded')
	}
	w := int(img.width)
	h := int(img.height)
	mut raw := []u8{cap: (w * 4 + 1) * h}
	for y in 0 .. h {
		raw << 0
		raw << img.data[y * w * 4..(y + 1) * w * 4]
	}
	mut out := [u8(0x89), `P`, `N`, `G`, `\r`, `\n`, 0x1a, `\n`]
	mut ihdr := []u8{}
	put_u32(mut ihdr, u32(w))
	put_u32(mut ihdr, u32(h))
	ihdr << [u8(8), 6, 0, 0, 0]
	png_chunk(mut out, 'IHDR', ihdr)
	png_chunk(mut out, 'IDAT', zlib.compress(raw)!)
	png_chunk(mut out, 'IEND', [])
	return out
}

fn put_u32(mut b []u8, v u32) {
	b << [u8(v >> 24), u8(v >> 16), u8(v >> 8), u8(v)]
}

fn png_chunk(mut out []u8, kind string, data []u8) {
	put_u32(mut out, u32(data.len))
	mut body := kind.bytes()
	body << data
	out << body
	put_u32(mut out, crc32.sum(body))
}
