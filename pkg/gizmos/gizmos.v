// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
// Renderer-independent debug geometry. Drawing calls emit immediately.
module gizmos

import volery.pkg.camera
import volery.pkg.color
import volery.pkg.math

pub const default_group = 'default'

pub enum GizmoLineJoints {
	none
	bevel
	miter
	round
}

// Metadata for a future canonical render consumer; CPU endpoints are world-space.
pub struct GizmoConfig {
pub mut:
	enabled       bool = true
	line_width    f32  = 1
	joints        GizmoLineJoints
	depth_bias    f32
	render_layers camera.RenderLayers
}

@[heap]
pub struct GizmoConfigStore {
mut:
	groups map[string]GizmoConfig
}

// get returns the named configuration, or defaults for an unknown group.
pub fn (s &GizmoConfigStore) get(group string) GizmoConfig {
	return s.groups[group] or { GizmoConfig{} }
}

// set configures a group; call it before drawing the frame.
pub fn (mut s GizmoConfigStore) set(group string, config GizmoConfig) {
	assert config.line_width >= 0, 'gizmo line width must be nonnegative'
	s.groups[group] = config
}

pub struct GizmoSegment {
pub:
	start math.Vec3
	end   math.Vec3
	color color.Color
}

// Path boundaries preserve adjacency; independent lines never share a path.
pub struct GizmoPath {
pub:
	first  int
	count  int
	closed bool
}

pub struct GizmoGroup {
pub mut:
	segments []GizmoSegment
	paths    []GizmoPath
}

@[heap]
pub struct GizmoFrame {
pub mut:
	groups map[string]GizmoGroup
}

// clear discards frame geometry without changing the independent config store.
pub fn (mut f GizmoFrame) clear() {
	f.groups.clear()
}

// new creates a headless context; both resources must outlive it.
pub fn new(mut frame GizmoFrame, configs &GizmoConfigStore) Gizmos {
	return Gizmos{
		frame:   &frame
		configs: configs
	}
}

// with_group shares buffers while selecting an independent configuration group.
pub fn (g &Gizmos) with_group(group string) Gizmos {
	mut selected := *g
	selected.group = group
	return selected
}

// with_transform replaces rather than composes the context's local-to-world transform.
pub fn (g &Gizmos) with_transform(transform math.Affine3) Gizmos {
	mut selected := *g
	selected.transform = transform
	return selected
}

// line emits one independent segment through the context transform.
pub fn (mut g Gizmos) line(start math.Vec3, end math.Vec3, tint color.Color) {
	g.linestrip([start, end], tint, false)
}

// linestrip emits connected segments; closed strips add last -> first.
// Supply distinct vertices, not a repeated end. Fewer than two points emit nothing.
pub fn (mut g Gizmos) linestrip(points []math.Vec3, tint color.Color, closed bool) {
	if points.len < 2 {
		return
	}
	mut segments := []GizmoSegment{cap: points.len}
	for i in 1 .. points.len {
		segments << GizmoSegment{
			start: points[i - 1]
			end:   points[i]
			color: tint
		}
	}
	if closed {
		segments << GizmoSegment{
			start: points.last()
			end:   points[0]
			color: tint
		}
	}
	g.append_path(segments, closed)
}

// One transform/config rule applies to both immediate and retained geometry.
fn (mut g Gizmos) append_path(segments []GizmoSegment, closed bool) {
	if segments.len == 0 {
		return
	}
	config := g.configs.get(g.group)
	if !config.enabled {
		return
	}
	mut batch := g.frame.groups[g.group] or { GizmoGroup{} }
	first := batch.segments.len
	for segment in segments {
		batch.segments << GizmoSegment{
			start: g.transform.transform_point3(segment.start)
			end:   g.transform.transform_point3(segment.end)
			color: segment.color
		}
	}
	batch.paths << GizmoPath{first, batch.segments.len - first, closed}
	g.frame.groups[g.group] = batch
}

// ray uses direction as displacement, without normalization.
pub fn (mut g Gizmos) ray(start math.Vec3, direction math.Vec3, tint color.Color) {
	g.line(start, start + direction, tint)
}

// line_2d emits an independent segment in the local XY plane.
pub fn (mut g Gizmos) line_2d(start math.Vec2, end math.Vec2, tint color.Color) {
	g.line(xy(start), xy(end), tint)
}

// linestrip_2d emits a connected path in the local XY plane.
pub fn (mut g Gizmos) linestrip_2d(points []math.Vec2, tint color.Color, closed bool) {
	g.linestrip(points.map(xy(it)), tint, closed)
}

// ray_2d uses direction as an unnormalized local XY displacement.
pub fn (mut g Gizmos) ray_2d(start math.Vec2, direction math.Vec2, tint color.Color) {
	g.line_2d(start, start + direction, tint)
}

fn xy(p math.Vec2) math.Vec3 {
	return math.Vec3{p.x, p.y, 0}
}
