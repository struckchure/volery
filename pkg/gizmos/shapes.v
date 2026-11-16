// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module gizmos

import math as stdmath
import volery.pkg.color
import volery.pkg.math
import volery.pkg.shape

// Segment count, not vertex count. Angles are radians.
@[params]
pub struct CurveOptions {
pub:
	segments int = 32
}

// ellipse emits a closed local XY curve using the shape's half-sizes.
pub fn (mut g Gizmos) ellipse(center math.Vec3, ellipse shape.Ellipse, tint color.Color, options CurveOptions) {
	assert options.segments >= 3
	assert ellipse.half_size.x >= 0 && ellipse.half_size.y >= 0
	g.linestrip(ellipse_points(center, ellipse.half_size, 0, f32(2 * stdmath.pi),
		options.segments, true), tint, true)
}

// circle emits a closed local XY circle with the requested segment count.
pub fn (mut g Gizmos) circle(center math.Vec3, radius f32, tint color.Color, options CurveOptions) {
	g.ellipse(center, shape.Ellipse{ half_size: math.Vec2{radius, radius} }, tint, options)
}

// circle_2d emits a closed circle at local Z = 0.
pub fn (mut g Gizmos) circle_2d(center math.Vec2, radius f32, tint color.Color, options CurveOptions) {
	g.circle(xy(center), radius, tint, options)
}

// ellipse_2d emits a closed ellipse at local Z = 0.
pub fn (mut g Gizmos) ellipse_2d(center math.Vec2, ellipse shape.Ellipse, tint color.Color, options CurveOptions) {
	g.ellipse(xy(center), ellipse, tint, options)
}

// arc is open even for a full revolution; negative sweeps run clockwise.
pub fn (mut g Gizmos) arc(center math.Vec3, radius f32, start f32, sweep f32, tint color.Color, options CurveOptions) {
	assert options.segments >= 1
	assert radius >= 0
	if sweep == 0 {
		return
	}
	g.linestrip(ellipse_points(center, math.Vec2{radius, radius}, start, sweep,
		options.segments, false), tint, false)
}

// arc_2d emits an open XY arc; start and sweep are radians.
pub fn (mut g Gizmos) arc_2d(center math.Vec2, radius f32, start f32, sweep f32, tint color.Color, options CurveOptions) {
	g.arc(xy(center), radius, start, sweep, tint, options)
}

fn ellipse_points(center math.Vec3, half_size math.Vec2, start f32, sweep f32, segments int, closed bool) []math.Vec3 {
	count := if closed { segments } else { segments + 1 }
	mut points := []math.Vec3{cap: count}
	for i in 0 .. count {
		angle := start + sweep * f32(i) / f32(segments)
		points << center + math.Vec3{f32(stdmath.cos(angle)) * half_size.x, f32(stdmath.sin(angle)) * half_size.y, 0}
	}
	return points
}

// rect emits four rectangle edges in the local XY plane around center.
pub fn (mut g Gizmos) rect(center math.Vec3, rect shape.Rectangle, tint color.Color) {
	h := rect.half_size
	assert h.x >= 0 && h.y >= 0
	g.linestrip([center + math.Vec3{-h.x, -h.y, 0}, center + math.Vec3{h.x, -h.y, 0},
		center + math.Vec3{h.x, h.y, 0}, center + math.Vec3{-h.x, h.y, 0}], tint, true)
}

// rect_2d emits four rectangle edges at local Z = 0.
pub fn (mut g Gizmos) rect_2d(center math.Vec2, rect shape.Rectangle, tint color.Color) {
	g.rect(xy(center), rect, tint)
}

