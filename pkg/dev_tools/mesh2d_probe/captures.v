// Numeric acceptance helpers for the named Phase 6 T2 examples.
// No renderer, screenshot baselines or executable entry points live here.
module mesh2d_probe

import math as stdmath
import os
import volery.pkg.color
import volery.pkg.image
import volery.pkg.math
import volery.pkg.pbr
import volery.pkg.render

pub const gallery_tint = [f32(0.2), 0.6, 0.9]!
pub const custom_tint = [f32(0.3), 0.8, 0.5]!
pub const tolerance = 4

// fresh_path removes only the named probe output so a failed capture cannot
// silently reuse an older PNG. Call before starting the bounded native runner.
pub fn fresh_path(path string) ! {
	os.mkdir_all(os.dir(path))!
	if os.exists(path) {
		os.rm(path)!
	}
}

// read_capture requires a complete fresh RGBA8 PNG with the authored 16:9 view.
pub fn read_capture(path string) !image.Image {
	bytes := os.read_bytes(path)!
	capture := image.decode(bytes, .png, false)!
	if capture.width < 160 || capture.height < 90
		|| capture.data.len != int(capture.width) * int(capture.height) * 4
		|| stdmath.abs(f64(capture.width) / f64(capture.height) - 16.0 / 9.0) > 0.01 {
		return error('mesh2d probe: ${path}: expected a complete 16:9 RGBA8 capture')
	}
	return capture
}

// assert_phases checks actual canonical phase membership after stable frames,
// including the absence of accidental 3D extraction for a 2D-only scene.
pub fn assert_phases(opaque_count int, mask_count int, transparent_count int) {
	ctx := render.context()
	assert ctx.views.len == 1
	assert ctx.views[0].core == .core_2d
	assert !ctx.views[0].hdr
	// Keep the exact enum-value check without requesting pinned V's missing
	// cross-module enum assertion stringifier.
	assert int(ctx.views[0].tonemapping) == int(render.Tonemapping.none)
	key := render.ViewKey(ctx.views[0].entity.to_bits())
	state := pbr.mesh_material_state()
	assert state.instances.len == 0
	assert state.instances_2d.len == opaque_count + mask_count + transparent_count
	phases := render.render_phases()
	opaque := phases.binned_phase(state.opaque_2d_id).get(key) or { panic('missing Opaque2d phase') }
	mask := phases.binned_phase(state.mask_2d_id).get(key) or { panic('missing AlphaMask2d phase') }
	transparent := phases.sorted_phase(state.transparent_2d_id).get(key) or {
		panic('missing Transparent2d phase')
	}
	assert opaque.entity_count() == opaque_count
	assert mask.entity_count() == mask_count
	assert transparent.len() == transparent_count
}

// gallery_center locates a primitive column and alpha-mode row in world space.
pub fn gallery_center(column int, row int) math.Vec2 {
	return math.Vec2{f32(column - 1) * 2.4, f32(1 - row) * 1.25}
}

// gallery_radius is an analytic normalized silhouette coordinate, independent
// of the mesh builders: rectangle max norm, circle/ellipse quadratic norm.
pub fn gallery_radius(column int, local math.Vec2) f32 {
	hx := if column == 1 { f32(0.4) } else { f32(0.7) }
	x := local.x / hx
	y := local.y / 0.4
	if column == 0 {
		return f32(stdmath.max(stdmath.abs(x), stdmath.abs(y)))
	}
	return f32(stdmath.sqrt(x * x + y * y))
}

fn codes(linear [3]f32) [3]int {
	srgb := color.linear_rgb(linear[0], linear[1], linear[2]).to_srgba()
	return [int(srgb.red * 255 + 0.5), int(srgb.green * 255 + 0.5), int(srgb.blue * 255 + 0.5)]!
}

