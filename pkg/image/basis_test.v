module image

import os

fn basis_sample() ?[]u8 {
	path := os.join_path(@VMODROOT, 'vendor', 'basis_universal', 'webgl', 'texture_test',
		'assets', 'kodim01_mipmapped.basis')
	return os.read_bytes(path) or { return none }
}

fn test_basis_file() {
	bytes := basis_sample() or { return }
	$if volery_basis_universal ? {
		// ASTC first, as Bevy picks.
		astc := basis_buffer_to_image(bytes, CompressedImageFormats.all(), true)!
		assert astc.format == .astc_4x4_unorm_srgb && astc.mip_level_count > 1
		assert astc.data.len == astc.expected_data_size()
		bc := basis_buffer_to_image(bytes, CompressedImageFormats{ bc: true }, false)!
		assert bc.format == .bc7_rgba_unorm && bc.data.len == bc.expected_data_size()
		raw := basis_buffer_to_image(bytes, CompressedImageFormats{}, true)!
		assert raw.format == .rgba8_unorm_srgb && raw.data.len == raw.expected_data_size()
		assert raw.width == astc.width && raw.depth == 1
	} $else {
		basis_buffer_to_image(bytes, CompressedImageFormats.all(), true) or {
			assert err.msg().contains('volery_basis_universal')
			return
		}
		assert false
	}
}
