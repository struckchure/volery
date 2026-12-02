module text

import volery.pkg.asset
import volery.pkg.image

fn fira_face() &FaceData {
	mut cx := FontCx{}
	ids := cx.register_fonts(default_font_data)
	return cx.family_faces(ids[0])[0]
}

fn raster(face &FaceData, glyph u32, size f32, smoothing FontSmoothing) GlyphRaster {
	return GlyphRaster{
		face:      face
		font_size: size
		glyph:     glyph
		smoothing: smoothing
	}
}

// Ported from bevy_text font_atlas.rs (regression test for Bevy issue
// 25224): atlas sizing must count the padding. Swash renders `M` at 1479 px
// 1021 px tall; FreeType's raster differs by a pixel or so, so the test
// finds the size at which FreeType reproduces the 1021 px boundary.
fn test_new_atlas_fits_boundary_sized_glyph_with_padding() {
	face := fira_face()
	glyph := face.glyph_index(`M`)
	mut size := f32(1479)
	mut found := false
	for delta in 0 .. 40 {
		for s in [f32(1479) + f32(delta) * 0.5, f32(1479) - f32(delta) * 0.5] {
			img := get_outlined_glyph_texture(raster(face, glyph, s, .anti_aliased))!.image
			biggest := if img.width > img.height { img.width } else { img.height }
			if biggest == 1021 {
				size = s
				found = true
				break
			}
		}
		if found {
			break
		}
	}
	assert found, 'test font no longer reproduces the atlas boundary'
	mut textures := asset.Assets.new[image.Image]()
	mut set := FontAtlasSet{}
	info := set.add_glyph_to_atlas(mut textures, raster(face, glyph, size, .anti_aliased))!
	atlases := set.get(raster(face, glyph, size, .anti_aliased).key())?
	assert atlases.len == 1
	assert atlases[0].texture_atlas.size == [u32(2048), 2048]!
	assert info.rect.size().y == 1021 || info.rect.size().x == 1021
}

fn test_glyphs_share_pages_and_masks_are_white() {
	face := fira_face()
	mut textures := asset.Assets.new[image.Image]()
	mut set := FontAtlasSet{}
	h := set.glyph_info(mut textures, raster(face, face.glyph_index(`H`), 20, .anti_aliased))!
	i := set.glyph_info(mut textures, raster(face, face.glyph_index(`i`), 20, .anti_aliased))!
	again := set.glyph_info(mut textures, raster(face, face.glyph_index(`H`), 20, .anti_aliased))!
	assert h.texture == i.texture
	assert again.rect == h.rect
	assert h.is_alpha_mask
	assert h.rect.min.x == 2 && h.rect.min.y == 2
	// Offset is (left, -top): H sits above the baseline.
	assert h.offset.y < 0
	img := textures.get(h.texture)?
	assert img.width == 512 && img.height == 512
	assert img.format == .rgba8_unorm_srgb
	assert img.sampler.descriptor.mag_filter == .linear
	mut saw_alpha := false
	for y in u32(h.rect.min.y) .. u32(h.rect.max.y) {
		for x in u32(h.rect.min.x) .. u32(h.rect.max.x) {
			p := img.pixel_rgba8(x, y)
			assert p[0] == 255 && p[1] == 255 && p[2] == 255
			if p[3] > 0 {
				saw_alpha = true
			}
		}
	}
	assert saw_alpha
	// Another size is another chain.
	set.glyph_info(mut textures, raster(face, face.glyph_index(`H`), 21, .anti_aliased))!
	assert set.len() == 2
	assert set.has_glyph(face.glyph_index(`H`), raster(face, 0, 20, .anti_aliased).key())
	assert !set.has_glyph(face.glyph_index(`x`), raster(face, 0, 20, .anti_aliased).key())
	assert set.total_bytes(&textures) == 2 * 512 * 512 * 4
}

fn test_no_smoothing_thresholds_alpha_and_samples_nearest() {
	face := fira_face()
	mut textures := asset.Assets.new[image.Image]()
	mut set := FontAtlasSet{}
	info := set.glyph_info(mut textures, raster(face, face.glyph_index(`a`), 13, .none))!
	img := textures.get(info.texture)?
	assert img.sampler.descriptor.mag_filter == .nearest
	for y in u32(info.rect.min.y) .. u32(info.rect.max.y) {
		for x in u32(info.rect.min.x) .. u32(info.rect.max.x) {
			a := img.pixel_rgba8(x, y)[3]
			assert a == 0 || a == 255
		}
	}
	key_aa := raster(face, 0, 13, .anti_aliased).key()
	key_none := raster(face, 0, 13, .none).key()
	_, lo_aa := key_aa.packed()
	_, lo_none := key_none.packed()
	assert lo_aa != lo_none
}
