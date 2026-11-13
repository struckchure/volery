module image

import math as stdmath
import compress.zlib
import hash.crc32

// decode_tga decodes uncompressed and RLE true-colour and grey TGA files
// to RGBA8.
pub fn decode_tga(b []u8) !Image {
	if b.len < 18 {
		return error('tga: file too short')
	}
	id_len := int(b[0])
	color_map := b[1]
	kind := b[2]
	w := int(b[12]) | (int(b[13]) << 8)
	h := int(b[14]) | (int(b[15]) << 8)
	bpp := int(b[16])
	desc := b[17]
	if color_map != 0 {
		return error('tga: colour-mapped images are not supported')
	}
	if kind !in [2, 3, 10, 11] {
		return error('tga: image type ${kind} is not supported')
	}
	px := bpp / 8
	if px !in [1, 3, 4] {
		return error('tga: ${bpp} bits per pixel is not supported')
	}
	mut pos := 18 + id_len
	mut raw := []u8{cap: w * h * px}
	if kind in [2, 3] {
		need := w * h * px
		if pos + need > b.len {
			return error('tga: truncated pixel data')
		}
		raw << b[pos..pos + need]
	} else {
		for raw.len < w * h * px {
			if pos >= b.len {
				return error('tga: truncated RLE data')
			}
			head := b[pos]
			pos++
			count := int(head & 0x7f) + 1
			if head & 0x80 != 0 {
				if pos + px > b.len {
					return error('tga: truncated RLE packet')
				}
				pixel := b[pos..pos + px]
				pos += px
				for _ in 0 .. count {
					raw << pixel
				}
			} else {
				if pos + count * px > b.len {
					return error('tga: truncated raw packet')
				}
				raw << b[pos..pos + count * px]
				pos += count * px
			}
		}
	}
	top_down := desc & 0x20 != 0
	mut out := []u8{len: w * h * 4}
	for y in 0 .. h {
		sy := if top_down { y } else { h - 1 - y }
		for x in 0 .. w {
			s := (sy * w + x) * px
			d := (y * w + x) * 4
			if px == 1 {
				out[d], out[d + 1], out[d + 2], out[d + 3] = raw[s], raw[s], raw[s], 255
			} else {
				out[d] = raw[s + 2]
				out[d + 1] = raw[s + 1]
				out[d + 2] = raw[s]
				out[d + 3] = if px == 4 { raw[s + 3] } else { 255 }
			}
		}
	}
	return Image{
		width:  u32(w)
		height: u32(h)
		data:   out
	}
}

// decode_qoi decodes a QOI image to RGBA8.
pub fn decode_qoi(b []u8) !Image {
	if b.len < 22 || b[0..4].bytestr() != 'qoif' {
		return error('qoi: bad header')
	}
	w := (u32(b[4]) << 24) | (u32(b[5]) << 16) | (u32(b[6]) << 8) | u32(b[7])
	h := (u32(b[8]) << 24) | (u32(b[9]) << 16) | (u32(b[10]) << 8) | u32(b[11])
	n := int(w * h)
	mut out := []u8{len: n * 4}
	mut index := [64][4]u8{}
	mut px := [u8(0), 0, 0, 255]!
	mut pos := 14
	mut run := 0
	end := b.len - 8
	for i in 0 .. n {
		if run > 0 {
			run--
		} else if pos < end {
			c := b[pos]
			pos++
			if c == 0xfe {
				px[0], px[1], px[2] = b[pos], b[pos + 1], b[pos + 2]
				pos += 3
			} else if c == 0xff {
				px[0], px[1], px[2], px[3] = b[pos], b[pos + 1], b[pos + 2], b[pos + 3]
				pos += 4
			} else {
				match c >> 6 {
					0 {
						px = index[c & 0x3f]
					}
					1 {
						px[0] += ((c >> 4) & 3) - 2
						px[1] += ((c >> 2) & 3) - 2
						px[2] += (c & 3) - 2
					}
					2 {
						c2 := b[pos]
						pos++
						vg := (c & 0x3f) - 32
						px[0] += vg - 8 + ((c2 >> 4) & 0x0f)
						px[1] += vg
						px[2] += vg - 8 + (c2 & 0x0f)
					}
					else {
						run = int(c & 0x3f)
					}
				}
			}
			h_idx := (int(px[0]) * 3 + int(px[1]) * 5 + int(px[2]) * 7 + int(px[3]) * 11) % 64
			index[h_idx] = px
		}
		out[i * 4] = px[0]
		out[i * 4 + 1] = px[1]
		out[i * 4 + 2] = px[2]
		out[i * 4 + 3] = px[3]
	}
	return Image{
		width:  w
		height: h
		data:   out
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
