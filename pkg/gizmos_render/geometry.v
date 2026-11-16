// Adapted from preserved Phase 6–7 gizmos_render/{gizmos_render,joints}.v.
// Homogeneous clipping precedes perspective divide; only joints are tessellated.
module gizmos_render

import math as stdmath
import volery.pkg.gizmos
import volery.pkg.math
import volery.pkg.render

struct Geometry {
mut:
	instances []f32 // start.xyz, normal.x, end.xyz, normal.y, linear RGBA
	joints    []f32 // NDC xyzw, linear RGBA
}

// Named endpoints keep optional returns off the pinned compiler's fixed-array
// C assignment boundary, and distinguish projected from homogeneous segments.
struct ClippedSegment {
	start math.Vec3
	end   math.Vec3
}

struct HomogeneousSegment {
	start math.Vec4
	end   math.Vec4
}

fn prepare_geometry(data &gizmos.GizmoAsset, config gizmos.GizmoConfig, view &render.ExtractedView) !Geometry {
	if !math.Vec2{config.line_width, config.depth_bias}.is_finite() || config.line_width < 0 {
		return error('gizmos: line width/bias must be finite and width nonnegative')
	}
	width, height := f32(view.viewport[2]), f32(view.viewport[3])
	if width <= 0 || height <= 0 {
		return error('gizmos: viewport must be nonempty')
	}
	mut next := 0
	for path in data.paths {
		if path.first != next || path.count <= 0 || path.count > data.segments.len - next {
			return error('gizmos: paths must partition segments in order')
		}
		next += path.count
	}
	if next != data.segments.len {
		return error('gizmos: paths must cover all segments')
	}
	mut geometry := Geometry{}
	if !config.enabled || config.line_width == 0 {
		return geometry
	}
	matrix := view.uniform().clip_from_world
	for segment in data.segments {
		clipped := project_segment(segment.start, segment.end, matrix,
			math.Vec2{config.line_width / width, config.line_width / height}) or { continue }
		a, b := clipped.start, clipped.end
		normal := math.Vec2{-(b.y - a.y) * height, (b.x - a.x) * width}.try_normalize() or { continue }
		tint := segment.color.to_linear()
		if !math.Vec4{tint.red, tint.green, tint.blue, tint.alpha}.is_finite() {
			continue
		}
		geometry.instances << [
			a.x,
			a.y,
			a.z + config.depth_bias,
			normal.x * config.line_width / width,
			b.x,
			b.y,
			b.z + config.depth_bias,
			normal.y * config.line_width / height,
			tint.red,
			tint.green,
			tint.blue,
			tint.alpha,
		]
	}
	if config.joints == .none {
		return geometry
	}
	for path in data.paths {
		count := if path.closed { path.count } else { path.count - 1 }
		for offset in 0 .. count {
			left := data.segments[path.first + offset]
			right := data.segments[path.first + (offset + 1) % path.count]
			if left.end != right.start {
				continue
			}
			p := matrix.mul_vec4(math.Vec4{left.end.x, left.end.y, left.end.z, 1})
			if !p.is_finite() || p.w <= 0 || p.z < 0 || p.z > p.w {
				continue
			}
			b := math.Vec3{p.x / p.w, p.y / p.w, p.z / p.w}
			in_segment := project_segment(left.start, left.end, matrix, math.Vec2{}) or { continue }
			out_segment := project_segment(right.start, right.end, matrix, math.Vec2{}) or { continue }
			a, c := in_segment.start, out_segment.end
			incoming := math.Vec2{(b.x - a.x) * width, (b.y - a.y) * height}.try_normalize() or { continue }
			outgoing := math.Vec2{(c.x - b.x) * width, (c.y - b.y) * height}.try_normalize() or { continue }
			cross := incoming.x * outgoing.y - incoming.y * outgoing.x
			if stdmath.abs(cross) < 0.00001 {
				continue
			}
			side := if cross > 0 { f32(-1) } else { f32(1) }
			n0 := math.Vec2{-incoming.y, incoming.x}.mul_scalar(side)
			n1 := math.Vec2{-outgoing.y, outgoing.x}.mul_scalar(side)
			tint := left.color.to_linear()
			rgba := [tint.red, tint.green, tint.blue, tint.alpha]!
			if !math.Vec4{rgba[0], rgba[1], rgba[2], rgba[3]}.is_finite() {
				continue
			}
			center := math.Vec3{b.x, b.y, b.z + config.depth_bias}
			p0 := center + math.Vec3{n0.x * config.line_width / width, n0.y * config.line_width / height, 0}
			p1 := center + math.Vec3{n1.x * config.line_width / width, n1.y * config.line_width / height, 0}
			if config.joints == .round {
				start_angle := stdmath.atan2(n0.y, n0.x)
				angle := stdmath.atan2(cross, incoming.dot(outgoing))
				steps := int(stdmath.ceil(stdmath.abs(angle) / (stdmath.pi / 12)))
				mut previous := p0
				for step in 1 .. steps + 1 {
					theta := start_angle + angle * f32(step) / f32(steps)
					point := center + math.Vec3{f32(stdmath.cos(theta)) * config.line_width / width, f32(stdmath.sin(theta)) * config.line_width / height, 0}
					geometry.triangle(center, previous, point, rgba)
					previous = point
				}
			} else if config.joints == .miter {
				bisector := (n0 + n1).try_normalize() or { continue }
				denom := bisector.dot(n1)
				// Four-half-width miter limit, falling back to bevel.
				if denom >= 0.25 {
					tip := center + math.Vec3{bisector.x * config.line_width / (width * denom), bisector.y * config.line_width / (height * denom), 0}
					geometry.triangle(center, p0, tip, rgba)
					geometry.triangle(center, tip, p1, rgba)
				} else {
					geometry.triangle(center, p0, p1, rgba)
				}
			} else {
				geometry.triangle(center, p0, p1, rgba)
			}
		}
	}
	return geometry
}

