module basisu

import os

fn test_basis_file() {
	$if volery_basis_universal ? {
		path := os.join_path(@VMODROOT, 'vendor', 'basis_universal', 'webgl', 'texture_test',
			'assets', 'kodim01_mipmapped.basis')
		if !os.exists(path) {
			return
		}
		mut f := open(os.read_bytes(path)!)!
		defer {
			f.close()
		}
		assert f.images.len >= 1
		info := f.images[0]
		assert info.width > 0 && info.levels > 1
		for t in [Target.bc7_rgba, .astc_4x4, .rgba32] {
			assert f.can_transcode(t)
			data := f.transcode_level(0, 1, t)!
			w := info.width >> 1
			h := info.height >> 1
			if t == .rgba32 {
				assert data.len == int(w * h * 4)
			} else {
				assert data.len == int(((w + 3) / 4) * ((h + 3) / 4) * 16)
			}
		}
		if _ := open([u8(1), 2, 3]) {
			assert false
		}
	} $else {
		open([]u8{}) or { assert err.msg().contains('volery_basis_universal') }
	}
}
