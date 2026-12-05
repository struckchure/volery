module image

import volery.pkg.asset
import volery.pkg.reflect

fn checker(w u32, h u32, f TextureFormat) Image {
	mut img := Image.new(w, h, f)
	bpp := f.block_copy_size()
	for y in 0 .. int(h) {
		for x in 0 .. int(w) {
			on := ((x / 4) + (y / 4)) % 2 == 0
			for k in 0 .. bpp {
				img.data[(y * int(w) + x) * bpp + k] = if on { u8(230) } else { u8(30) }
			}
			if bpp == 4 {
				img.data[(y * int(w) + x) * 4 + 3] = 255
			}
		}
	}
	return img
}

fn test_mipmaps_and_formats() {
	assert mip_count(64, 16) == 7 && mip_count(1, 1) == 1
	img := checker(16, 8, .rgba8_unorm_srgb)
	s := surface_of(&img, 0)!
	half := downsample(&s, .lanczos3)
	assert half.width == 8 && half.height == 4
	// A checker of 4-pixel squares averages to the mean at 1/4 size.
	quarter := downsample(&half, .triangle)
	q := downsample(&quarter, .triangle)
	mean := (srgb_decode(230.0 / 255) + srgb_decode(30.0 / 255)) / 2
	assert q.px[0] > mean - 0.05 && q.px[0] < mean + 0.05
	assert f32_to_half(1.5) == 0x3e00 && half_to_f32(0x3e00) == 1.5
	f, e := choose_output(.rgba8_unorm_srgb, false, false)
	assert f == .bc7_rgba_unorm_srgb && e == .bc7
	nf, ne := choose_output(.rgba8_unorm, true, true)
	assert nf == .astc_4x4_unorm && ne == .astc
	hf, he := choose_output(.rgba16_float, false, false)
	assert hf == .rgba16_float && he == .none // BC6H is the gap
}

fn test_uncompressed_hdr_with_mips_round_trips_through_ktx2() {
	mut img := Image.new(8, 4, .rgba32_float)
	for i := 0; i < img.data.len; i += 4 {
		img.data[i + 2] = 0x80
		img.data[i + 3] = 0x3f // 1.0
	}
	out := compress_image(&img, &CompressedImageSaverSettings{}, false)!
	assert out.format == .rgba32_float && out.mip_level_count == 4
	bytes := encode_ktx2(&out, 0, true)!
	back := ktx2_buffer_to_image(bytes, CompressedImageFormats.all(), false)!
	assert back.format == .rgba32_float && back.mip_level_count == 4
	assert back.data == out.mip_major_data()!
}

fn test_saver_settings_ron() {
	mut s := CompressedImageSaverSettings{}
	s.from_ron(reflect.parse_ron('(is_normal_map: true, output_alpha_mode: Opaque)')!)!
	assert s.is_normal_map && s.output_alpha_mode == .opaque && s.generate_mipmaps
	assert s.to_ron().to_ron_with('    ').contains('input_alpha_mode: Straight')
	normal := checker(8, 8, .rgba8_unorm_srgb)
	CompressedImageSaver{}.save(&normal, &s, asset.AssetPath.parse('n.png')) or {
		assert err.msg().contains('normal map')
		return
	}
	assert false
}

fn test_bc7_and_astc() {
	img := checker(16, 16, .rgba8_unorm_srgb)
	$if volery_compressed_image_saver ? {
		bc := compress_image(&img, &CompressedImageSaverSettings{}, false)!
		assert bc.format == .bc7_rgba_unorm_srgb && bc.mip_level_count == 5
		assert bc.data.len == bc.expected_data_size()
		back := ktx2_buffer_to_image(encode_ktx2(&bc, 0, true)!, CompressedImageFormats.all(),
			true)!
		assert back.format == .bc7_rgba_unorm_srgb && back.data == bc.mip_major_data()!
		astc := compress_image(&img, &CompressedImageSaverSettings{}, true)!
		assert astc.format == .astc_4x4_unorm_srgb && astc.data.len == astc.expected_data_size()
		red := checker(8, 8, .r8_unorm)
		r := compress_image(&red, &CompressedImageSaverSettings{}, false)!
		assert r.format == .bc4_r_unorm && r.data.len == r.expected_data_size()
	} $else {
		compress_image(&img, &CompressedImageSaverSettings{}, false) or {
			assert err.msg().contains('volery_compressed_image_saver')
			return
		}
		assert false
	}
}