// rounded_rect clamps radius to the smaller half-size; segments is per quarter-circle.
pub fn (mut g Gizmos) rounded_rect(center math.Vec3, rect shape.Rectangle, radius f32, tint color.Color, options CurveOptions) {
	h := rect.half_size
	assert h.x >= 0 && h.y >= 0 && radius >= 0
	assert options.segments >= 1
	r := f32(stdmath.min(radius, stdmath.min(h.x, h.y)))
	if r == 0 {
		g.rect(center, rect, tint)
		return
	}
	corners := [math.Vec2{h.x - r, h.y - r}, math.Vec2{-h.x + r, h.y - r},
		math.Vec2{-h.x + r, -h.y + r}, math.Vec2{h.x - r, -h.y + r}]
	mut points := []math.Vec3{}
	for i, corner in corners {
		points << ellipse_points(center + xy(corner), math.Vec2{r, r},
			f32(i) * f32(stdmath.pi / 2), f32(stdmath.pi / 2), options.segments, false)
	}
	g.linestrip(points, tint, true)
}

// rounded_rect_2d emits a rounded rectangle at local Z = 0.
pub fn (mut g Gizmos) rounded_rect_2d(center math.Vec2, rect shape.Rectangle, radius f32, tint color.Color, options CurveOptions) {
	g.rounded_rect(xy(center), rect, radius, tint, options)
}

// arrow emits a shaft and four head spokes; zero-length arrows emit nothing.
// head_length is in local units.
pub fn (mut g Gizmos) arrow(start math.Vec3, end math.Vec3, head_length f32, tint color.Color) {
	assert head_length >= 0
	d := end - start
	unit := d.try_normalize() or { return }
	g.line(start, end, tint)
	if head_length == 0 {
		return
	}
	helper := if stdmath.abs(unit.y) < 0.9 { math.Vec3{0, 1, 0} } else { math.Vec3{1, 0, 0} }
	side := unit.cross(helper).normalize().mul_scalar(head_length * 0.5)
	up := unit.cross(side)
	base := end - unit.mul_scalar(head_length)
	for point in [base + side, base - side, base + up, base - up] {
		g.line(end, point, tint)
	}
}

// arrow_2d emits a shaft and two planar head spokes, or nothing at zero length.
pub fn (mut g Gizmos) arrow_2d(start math.Vec2, end math.Vec2, head_length f32, tint color.Color) {
	assert head_length >= 0
	d := end - start
	unit := d.try_normalize() or { return }
	g.line_2d(start, end, tint)
	if head_length == 0 {
		return
	}
	base := end - unit.mul_scalar(head_length)
	side := math.Vec2{-unit.y, unit.x}.mul_scalar(head_length * 0.5)
	g.line_2d(end, base + side, tint)
	g.line_2d(end, base - side, tint)
}

// sphere emits three orthogonal great circles, not a triangulated surface.
pub fn (mut g Gizmos) sphere(center math.Vec3, sphere shape.Sphere, tint color.Color, options CurveOptions) {
	assert options.segments >= 3
	assert sphere.radius >= 0
	points := ellipse_points(math.Vec3{}, math.Vec2{sphere.radius, sphere.radius}, 0,
		f32(2 * stdmath.pi), options.segments, true)
	g.linestrip(points.map(center + it), tint, true)
	g.linestrip(points.map(center + math.Vec3{it.x, 0, it.y}), tint, true)
	g.linestrip(points.map(center + math.Vec3{0, it.x, it.y}), tint, true)
}

// cuboid emits twelve edges using the shape's local half-sizes.
pub fn (mut g Gizmos) cuboid(center math.Vec3, cuboid shape.Cuboid, tint color.Color) {
	h := cuboid.half_size
	assert h.x >= 0 && h.y >= 0 && h.z >= 0
	g.aabb(shape.aabb3d(center.to_vec3a(), h.to_vec3a()), tint)
}

