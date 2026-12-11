module post_process

import math
import volery.pkg.math as vmath

fn close(a f32, b f32) bool {
	return math.abs(a - b) < 1e-5
}

fn test_bloom_defaults_are_bevys_natural_preset() {
	b := Bloom{}
	assert !b.enabled
	assert b.intensity == f32(0.15)
	assert b.low_frequency_boost == f32(0.7)
	assert b.low_frequency_boost_curvature == f32(0.95)
	assert b.high_pass_frequency == 1
	assert b.prefilter == BloomPrefilter{}
	assert b.composite_mode == .energy_conserving
	assert b.max_mip_dimension == 512
	assert b.scale.x == 1 && b.scale.y == 1
	b.validate() or { panic(err) }
	assert Bloom.natural() == Bloom{
		enabled: true
	}
}

fn test_bloom_presets_match_bevy() {
	a := Bloom.anamorphic()
	assert a.enabled && a.max_mip_dimension == 1024 && a.scale.x == 4 && a.scale.y == 1
	assert a.intensity == f32(0.15) && a.composite_mode == .energy_conserving
	o := Bloom.old_school()
	assert o.enabled && o.intensity == f32(0.05) && o.composite_mode == .additive
	assert o.prefilter.threshold == f32(0.6) && o.prefilter.threshold_softness == f32(0.2)
	assert o.low_frequency_boost == f32(0.7) && o.low_frequency_boost_curvature == f32(0.95)
	s := Bloom.screen_blur()
	assert s.enabled && s.intensity == 1 && s.low_frequency_boost == 0
	assert s.low_frequency_boost_curvature == 0 && close(s.high_pass_frequency, f32(1) / 3)
	assert s.composite_mode == .energy_conserving && s.prefilter.threshold == 0
	for preset in [Bloom.natural(), a, o, s] {
		preset.validate() or { panic(err) }
	}
}

fn test_bloom_mip_extents_follow_bevys_texture_sizing() {
	// 1280x720 at 512: eight images from 910x512, each half the one before.
	e := bloom_mip_extents(1280, 720, 512)
	assert e.len == 8
	assert e[0] == MipExtent{910, 512}
	assert e[1] == MipExtent{455, 256}
	assert e[7] == MipExtent{7, 4}
	// A small view is scaled up to the mip dimension, as in Bevy.
	assert bloom_mip_extents(100, 50, 512)[0] == MipExtent{1024, 512}
	// Narrow targets stop at one pixel on the short axis.
	n := bloom_mip_extents(1, 512, 512)
	assert n.len == 8 && n[0] == MipExtent{1, 512} && n[7] == MipExtent{1, 4}
	assert bloom_mip_extents(640, 480, 1024).len == 9
	// max(ilog2, 2) - 1 images
	assert bloom_mip_extents(8, 8, 1).len == 1
	assert bloom_mip_extents(8, 8, 4).len == 1
	assert bloom_mip_extents(8, 8, 8) == [MipExtent{8, 8}, MipExtent{4, 4}]
	assert bloom_mip_extents(0, 2, 512).len == 0
	assert bloom_mip_extents(2, 0, 512).len == 0
	assert bloom_mip_extents(2, 2, 0).len == 0
}

fn test_bloom_prefilter_precomputations() {
	assert BloomPrefilter{}.threshold_precomputations()[0] == 0
	t := BloomPrefilter{
		threshold:          0.6
		threshold_softness: 0.2
	}.threshold_precomputations()
	assert close(t[0], 0.6) && close(t[1], 0.48) && close(t[2], 0.24)
	assert math.abs(t[3] - 0.25 / 0.12001) < 1e-3
	// softness is clamped to 0..1
	c := BloomPrefilter{
		threshold:          1
		threshold_softness: 5
	}.threshold_precomputations()
	assert close(c[1], 0) && close(c[2], 2)
}

fn test_bloom_blend_factor_matches_bevys_curve() {
	// Natural: energy conserving. The sharpest image gets the base
	// intensity, the blurriest intensity + boost * (1 - intensity).
	n := Bloom.natural()
	assert close(n.blend_factor(0, 7), 0.15)
	assert close(n.blend_factor(7, 7), 0.15 + 0.7 * 0.85)
	mid := f32(0.15 + (1 - math.pow(1 - 3.0 / 7.0, 20)) * 0.7 * 0.85)
	assert close(n.blend_factor(3, 7), mid)
	// Additive: the boost is not scaled by 1 - intensity.
	o := Bloom.old_school()
	assert close(o.blend_factor(7, 7), 0.05 + 0.7)
	assert close(o.blend_factor(0, 7), 0.05)
	// Screen blur: frequencies past twice the high-pass frequency are cut.
	s := Bloom.screen_blur()
	assert close(s.blend_factor(0, 6), 1)
	assert close(s.blend_factor(2, 6), 1)
	assert close(s.blend_factor(3, 6), 0.5)
	assert close(s.blend_factor(4, 6), 0)
	assert close(s.blend_factor(6, 6), 0)
	// A curvature of 1 puts every image below the sharpest at the boost.
	full := Bloom{
		low_frequency_boost_curvature: 1
	}
	assert close(full.blend_factor(1, 7), 0.15 + 0.7 * 0.85)
	// One image only does not divide by zero.
	assert close(n.blend_factor(0, 0), 0.15)
}

fn test_bloom_rejects_invalid_parameters() {
	for b in [Bloom{ intensity: -1 }, Bloom{ low_frequency_boost: -1 },
		Bloom{ low_frequency_boost_curvature: 1.5 }, Bloom{ high_pass_frequency: 0 },
		Bloom{ prefilter: BloomPrefilter{ threshold: -1 } }, Bloom{ max_mip_dimension: 0 },
		Bloom{ max_mip_dimension: 10000 }, Bloom{ intensity: f32(math.inf(1)) },
		Bloom{ prefilter: BloomPrefilter{ threshold: f32(math.nan()) } },
		Bloom{ scale: vmath.Vec2{-1, 1} }] {
		if _ := b.validate() {
			assert false, 'invalid bloom settings accepted'
		}
	}
}
