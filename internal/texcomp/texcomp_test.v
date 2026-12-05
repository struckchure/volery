module texcomp

fn gradient(w int, h int) []u8 {
	mut px := []u8{len: w * h * 4}
	for y in 0 .. h {
		for x in 0 .. w {
			i := (y * w + x) * 4
			px[i] = u8(x * 255 / (w - 1))
			px[i + 1] = u8(y * 255 / (h - 1))
			px[i + 2] = 128
			px[i + 3] = 255
		}
	}
	return px
}

fn test_encoders() {
	px := gradient(10, 6) // partial edge blocks: 3×2 blocks
	$if volery_compressed_image_saver ? {
		assert encode_bc(px, 10, 6, .bc7, true)!.len == 6 * 16
		assert encode_bc(px, 10, 6, .bc1, true)!.len == 6 * 8
		assert encode_bc(px, 10, 6, .bc3, true)!.len == 6 * 16
		assert encode_bc(px, 10, 6, .bc4, false)!.len == 6 * 8
		assert encode_bc(px, 10, 6, .bc5, false)!.len == 6 * 16
		assert encode_astc(px, 10, 6, 4, 4, true, false)!.len == 6 * 16
		assert encode_astc(px, 10, 6, 4, 4, false, true)!.len == 6 * 16
		if _ := encode_bc(px, 9, 6, .bc7, true) {
			assert false
		}
	} $else {
		encode_bc(px, 10, 6, .bc7, true) or { assert err.msg().contains('volery_compressed_image_saver') }
	}
}