// aabb emits twelve local box edges; context transforms may orient or shear them.
pub fn (mut g Gizmos) aabb(bounds shape.Aabb3d, tint color.Color) {
	lo := math.Vec3{bounds.min.x, bounds.min.y, bounds.min.z}
	hi := math.Vec3{bounds.max.x, bounds.max.y, bounds.max.z}
	assert lo.x <= hi.x && lo.y <= hi.y && lo.z <= hi.z
	for z in [lo.z, hi.z] {
		g.linestrip([math.Vec3{lo.x, lo.y, z}, math.Vec3{hi.x, lo.y, z}, math.Vec3{hi.x, hi.y, z},
			math.Vec3{lo.x, hi.y, z}], tint, true)
	}
	for x in [lo.x, hi.x] {
		for y in [lo.y, hi.y] {
			g.line(math.Vec3{x, y, lo.z}, math.Vec3{x, y, hi.z}, tint)
		}
	}
}

// aabb_2d emits the four edges of explicit local XY bounds.
pub fn (mut g Gizmos) aabb_2d(bounds shape.Aabb2d, tint color.Color) {
	assert bounds.min.x <= bounds.max.x && bounds.min.y <= bounds.max.y
	g.rect_2d((bounds.min + bounds.max).mul_scalar(0.5), shape.Rectangle{
		half_size: (bounds.max - bounds.min).mul_scalar(0.5)
	}, tint)
}

// axes emits local X/Y/Z rays colored red/green/blue.
pub fn (mut g Gizmos) axes(origin math.Vec3, length f32) {
	assert length >= 0
	g.ray(origin, math.Vec3{length, 0, 0}, color.srgb(1, 0, 0))
	g.ray(origin, math.Vec3{0, length, 0}, color.srgb(0, 1, 0))
	g.ray(origin, math.Vec3{0, 0, length}, color.srgb(0, 0, 1))
}

// grid_2d emits an XY cell grid including both boundary lines.
pub fn (mut g Gizmos) grid_2d(center math.Vec2, cells math.UVec2, spacing math.Vec2, tint color.Color) {
	assert spacing.x > 0 && spacing.y > 0
	h := math.Vec2{f32(cells.x) * spacing.x * 0.5, f32(cells.y) * spacing.y * 0.5}
	for i in 0 .. int(cells.x) + 1 {
		x := center.x - h.x + f32(i) * spacing.x
		g.line_2d(math.Vec2{x, center.y - h.y}, math.Vec2{x, center.y + h.y}, tint)
	}
	for i in 0 .. int(cells.y) + 1 {
		y := center.y - h.y + f32(i) * spacing.y
		g.line_2d(math.Vec2{center.x - h.x, y}, math.Vec2{center.x + h.x, y}, tint)
	}
}

// grid_3d emits a volumetric lattice including outer boundary lines.
pub fn (mut g Gizmos) grid_3d(center math.Vec3, cells math.UVec3, spacing math.Vec3, tint color.Color) {
	assert spacing.x > 0 && spacing.y > 0 && spacing.z > 0
	h := math.Vec3{f32(cells.x) * spacing.x * 0.5, f32(cells.y) * spacing.y * 0.5, f32(cells.z) * spacing.z * 0.5}
	for x in 0 .. int(cells.x) + 1 {
		for y in 0 .. int(cells.y) + 1 {
			p := center - h + math.Vec3{f32(x) * spacing.x, f32(y) * spacing.y, 0}
			g.ray(p, math.Vec3{0, 0, h.z * 2}, tint)
		}
	}
	for x in 0 .. int(cells.x) + 1 {
		for z in 0 .. int(cells.z) + 1 {
			p := center - h + math.Vec3{f32(x) * spacing.x, 0, f32(z) * spacing.z}
			g.ray(p, math.Vec3{0, h.y * 2, 0}, tint)
		}
	}
	for y in 0 .. int(cells.y) + 1 {
		for z in 0 .. int(cells.z) + 1 {
			p := center - h + math.Vec3{0, f32(y) * spacing.y, f32(z) * spacing.z}
			g.ray(p, math.Vec3{h.x * 2, 0, 0}, tint)
		}
	}
}
