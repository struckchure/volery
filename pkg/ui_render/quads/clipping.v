module quads

import volery.pkg.math
import volery.pkg.ui

// CPU clipping of UI quads, ported from Bevy 0.20 `bevy_ui_render/src/clipping.rs`:
// Sutherland–Hodgman clipping of a convex polygon against each clip rect, in that
// rect's local space, so rotated clips and rotated nodes clip exactly.

// ClipVertex is a polygon vertex with its interpolated attributes: `uv` (texture
// coordinates) and `point` (node-local position).
pub struct ClipVertex {
pub mut:
	pos   math.Vec2
	uv    math.Vec2
	point math.Vec2
}

@[inline]
fn lerp_vertex(a ClipVertex, b ClipVertex, t f32) ClipVertex {
	return ClipVertex{
		pos:   a.pos + (b.pos - a.pos) * math.vec2(t, t)
		uv:    a.uv + (b.uv - a.uv) * math.vec2(t, t)
		point: a.point + (b.point - a.point) * math.vec2(t, t)
	}
}

// clip_polygon clips a convex polygon (world positions) by `clip`; it returns an
// empty list when nothing is visible.
pub fn clip_polygon(clip ?ui.CalculatedClip, vertices []ClipVertex) []ClipVertex {
	if vertices.len < 3 {
		return []
	}
	c := clip or { return vertices.clone() }
	if c.fully_clipped {
		return []
	}
	mut visible := vertices.clone()
	for region in c.rects {
		if visible.len < 3 {
			break
		}
		edges := [
			ClipEdge{-region.rect.min.x, math.vec2(1, 0)},
			ClipEdge{region.rect.max.x, math.vec2(-1, 0)},
			ClipEdge{region.rect.max.y, math.vec2(0, -1)},
			ClipEdge{-region.rect.min.y, math.vec2(0, 1)},
		]
		for e in edges {
			if is_finite(e.edge) {
				visible = edge_clip(visible, region.world_to_clip_local, e.edge, e.normal)
			}
		}
	}
	if visible.len < 3 {
		return []
	}
	return visible
}

struct ClipEdge {
	edge   f32
	normal math.Vec2
}

@[inline]
fn is_finite(v f32) bool {
	return v == v && v < f32(3.40282347e+38) && v > -f32(3.40282347e+38)
}

fn edge_clip(input []ClipVertex, world_to_clip math.Affine2, edge f32, normal math.Vec2) []ClipVertex {
	mut output := []ClipVertex{cap: input.len + 2}
	if input.len == 0 {
		return output
	}
	mut previous := input.last()
	mut previous_distance := world_to_clip.transform_point2(previous.pos).dot(normal) + edge
	mut is_previous_visible := previous_distance >= 0
	for vertex in input {
		distance := world_to_clip.transform_point2(vertex.pos).dot(normal) + edge
		is_visible := distance >= 0
		if is_visible != is_previous_visible {
			t := previous_distance / (previous_distance - distance)
			output << lerp_vertex(previous, vertex, t)
		}
		if is_visible {
			output << vertex
		}
		previous = vertex
		previous_distance = distance
		is_previous_visible = is_visible
	}
	return output
}
