module light

import math as stdmath
import volery.pkg.camera
import volery.pkg.math

// max_uniform_buffer_point_lights is Bevy's GLES uniform-list limit, shared
// by point and spot lights. Directional/ambient lights are not clustered.
pub const max_uniform_buffer_point_lights = 256

// ClusterDimensions defaults to the Phase 7 grid. Flattening is x + X*(y+Y*z),
// with x left-to-right, y bottom-to-top, z near-to-far in camera view space.
pub struct ClusterDimensions {
pub:
	x int = 16
	y int = 9
	z int = 24
}

// ClusterBounds encloses one view-space frustum cell. f64 intermediates and
// bounds avoid f32 overflow/underflow for otherwise finite camera/light data.
pub struct ClusterBounds {
pub:
	min math.DVec3
	max math.DVec3
}

// ClusterGrid is built from an already updated camera projection. Perspective
// depth slices are logarithmic; orthographic slices are linear. Bounds are
// conservative AABBs, not exact frustum-cell intersections: false positives
// near slanted cell edges are expected, but intersecting lights are not lost.
pub struct ClusterGrid {
pub:
	dimensions ClusterDimensions
	cells      []ClusterBounds
}

// cluster_grid builds a finite CPU grid; no GPU buffers or shader layouts.
// Custom projections are explicitly unsupported; an oblique near plane is
// ignored. Orthographic
// depths may include zero/negative values (behind the eye).
pub fn cluster_grid(projection camera.Projection, dimensions ClusterDimensions) !ClusterGrid {
	validate_dimensions(dimensions)!
	mut near := f64(0)
	mut far := f64(0)
	mut left := f64(0)
	mut right := f64(0)
	mut bottom := f64(0)
	mut top := f64(0)
	perspective := projection.kind == .perspective
	match projection.kind {
		.perspective {
			p := projection.perspective
			if !finite(p.near) || !finite(p.far) || p.near <= 0 || p.far <= p.near
				|| !finite(p.fov) || p.fov <= 0 || f64(p.fov) >= stdmath.pi
				|| !finite(p.aspect_ratio) || p.aspect_ratio <= 0 {
				return error('light: invalid finite perspective cluster volume')
			}
			// An oblique near plane (`near_clip_plane`, a mirror camera's)
			// only clips more of the frustum, and it leaves the x and y rows
			// of the projection alone, so the grid ignores it as Bevy's
			// clustering does.
			if !p.near_clip_plane.is_finite() {
				return error('light: invalid perspective near clip plane')
			}
			near, far = f64(p.near), f64(p.far)
			top = stdmath.tan(f64(p.fov) / 2)
			bottom = -top
			right = top * f64(p.aspect_ratio)
			left = -right
		}
		.orthographic {
			p := projection.orthographic
			if !finite(p.near) || !finite(p.far) || p.far <= p.near
				|| !p.area.min.is_finite() || !p.area.max.is_finite()
				|| p.area.min.x >= p.area.max.x || p.area.min.y >= p.area.max.y {
				return error('light: invalid finite orthographic cluster volume')
			}
			near, far = f64(p.near), f64(p.far)
			left, right = f64(p.area.min.x), f64(p.area.max.x)
			bottom, top = f64(p.area.min.y), f64(p.area.max.y)
		}
		.custom {
			return error('light: custom cluster projections are unsupported')
		}
	}
	// Compute each shared boundary once; adjacent cells use identical values.
	mut depths := []f64{len: dimensions.z + 1}
	depths[0], depths[dimensions.z] = near, far
	for z in 1 .. dimensions.z {
		t := f64(z) / f64(dimensions.z)
		depths[z] = if perspective {
			near * stdmath.pow(far / near, t)
		} else {
			near + (far - near) * t
		}
	}
	mut cells := []ClusterBounds{cap: dimensions.x * dimensions.y * dimensions.z}
	for z in 0 .. dimensions.z {
		zn, zf := depths[z], depths[z + 1]
		for y in 0 .. dimensions.y {
			y0 := bottom + (top - bottom) * f64(y) / f64(dimensions.y)
			y1 := bottom + (top - bottom) * f64(y + 1) / f64(dimensions.y)
			for x in 0 .. dimensions.x {
				x0 := left + (right - left) * f64(x) / f64(dimensions.x)
				x1 := left + (right - left) * f64(x + 1) / f64(dimensions.x)
				cells << if perspective {
					ClusterBounds{
						min: math.dvec3(stdmath.min(x0 * zn, x0 * zf),
							stdmath.min(y0 * zn, y0 * zf), -zf)
						max: math.dvec3(stdmath.max(x1 * zn, x1 * zf),
							stdmath.max(y1 * zn, y1 * zf), -zn)
					}
				} else {
					ClusterBounds{
						min: math.dvec3(x0, y0, -zf)
						max: math.dvec3(x1, y1, -zn)
					}
				}
			}
		}
	}
	return ClusterGrid{dimensions, cells}
}

fn validate_dimensions(d ClusterDimensions) ! {
	// Bound both allocation and arithmetic before multiplication.
	if d.x <= 0 || d.y <= 0 || d.z <= 0 || d.x > 65536 || d.y > 65536
		|| d.z > 65536 || i64(d.x) * i64(d.y) * i64(d.z) > 65536 {
		return error('light: cluster grid must contain 1..65536 cells')
	}
}

// index returns a checked flat index.
pub fn (g ClusterGrid) index(x int, y int, z int) !int {
	d := g.dimensions
	if x < 0 || y < 0 || z < 0 || x >= d.x || y >= d.y || z >= d.z {
		return error('light: cluster coordinate out of range')
	}
	return x + d.x * (y + d.y * z)
}

