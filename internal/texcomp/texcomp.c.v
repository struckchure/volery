// volery.internal.texcomp: the texture encoders of `volery.pkg.image`'s
// `CompressedImageSaver` (Bevy's `compressed_image_saver` feature):
// bc7enc_rdo (vendor/bc7enc_rdo, MIT or public domain) for BC7 and, through
// rgbcx, BC1/BC3/BC4/BC5, and astc-encoder (vendor/astc-encoder 5.7.1,
// Apache-2.0) for ASTC. Only `image` may import this module
// (docs/modules.md). BC6H has no encoder here (decision 1).
//
// Everything is behind `-d volery_compressed_image_saver`: other builds
// link nothing and every encoder fails. The libraries are C++, built by
// `v run tools/deps.vsh --texcomp` into vendor/bin/bc7enc_rdo/<first 8>/
// and vendor/bin/astc-encoder/<first 8>/ (keep in step with `bc7enc_lib` and
// `astcenc_lib` in tools/deps.vsh).
module texcomp

$if volery_compressed_image_saver ? {
	#flag @DIR/../../vendor/bin/bc7enc_rdo/b9438627/libbc7enc.a
	#flag @DIR/../../vendor/bin/astc-encoder/0affb51a/libastcenc.a
	#flag darwin -lc++
	#flag linux -lstdc++ -lpthread
	#flag windows -lstdc++
}

fn C.volery_bc7enc_init()
fn C.volery_bc7enc_bc7(dst voidptr, rgba &u8, perceptual int, uber_level int)
fn C.volery_bc7enc_bc1(dst voidptr, rgba &u8, level int)
fn C.volery_bc7enc_bc3(dst voidptr, rgba &u8, level int)
fn C.volery_bc7enc_bc4(dst voidptr, rgba &u8)
fn C.volery_bc7enc_bc5(dst voidptr, rgba &u8)
fn C.volery_astcenc_compress(rgba &u8, width u32, height u32, block_x u32, block_y u32, srgb int, normal_map int, out &u8, out_len uint) &char

const not_built = 'texture compression needs `-d volery_compressed_image_saver` (and `v run tools/deps.vsh --texcomp`)'

// Block is a block-compressed format these encoders write.
pub enum Block {
	bc1
	bc3
	bc4
	bc5
	bc7
}

fn block_bytes(b Block) int {
	return if b in [.bc1, .bc4] { 8 } else { 16 }
}

// encode_bc encodes a `width` × `height` RGBA8 surface (rows of `width`
// pixels) as 4×4 blocks of `b`; edge blocks repeat the last row and column.
// `perceptual` weights BC7's error for sRGB colour.
pub fn encode_bc(rgba []u8, width int, height int, b Block, perceptual bool) ![]u8 {
	$if volery_compressed_image_saver ? {
		if rgba.len != width * height * 4 {
			return error('texcomp: ${rgba.len} bytes for a ${width}×${height} RGBA8 surface')
		}
		C.volery_bc7enc_init()
		bw := (width + 3) / 4
		bh := (height + 3) / 4
		size := block_bytes(b)
		mut out := []u8{len: bw * bh * size}
		mut block := []u8{len: 64}
		for by in 0 .. bh {
			for bx in 0 .. bw {
				for py in 0 .. 4 {
					y := if by * 4 + py < height { by * 4 + py } else { height - 1 }
					for px in 0 .. 4 {
						x := if bx * 4 + px < width { bx * 4 + px } else { width - 1 }
						src := (y * width + x) * 4
						dst := (py * 4 + px) * 4
						block[dst] = rgba[src]
						block[dst + 1] = rgba[src + 1]
						block[dst + 2] = rgba[src + 2]
						block[dst + 3] = rgba[src + 3]
					}
				}
				p := unsafe { &out[(by * bw + bx) * size] }
				match b {
					.bc1 { C.volery_bc7enc_bc1(p, block.data, 10) }
					.bc3 { C.volery_bc7enc_bc3(p, block.data, 10) }
					.bc4 { C.volery_bc7enc_bc4(p, block.data) }
					.bc5 { C.volery_bc7enc_bc5(p, block.data) }
					.bc7 { C.volery_bc7enc_bc7(p, block.data, if perceptual { 1 } else { 0 }, 2) }
				}
			}
		}
		return out
	} $else {
		_ = rgba
		_ = width
		_ = height
		_ = b
		_ = perceptual
		return error(not_built)
	}
}

// encode_astc encodes a `width` × `height` RGBA8 surface as ASTC
// `block_x` × `block_y` blocks (16 bytes each); `normal_map` uses
// astc-encoder's normal-map mode with the BC5-compatible swizzle, as Bevy.
pub fn encode_astc(rgba []u8, width int, height int, block_x int, block_y int, srgb bool, normal_map bool) ![]u8 {
	$if volery_compressed_image_saver ? {
		if rgba.len != width * height * 4 {
			return error('texcomp: ${rgba.len} bytes for a ${width}×${height} RGBA8 surface')
		}
		n := ((width + block_x - 1) / block_x) * ((height + block_y - 1) / block_y) * 16
		mut out := []u8{len: n}
		e := C.volery_astcenc_compress(rgba.data, u32(width), u32(height), u32(block_x),
			u32(block_y), if srgb { 1 } else { 0 }, if normal_map { 1 } else { 0 }, out.data,
			uint(n))
		if !isnil(e) {
			return error('astcenc: ${unsafe { cstring_to_vstring(e) }}')
		}
		return out
	} $else {
		_ = rgba
		_ = width
		_ = height
		_ = block_x
		_ = block_y
		_ = srgb
		_ = normal_map
		return error(not_built)
	}
}