fn (mut g Geometry) triangle(a math.Vec3, b math.Vec3, c math.Vec3, tint [4]f32) {
	for p in [a, b, c] {
		g.joints << [p.x, p.y, p.z, f32(1), tint[0], tint[1], tint[2], tint[3]]
	}
}

fn project_segment(start math.Vec3, end math.Vec3, matrix math.Mat4, margin math.Vec2) ?ClippedSegment {
	a := matrix.mul_vec4(math.Vec4{start.x, start.y, start.z, 1})
	b := matrix.mul_vec4(math.Vec4{end.x, end.y, end.z, 1})
	clipped := clip_segment(a, b, margin)?
	first, last := clipped.start, clipped.end
	p := math.Vec3{first.x / first.w, first.y / first.w, first.z / first.w}
	q := math.Vec3{last.x / last.w, last.y / last.w, last.z / last.w}
	if !p.is_finite() || !q.is_finite() {
		return none
	}
	return ClippedSegment{p, q}
}

fn clip_segment(start math.Vec4, end math.Vec4, margin math.Vec2) ?HomogeneousSegment {
	if !start.is_finite() || !end.is_finite() {
		return none
	}
	mut a, mut b := start, end
	// Expand XY by stroke width; a thick offscreen centreline can be visible.
	planes := [math.Vec4{1, 0, 0, 1 + margin.x}, math.Vec4{-1, 0, 0, 1 + margin.x},
		math.Vec4{0, 1, 0, 1 + margin.y}, math.Vec4{0, -1, 0, 1 + margin.y}, math.Vec4{0, 0, 1, 0},
		math.Vec4{0, 0, -1, 1}]
	for plane in planes {
		ad, bd := a.dot(plane), b.dot(plane)
		if ad < 0 && bd < 0 {
			return none
		}
		if ad < 0 {
			a = a + (b - a).mul_scalar(ad / (ad - bd))
		} else if bd < 0 {
			b = a + (b - a).mul_scalar(ad / (ad - bd))
		}
	}
	if a.w <= 0 || b.w <= 0 {
		return none
	}
	return HomogeneousSegment{a, b}
}