// ClusterAssignment stores original input indices, ascending and without
// duplicates in each cell. Even empty cells have an entry. No truncation,
// nearest-light selection, packed GPU offsets, or persistent IDs are implied.
//
// It comes in two shapes: `light_indices`, a list per cell, or the flat one
// `assign_lights_flat` makes every frame (Bevy's clusterable object index
// lists): `offsets` (cells + 1 entries) into `indices`, two arrays in place of
// one per cell. Read either through `cell_count` and `cell`.
pub struct ClusterAssignment {
pub:
	light_indices [][]int
	offsets       []int
	indices       []int
}

// cell_count is the number of cells.
pub fn (a &ClusterAssignment) cell_count() int {
	return if a.offsets.len > 0 { a.offsets.len - 1 } else { a.light_indices.len }
}

// cell returns the input indices of the lights in cell `i`.
pub fn (a &ClusterAssignment) cell(i int) []int {
	if a.offsets.len > 0 {
		return a.indices[a.offsets[i]..a.offsets[i + 1]]
	}
	return a.light_indices[i]
}

// assign_lights conservatively intersects view-space influence spheres.
// Errors are atomic: invalid spheres, malformed grids or >256 local lights
// produce no partial result. A zero-radius sphere is a point; touching counts.
pub fn (g ClusterGrid) assign_lights(lights []camera.Sphere) !ClusterAssignment {
	validate_dimensions(g.dimensions)!
	if g.cells.len != g.dimensions.x * g.dimensions.y * g.dimensions.z {
		return error('light: malformed cluster grid')
	}
	if lights.len > max_uniform_buffer_point_lights {
		return error('light: local light list exceeds uniform baseline limit (256)')
	}
	for s in lights {
		validate_sphere(s)!
	}
	flat := g.assign_lights_flat(lights)!
	mut indices := [][]int{len: g.cells.len}
	for i in 0 .. g.cells.len {
		indices[i] = flat.cell(i).clone()
	}
	return ClusterAssignment{
		light_indices: indices
	}
}

// assign_lights_flat is `assign_lights` in the flat shape: two allocations
// for the whole grid instead of one per lit cell.
pub fn (g ClusterGrid) assign_lights_flat(lights []camera.Sphere) !ClusterAssignment {
	validate_dimensions(g.dimensions)!
	if g.cells.len != g.dimensions.x * g.dimensions.y * g.dimensions.z {
		return error('light: malformed cluster grid')
	}
	if lights.len > max_uniform_buffer_point_lights {
		return error('light: local light list exceeds uniform baseline limit (256)')
	}
	for s in lights {
		validate_sphere(s)!
	}
	// The lights as f64 once, not once per cell.
	mut spheres := []f64{cap: lights.len * 4}
	for s in lights {
		spheres << [f64(s.center.x), f64(s.center.y), f64(s.center.z), f64(s.radius)]
	}
	mut offsets := []int{len: g.cells.len + 1}
	// Room for one light in every cell: a light with a long range reaches
	// most of the grid, and growing the list by doubling copies it ten times.
	mut indices := []int{cap: if lights.len > 0 { g.cells.len } else { 0 }}
	for i, cell in g.cells {
		lo := cell.min
		hi := cell.max
		// `x - x` is zero only for a finite x: the bounds are finite and
		// ordered when every one of these holds.
		if !(lo.x - lo.x == 0 && lo.y - lo.y == 0 && lo.z - lo.z == 0 && hi.x - hi.x == 0
			&& hi.y - hi.y == 0 && hi.z - hi.z == 0 && lo.x <= hi.x && lo.y <= hi.y && lo.z <= hi.z) {
			return error('light: cluster bounds must be finite and ordered')
		}
		offsets[i] = indices.len
		for j in 0 .. lights.len {
			// `ClusterBounds.intersects` written out: this loop runs once
			// per cell and light (3,456 cells in the default grid), and
			// the calls cost more than the arithmetic in a build that
			// does not inline.
			if sphere_touches_box(spheres[j * 4], spheres[j * 4 + 1], spheres[j * 4 + 2],
				spheres[j * 4 + 3], lo, hi)
			{
				indices << j
			}
		}
	}
	offsets[g.cells.len] = indices.len
	return ClusterAssignment{
		offsets: offsets
		indices: indices
	}
}

fn (b ClusterBounds) intersects(s camera.Sphere) bool {
	return sphere_touches_box(f64(s.center.x), f64(s.center.y), f64(s.center.z), f64(s.radius),
		b.min, b.max)
}

// sphere_touches_box reports whether the sphere at (cx, cy, cz) with radius
// `r` touches the box from `lo` to `hi`: the distance from the centre to
// the box's closest point is at most `r`.
@[inline]
fn sphere_touches_box(cx f64, cy f64, cz f64, r f64, lo math.DVec3, hi math.DVec3) bool {
	// The distance to the box along each axis, zero inside its span.
	dx := if cx < lo.x {
		lo.x - cx
	} else if cx > hi.x {
		cx - hi.x
	} else {
		0.0
	}
	dy := if cy < lo.y {
		lo.y - cy
	} else if cy > hi.y {
		cy - hi.y
	} else {
		0.0
	}
	dz := if cz < lo.z {
		lo.z - cz
	} else if cz > hi.z {
		cz - hi.z
	} else {
		0.0
	}
	// A scaled distance test also handles externally constructed f64 bounds
	// near their finite maximum, without squaring them into infinity.
	mut scale := r
	if dx > scale {
		scale = dx
	}
	if dy > scale {
		scale = dy
	}
	if dz > scale {
		scale = dz
	}
	if scale == 0 {
		return true
	}
	vx := dx / scale
	vy := dy / scale
	vz := dz / scale
	rr := r / scale
	return vx * vx + vy * vy + vz * vz <= rr * rr
}
