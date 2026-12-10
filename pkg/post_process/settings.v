// Bloom's settings are Bevy 0.20's (`bevy_post_process::bloom::settings`):
// a parametric blend over a pyramid of blurred images. Tonemapping, exposure
// and MSAA remain canonical render/camera components.
module post_process

import math as stdmath
import volery.pkg.math

// BloomCompositeMode says whether the blurred images are blended between
// each other and the scene (energy conserving) or added to them. Use
// `additive` when the prefilter is set, `energy_conserving` otherwise.
pub enum BloomCompositeMode {
	energy_conserving
	additive
}

// BloomPrefilter is a threshold filter on the scene before it is blurred,
// for the 1990s-2000s game look. It makes the image physically inaccurate
// and should be used with `BloomCompositeMode.additive`.
pub struct BloomPrefilter {
pub:
	// threshold is the baseline of the quadratic threshold curve: colours
	// under the curve add nothing to the effect.
	threshold f32
	// threshold_softness blends between the thresholded and the plain colour:
	// 0 is an abrupt threshold, 1 fully soft. Clamped to 0..1.
	threshold_softness f32
}

// bloom_default_max_mip_dimension is Bevy's `DEFAULT_MAX_MIP_DIMENSION`.
pub const bloom_default_max_mip_dimension = u32(512)

// Bloom applies bloom to an HDR 2D or 3D camera. The defaults are Bevy's
// `Bloom::NATURAL`; unlike Bevy's component it acts only when `enabled` is
// set (the presets set it).
pub struct Bloom {
pub:
	enabled bool
	// intensity is the baseline of how much the image is scattered. Energy
	// conserving: how likely light is to scatter, 0..1. Additive: how much
	// scattered light is added.
	intensity f32 = 0.15
	// low_frequency_boost says how much more likely light is to scatter
	// completely sideways (the low-frequency images), like a low shelf boost.
	low_frequency_boost f32 = 0.7
	// low_frequency_boost_curvature bends the blend curve so that the
	// frequencies next to the lowest contribute more: 0 is a linear blend
	// between base and boosted intensity, 1 puts every frequency below the
	// highest at the boosted level.
	low_frequency_boost_curvature f32 = 0.95
	// high_pass_frequency tightens the scattering: 1 is a maximum scattering
	// angle of 90 degrees, 0 no scattering.
	high_pass_frequency f32 = 1
	prefilter           BloomPrefilter
	composite_mode      BloomCompositeMode
	// max_mip_dimension is the height of the largest blurred image; the
	// number of images follows from it. Change it only against artifacts.
	max_mip_dimension u32 = bloom_default_max_mip_dimension
	// scale stretches the bloom on each axis; a large x gives an anamorphic
	// look (raise `max_mip_dimension` with it).
	scale math.Vec2 = math.Vec2{1, 1}
}

// Bloom.natural is Bevy's `Bloom::NATURAL`, the default look: energy
// conserving, no threshold.
pub fn Bloom.natural() Bloom {
	return Bloom{
		enabled: true
	}
}

// Bloom.anamorphic is Bevy's `Bloom::ANAMORPHIC`: stretched horizontally.
// The larger scale needs larger images to keep artifacts down.
pub fn Bloom.anamorphic() Bloom {
	return Bloom{
		enabled:           true
		max_mip_dimension: bloom_default_max_mip_dimension * 2
		scale:             math.Vec2{4, 1}
	}
}

// Bloom.old_school is Bevy's `Bloom::OLD_SCHOOL`: thresholded and additive,
// as older games did bloom.
pub fn Bloom.old_school() Bloom {
	return Bloom{
		enabled:        true
		intensity:      0.05
		prefilter:      BloomPrefilter{
			threshold:          0.6
			threshold_softness: 0.2
		}
		composite_mode: .additive
	}
}

