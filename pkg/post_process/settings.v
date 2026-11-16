// Bloom's CPU component matches the previous renderer's public settings.
// Tonemapping, exposure and MSAA remain canonical render/camera components.
module post_process

import math

pub struct Bloom {
pub:
	enabled   bool
	intensity f32 = 0.15
	threshold f32 = 1
	mip_count int = 6
}

// validate requires finite, nonnegative intensity/threshold and 1..12 mips.
// Disabled settings are validated too, so enabling them cannot reveal bad data.
pub fn (b Bloom) validate() ! {
	if !math.is_finite(b.intensity) || b.intensity < 0
		|| !math.is_finite(b.threshold) || b.threshold < 0
		|| b.mip_count < 1 || b.mip_count > 12 {
		return error('post_process: invalid bloom intensity, threshold or mip count (1..12)')
	}
}

pub struct MipExtent {
pub:
	width  int
	height int
}

// bloom_mip_extents halves axes independently, clamps at one and stops at 1x1.
// This is the previous renderer's tested odd/narrow-target sizing algorithm.
pub fn bloom_mip_extents(width int, height int, count int) []MipExtent {
	if width <= 0 || height <= 0 || count <= 0 {
		return []
	}
	mut w, mut h := width, height
	mut result := []MipExtent{}
	for _ in 0 .. count {
		w = if w > 1 { w / 2 } else { 1 }
		h = if h > 1 { h / 2 } else { 1 }
		result << MipExtent{w, h}
		if w == 1 && h == 1 {
			break
		}
	}
	return result
}
