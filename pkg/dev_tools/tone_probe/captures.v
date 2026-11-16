module tone_probe

import math
import os
import volery.pkg.image

// read_capture decodes a newly written native PNG and rejects malformed output.
pub fn read_capture(path string) !image.Image {
	bytes := os.read_bytes(path)!
	capture := image.decode(bytes, .png, false)!
	if capture.width < 32 || capture.height < 32
		|| capture.data.len != int(capture.width) * int(capture.height) * 4 {
		return error('tone probe: ${path}: expected complete RGBA8 PNG of at least 32x32')
	}
	return capture
}

// accept_patch compares every center-patch channel with the independent CPU
// reference at the frozen probe's three-code tolerance, including opaque alpha.
pub fn accept_patch(capture &image.Image, expected [3]f32, label string) ! {
	cx, cy := capture.width / 2, capture.height / 2
	for dy in -3 .. 4 {
		for dx in -3 .. 4 {
			pixel := capture.pixel_rgba8(u32(int(cx) + dx), u32(int(cy) + dy))
			for c in 0 .. 3 {
				if math.abs(f32(pixel[c]) - expected[c]) > code_tolerance {
					return error('${label}: center RGB channel ${c}: ${pixel[c]}, expected ${expected[c]:.3f} ±${code_tolerance}')
				}
			}
			if pixel[3] < 250 {
				return error('${label}: opaque HDR patch lost alpha')
			}
		}
	}
}

// accept_bloom requires additive brightening, not merely successful allocation
// or an enabled plugin. Every source-patch channel must remain nondarkened.
pub fn accept_bloom(baseline &image.Image, bloom &image.Image, label string) ! {
	same_extent(baseline, bloom)!
	mut brightened := false
	cx, cy := baseline.width / 2, baseline.height / 2
	for dy in -3 .. 4 {
		for dx in -3 .. 4 {
			x, y := u32(int(cx) + dx), u32(int(cy) + dy)
			before := baseline.pixel_rgba8(x, y)
			after := bloom.pixel_rgba8(x, y)
			for c in 0 .. 3 {
				if int(after[c]) + code_tolerance < int(before[c]) {
					return error('${label}: bloom darkened source channel ${c}: ${before[c]} -> ${after[c]}')
				}
				if int(after[c]) > int(before[c]) + code_tolerance {
					brightened = true
				}
			}
		}
	}
	if !brightened {
		return error('${label}: enabled bloom did not positively brighten the HDR source')
	}
}

fn peak(pixel [4]u8) int {
	return int(math.max(pixel[0], math.max(pixel[1], pixel[2])))
}

// accept_fxaa compares identical scenes with FXAA off/on. It requires at least
// eight changed intermediate edge pixels near a measured baseline contrast,
// so a no-op pass, plugin-only check or unrelated interior change cannot pass.
pub fn accept_fxaa(baseline &image.Image, filtered &image.Image, label string) ! {
	same_extent(baseline, filtered)!
	foreground := peak(baseline.pixel_rgba8(baseline.width / 2, baseline.height / 2))
	mut changed_edges := 0
	for y in 2 .. int(baseline.height) - 2 {
		for x in 2 .. int(baseline.width) - 2 {
			before := baseline.pixel_rgba8(u32(x), u32(y))
			after := filtered.pixel_rgba8(u32(x), u32(y))
			mut changed := false
			for c in 0 .. 3 {
				if math.abs(int(after[c]) - int(before[c])) > code_tolerance {
					changed = true
				}
			}
			if !changed || peak(after) <= 3 || peak(after) >= foreground - 3 {
				continue
			}
			mut low := 255
			mut high := 0
			for dy in -1 .. 2 {
				for dx in -1 .. 2 {
					value := peak(baseline.pixel_rgba8(u32(x + dx), u32(y + dy)))
					low = if value < low { value } else { low }
					high = if value > high { value } else { high }
				}
			}
			if high - low >= 20 {
				changed_edges++
			}
		}
	}
	if changed_edges < 8 {
		return error('${label}: FXAA changed only ${changed_edges} intermediate edge pixels; need at least 8')
	}
}

fn same_extent(a &image.Image, b &image.Image) ! {
	if a.width != b.width || a.height != b.height {
		return error('tone probe: captures have different extents')
	}
}