// Bloom.screen_blur is Bevy's `Bloom::SCREEN_BLUR`: a very strong bloom that
// blurs the whole screen.
pub fn Bloom.screen_blur() Bloom {
	return Bloom{
		enabled:                       true
		intensity:                     1
		low_frequency_boost:           0
		low_frequency_boost_curvature: 0
		high_pass_frequency:           f32(1) / 3
	}
}

// validate requires finite settings, nonnegative intensity, boost, threshold
// and scale, a curvature of 0..1, a positive high-pass frequency and a
// largest image of 1..8192 pixels. Disabled settings are validated too, so
// enabling them cannot reveal bad data.
pub fn (b Bloom) validate() ! {
	for v in [b.intensity, b.low_frequency_boost, b.prefilter.threshold,
		b.prefilter.threshold_softness, b.scale.x, b.scale.y] {
		if !stdmath.is_finite(v) || v < 0 {
			return error('post_process: bloom intensity, low-frequency boost, threshold and scale must be finite and not negative')
		}
	}
	c := b.low_frequency_boost_curvature
	if !stdmath.is_finite(c) || c < 0 || c > 1 {
		return error('post_process: bloom low-frequency boost curvature must be 0..1')
	}
	if !stdmath.is_finite(b.high_pass_frequency) || b.high_pass_frequency <= 0 {
		return error('post_process: bloom high-pass frequency must be finite and positive')
	}
	if b.max_mip_dimension < 1 || b.max_mip_dimension > 8192 {
		return error('post_process: bloom max mip dimension must be 1..8192')
	}
}

// threshold_precomputations packs the prefilter for the shader as Bevy's
// `BloomUniforms::threshold_precomputations`: threshold, threshold - knee,
// 2 knee, 0.25 / (knee + 0.00001).
pub fn (p BloomPrefilter) threshold_precomputations() [4]f32 {
	knee := p.threshold * math.saturate(p.threshold_softness)
	return [p.threshold, p.threshold - knee, 2 * knee, 0.25 / (knee + f32(0.00001))]!
}

// blend_factor is the blend of blurred image `mip` into the next sharper one
// (Bevy's `compute_blend_factor`). `mip` 0 is the sharpest blurred image,
// blended into the scene itself; `max_mip` the blurriest.
pub fn (b Bloom) blend_factor(mip f32, max_mip f32) f32 {
	// One image only: it is both the sharpest and the blurriest.
	t := if max_mip > 0 { mip / max_mip } else { f32(0) }
	mut lf_boost := (1 - stdmath.powf(1 - t, 1 / (1 - b.low_frequency_boost_curvature))) * b.low_frequency_boost
	high_pass_lq := 1 - math.saturate((t - b.high_pass_frequency) / b.high_pass_frequency)
	if b.composite_mode == .energy_conserving {
		lf_boost *= 1 - b.intensity
	}
	return (b.intensity + lf_boost) * high_pass_lq
}

pub struct MipExtent {
pub:
	width  int
	height int
}

// bloom_mip_extents sizes the blurred images as Bevy's `prepare_bloom_textures`
// does: the largest is the view scaled to a height of `max_mip_dimension`,
// each next one half of it (never under one pixel), and there are
// `max(ilog2(max_mip_dimension), 2) - 1` of them.
pub fn bloom_mip_extents(width int, height int, max_mip_dimension u32) []MipExtent {
	if width <= 0 || height <= 0 || max_mip_dimension == 0 {
		return []
	}
	mut log2 := 0
	for (max_mip_dimension >> u32(log2 + 1)) > 0 {
		log2++
	}
	count := if log2 > 2 { log2 - 1 } else { 1 }
	ratio := f32(max_mip_dimension) / f32(height)
	w0 := int(stdmath.round(f32(width) * ratio))
	h0 := int(stdmath.round(f32(height) * ratio))
	mut result := []MipExtent{cap: count}
	for i in 0 .. count {
		w := if w0 >> i > 1 { w0 >> i } else { 1 }
		h := if h0 >> i > 1 { h0 >> i } else { 1 }
		result << MipExtent{w, h}
	}
	return result
}