fn assert_world_patch(capture &image.Image, point math.Vec2, linear [3]f32, label string) ! {
	// Both examples author an 8 by 4.5 orthographic view. Readback dimensions
	// may be HiDPI; world-to-pixel conversion uses the actual PNG extent.
	x := int((point.x + 4) / 8 * f32(capture.width))
	y := int((2.25 - point.y) / 4.5 * f32(capture.height))
	expected := codes(linear)
	for dy in -1 .. 2 {
		for dx in -1 .. 2 {
			p := capture.pixel_rgba8(u32(x + dx), u32(y + dy))
			for c in 0 .. 3 {
				difference := int(p[c]) - expected[c]
				if difference < -tolerance || difference > tolerance {
					return error('${label}: world(${point.x},${point.y}) channel ${c}: ${p[c]}, expected ${expected[c]} ±${tolerance}')
				}
			}
			if p[3] < 250 {
				return error('${label}: opaque composited target lost alpha')
			}
		}
	}
}

// check_gallery samples analytic interiors and exteriors of every primitive
// and alpha row. A deliberate boundary band avoids platform-specific coverage
// samples; it does not relax color tolerances or accept arbitrary silhouettes.
pub fn check_gallery(capture &image.Image) ! {
	for row in 0 .. 3 {
		for column in 0 .. 3 {
			center := gallery_center(column, row)
			mut filled := 0
			mut exterior := 0
			mut masked := 0
			for yi in -5 .. 6 {
				for xi in -9 .. 10 {
					local := math.Vec2{f32(xi) * 0.1, f32(yi) * 0.1}
					radius := gallery_radius(column, local)
					if radius >= 0.85 && radius <= 1.15 {
						continue
					}
					inside := radius < 0.85
					// The mask texture's alpha changes at UV.x = 0.5.
					// Leave a narrow band around that independent boundary.
					if row == 1 && inside && stdmath.abs(local.x) < 0.12 {
						continue
					}
					discarded := row == 1 && inside && local.x < 0
					alpha := if row == 2 { f32(0.25) } else { f32(1) }
					expected := if inside && !discarded {
						[gallery_tint[0] * alpha, gallery_tint[1] * alpha, gallery_tint[2] * alpha]!
					} else {
						[f32(0), 0, 0]!
					}
					assert_world_patch(capture, center + local, expected,
						'gallery row=${row} column=${column}')!
					if !inside {
						exterior++
					} else if discarded {
						masked++
					} else {
						filled++
					}
				}
			}
			assert filled >= 5 && exterior >= 20
			if row == 1 {
				assert masked >= 5, 'mask row must check actually discarded interior pixels'
			}
		}
	}
}

// custom_center locates one of the two keyed custom-material quads.
pub fn custom_center(column int) math.Vec2 {
	return math.Vec2{if column == 0 { f32(-1.5) } else { f32(1.5) }, 0}
}

// check_custom checks every checker-cell center against its authored UV parity.
// The plain variant must stay uniform at the same UVs; a missing UV attribute,
// ignored key or always-on/always-off CHECKERED definition cannot pass.
pub fn check_custom(capture &image.Image) ! {
	for column in 0 .. 2 {
		center := custom_center(column)
		for v in 0 .. 8 {
			for u in 0 .. 8 {
				uv := math.Vec2{(f32(u) + 0.5) / 8, (f32(v) + 0.5) / 8}
				point := center + math.Vec2{(uv.x - 0.5) * 2, (0.5 - uv.y) * 1.6}
				scale := if column == 1 && (u + v) % 2 == 0 { f32(0.25) } else { f32(1) }
				expected := [custom_tint[0] * scale, custom_tint[1] * scale, custom_tint[2] * scale]!
				assert_world_patch(capture, point, expected,
					'custom column=${column} checker(${u},${v})')!
			}
		}
		// Outside each edge and at a bounding-box corner.
		for offset in [math.Vec2{-1.15, 0}, math.Vec2{1.15, 0}, math.Vec2{0, -0.95},
			math.Vec2{0, 0.95}, math.Vec2{1.15, 0.95}] {
			assert_world_patch(capture, center + offset, [f32(0), 0, 0]!, 'custom exterior')!
		}
	}
}
