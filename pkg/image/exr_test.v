module image

fn test_exr_round_trip() {
	$if volery_exr ? {
		mut img := Image.new(4, 2, .rgba32_float)
		for i in 0 .. 8 {
			unsafe {
				*(&f32(&img.data[i * 16])) = f32(i) * 0.25
				*(&f32(&img.data[i * 16 + 12])) = 1
			}
		}
		back := decode_exr(encode_exr(&img)!)!
		assert back.format == .rgba32_float && back.width == 4 && back.height == 2
		assert back.data == img.data
	} $else {
		decode_exr([]u8{}) or { assert err.msg().contains('volery_exr') }
	}
}
