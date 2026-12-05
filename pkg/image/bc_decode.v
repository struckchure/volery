module image

// CPU decoding of BC1 and BC2 blocks to RGBA8, for the sRGB forms sokol
// has no format for (wgpu's `Bc1RgbaUnormSrgb` and `Bc2RgbaUnormSrgb`; not
// in Bevy, which uploads them as they are).

// surfaces lists the (width, height) of every surface of `img` in the order
// its data stores them.
fn (img &Image) surfaces() [][2]u32 {
	mut out := [][2]u32{}
	layers := int(img.array_layers())
	if img.data_order == .mip_major {
		for level in 0 .. img.mip_level_count {
			w, h, d := img.mip_size(level)
			n := if img.dimension == .d3 { int(d) } else { layers }
			for _ in 0 .. n {
				out << [w, h]!
			}
		}
	} else {
		for layer in 0 .. layers {
			_ = layer
			for level in 0 .. img.mip_level_count {
				w, h, d := img.mip_size(level)
				n := if img.dimension == .d3 { int(d) } else { 1 }
				for _ in 0 .. n {
					out << [w, h]!
				}
			}
		}
	}
	return out
}

fn rgb565(c u16) [3]int {
	r := int(c >> 11) & 31
	g := int(c >> 5) & 63
	b := int(c) & 31
	return [(r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2)]!
}

// bc1_colors returns a colour block's four colours; `four` forces the
// four-colour mode (BC2 and BC3).
fn bc1_colors(block []u8, four bool) [4][4]u8 {
	c0 := u16(block[0]) | u16(block[1]) << 8
	c1 := u16(block[2]) | u16(block[3]) << 8
	a := rgb565(c0)
	b := rgb565(c1)
	mut out := [4][4]u8{}
	out[0] = [u8(a[0]), u8(a[1]), u8(a[2]), 255]!
	out[1] = [u8(b[0]), u8(b[1]), u8(b[2]), 255]!
	if four || c0 > c1 {
		for k in 0 .. 3 {
			out[2][k] = u8((2 * a[k] + b[k]) / 3)
			out[3][k] = u8((a[k] + 2 * b[k]) / 3)
		}
		out[2][3] = 255
		out[3][3] = 255
	} else {
		for k in 0 .. 3 {
			out[2][k] = u8((a[k] + b[k]) / 2)
		}
		out[2][3] = 255
		out[3] = [u8(0), 0, 0, 0]!
	}
	return out
}

fn decode_bc_surface(data []u8, w u32, h u32, bc2 bool) []u8 {
	mut out := []u8{len: int(w * h) * 4}
	bw := int((w + 3) / 4)
	bh := int((h + 3) / 4)
	block_size := if bc2 { 16 } else { 8 }
	for by in 0 .. bh {
		for bx in 0 .. bw {
			b := data[(by * bw + bx) * block_size..(by * bw + bx + 1) * block_size]
			color := if bc2 { b[8..16] } else { b }
			colors := bc1_colors(color, bc2)
			indices := u32(color[4]) | u32(color[5]) << 8 | u32(color[6]) << 16 | u32(color[7]) << 24
			for py in 0 .. 4 {
				for px in 0 .. 4 {
					x := bx * 4 + px
					y := by * 4 + py
					if x >= int(w) || y >= int(h) {
						continue
					}
					i := py * 4 + px
					c := colors[(indices >> (2 * i)) & 3]
					o := (y * int(w) + x) * 4
					out[o] = c[0]
					out[o + 1] = c[1]
					out[o + 2] = c[2]
					out[o + 3] = if bc2 {
						// BC2: explicit 4-bit alpha, row by row.
						nibble := (b[i / 2] >> (4 * (i % 2))) & 15
						u8(nibble * 17)
					} else {
						c[3]
					}
				}
			}
		}
	}
	return out
}

// decode_bc_image decodes a BC1 or BC2 image to RGBA8 in `format`.
fn decode_bc_image(img Image, format TextureFormat) !Image {
	bc2 := img.format == .bc2_rgba_unorm
	if !bc2 && img.format != .bc1_rgba_unorm {
		return error('decode_bc_image: ${img.format} is not BC1 or BC2')
	}
	if img.data.len != img.expected_data_size() {
		return error('image data is ${img.data.len} bytes, expected ${img.expected_data_size()}')
	}
	mut out := Image{
		...img
		format: format
		data:   []u8{}
	}
	mut offset := 0
	for s in img.surfaces() {
		size := img.format.surface_size(s[0], s[1])
		out.data << decode_bc_surface(img.data[offset..offset + size], s[0], s[1], bc2)
		offset += size
	}
	return out
}
