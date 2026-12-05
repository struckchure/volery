module tinyexr

import os

fn test_round_trip() {
	$if volery_exr ? {
		mut px := []f32{}
		for i in 0 .. 6 {
			px << [f32(i) * 0.5, 2.0, -1.0, 1.0]
		}
		bytes := save(px, 3, 2, false)!
		w, h, back := load(bytes)!
		assert w == 3 && h == 2
		assert back == px
		// tinyexr's own sample image.
		sample := os.join_path(@VMODROOT, 'vendor', 'tinyexr', 'asakusa.exr')
		if os.exists(sample) {
			sw, sh, data := load(os.read_bytes(sample)!)!
			assert sw > 0 && sh > 0 && data.len == sw * sh * 4
		}
		if _, _, _ := load([u8(1), 2, 3]) {
			assert false
		}
	} $else {
		load([]u8{}) or { assert err.msg().contains('volery_exr') }
	}
}
