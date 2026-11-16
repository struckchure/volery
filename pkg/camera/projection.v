module camera

import math as vmath
import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.math.proj
import volery.pkg.shape
import volery.pkg.transform

// Projections (Bevy's `projection.rs`). Bevy's `Projection` enum derefs to
// `dyn CameraProjection`; Volery's `Projection` is a struct holding the
// kind and the value for it, with the custom case behind the
// `CameraProjection` interface.

// CameraProjection is a projection (Bevy's `CameraProjection` trait).
pub interface CameraProjection {
	get_clip_from_view() math.Mat4
	far() f32
	get_frustum_corners(z_near f32, z_far f32) []math.Vec3A
mut:
	update(width f32, height f32)
}

// compute_frustum returns the frustum of projection `p` seen from
// `camera_transform`, with its far plane at `p.far()`.
pub fn compute_frustum(p CameraProjection, camera_transform &transform.GlobalTransform) Frustum {
	clip_from_world := p.get_clip_from_view() * math.mat4_from_affine3a(camera_transform.affine.inverse())
	back := camera_transform.forward().neg()
	return Frustum{shape.view_frustum_from_clip_from_world_custom_far(clip_from_world,
		camera_transform.translation(), back, p.far())}
}

// PerspectiveProjection is a 3D perspective with reverse-Z and an infinite
// far plane for depth (Bevy's `PerspectiveProjection`).
pub struct PerspectiveProjection {
pub mut:
	fov             f32       = f32(vmath.pi / 4)
	aspect_ratio    f32       = 1
	near            f32       = 0.1
	far             f32       = 1000
	near_clip_plane math.Vec4 = math.vec4(0, 0, -1, -0.1)
}

// get_clip_from_view is the reverse-Z infinite perspective matrix, with an
// oblique near plane when `near_clip_plane` is not the default.
pub fn (p PerspectiveProjection) get_clip_from_view() math.Mat4 {
	mut m := proj.perspective_infinite_reverse(p.fov, p.aspect_ratio, p.near)
	p.adjust_for_clip_plane(mut m)
	return m
}

fn (p PerspectiveProjection) adjust_for_clip_plane(mut m math.Mat4) {
	c := p.near_clip_plane
	if c.x == 0 && c.y == 0 && c.z == -1 {
		return
	}
	q_prime := math.vec4(sign(c.x), sign(c.y), 0, 1)
	q := m.inverse().mul_vec4(q_prime)
	a := -q.z / c.dot(q)
	m3 := math.vec4(0, 0, -1, 0) - c.mul_scalar(a)
	m.x_axis.z = m3.x
	m.y_axis.z = m3.y
	m.z_axis.z = m3.z
	m.w_axis.z = m3.w
}

fn sign(x f32) f32 {
	return if x < 0 { f32(-1) } else { f32(1) }
}

// update sets the aspect ratio from the viewport size; it panics on a
// zero or negative size, as Bevy does.
pub fn (mut p PerspectiveProjection) update(width f32, height f32) {
	r := math.aspect_ratio(width, height) or {
		panic('Failed to update PerspectiveProjection: width and height must be positive, non-zero values')
	}
	p.aspect_ratio = r.ratio()
}

// far returns the far distance used for culling.
pub fn (p PerspectiveProjection) far() f32 {
	return p.far
}

// get_frustum_corners returns the view-space corners between two depths.
pub fn (p PerspectiveProjection) get_frustum_corners(z_near f32, z_far f32) []math.Vec3A {
	t := ops.tan(p.fov / 2)
	a := ops.abs(z_near) * t
	b := ops.abs(z_far) * t
	r := p.aspect_ratio
	return [math.vec3a(a * r, -a, z_near), math.vec3a(a * r, a, z_near), math.vec3a(-a * r, a, z_near),
		math.vec3a(-a * r, -a, z_near), math.vec3a(b * r, -b, z_far), math.vec3a(b * r, b, z_far),
		math.vec3a(-b * r, b, z_far), math.vec3a(-b * r, -b, z_far)]
}

// ScalingModeKind says how an orthographic projection sizes its area.
pub enum ScalingModeKind {
	window_size
	fixed
	auto_min
	auto_max
	fixed_vertical
	fixed_horizontal
}

// ScalingMode is Bevy's `ScalingMode` enum: `a` and `b` are its fields in
// order (width and height, or the one viewport size).
pub struct ScalingMode {
pub:
	kind ScalingModeKind
	a    f32
	b    f32
}

// OrthographicProjection is an orthographic projection (Bevy's
// `OrthographicProjection`); the zero-config value is Bevy's `default_3d`.
pub struct OrthographicProjection {
pub mut:
	near            f32
	far             f32       = 1000
	viewport_origin math.Vec2 = math.Vec2{0.5, 0.5}
	scaling_mode    ScalingMode
	scale           f32       = 1
	area            math.Rect = math.rect(-1, -1, 1, 1)
}

// OrthographicProjection.default_2d is the 2D default (near -1000).
pub fn OrthographicProjection.default_2d() OrthographicProjection {
	return OrthographicProjection{
		near: -1000
	}
}

// OrthographicProjection.default_3d is the 3D default.
pub fn OrthographicProjection.default_3d() OrthographicProjection {
	return OrthographicProjection{}
}

// get_clip_from_view is the reverse-Z orthographic matrix of the area.
pub fn (o OrthographicProjection) get_clip_from_view() math.Mat4 {
	return proj.orthographic(o.area.min.x, o.area.max.x, o.area.min.y, o.area.max.y,
		o.far, o.near)
}

// update recomputes the area from the viewport size and scaling mode.
pub fn (mut o OrthographicProjection) update(width f32, height f32) {
	m := o.scaling_mode
	mut pw, mut ph := width, height
	match m.kind {
		.window_size {}
		.auto_min {
			if width * m.b > m.a * height {
				pw, ph = width * m.b / height, m.b
			} else {
				pw, ph = m.a, height * m.a / width
			}
		}
		.auto_max {
			if width * m.b < m.a * height {
				pw, ph = width * m.b / height, m.b
			} else {
				pw, ph = m.a, height * m.a / width
			}
		}
		.fixed_vertical {
			pw, ph = width * m.a / height, m.a
		}
		.fixed_horizontal {
			pw, ph = m.a, height * m.a / width
		}
		.fixed {
			pw, ph = m.a, m.b
		}
	}
	ox := pw * o.viewport_origin.x
	oy := ph * o.viewport_origin.y
	o.area = math.rect(o.scale * -ox, o.scale * -oy, o.scale * (pw - ox), o.scale * (ph - oy))
}

// far returns the far distance.
pub fn (o OrthographicProjection) far() f32 {
	return o.far
}

// get_frustum_corners returns the view-space corners between two depths.
pub fn (o OrthographicProjection) get_frustum_corners(z_near f32, z_far f32) []math.Vec3A {
	a := o.area
	return [math.vec3a(a.max.x, a.min.y, z_near), math.vec3a(a.max.x, a.max.y, z_near),
		math.vec3a(a.min.x, a.max.y, z_near), math.vec3a(a.min.x, a.min.y, z_near),
		math.vec3a(a.max.x, a.min.y, z_far), math.vec3a(a.max.x, a.max.y, z_far),
		math.vec3a(a.min.x, a.max.y, z_far), math.vec3a(a.min.x, a.min.y, z_far)]
}

// ProjectionKind says which projection a `Projection` holds.
pub enum ProjectionKind {
	perspective
	orthographic
	custom
}

// Projection is a camera's projection component (Bevy's `Projection`
// enum); the default is a perspective.
pub struct Projection {
pub mut:
	kind         ProjectionKind
	perspective  PerspectiveProjection  = PerspectiveProjection{}
	orthographic OrthographicProjection = OrthographicProjection{}
	custom       ?CameraProjection
}

// Projection.from_perspective wraps a perspective projection.
pub fn Projection.from_perspective(p PerspectiveProjection) Projection {
	return Projection{
		kind:        .perspective
		perspective: p
	}
}

// Projection.from_orthographic wraps an orthographic projection.
pub fn Projection.from_orthographic(o OrthographicProjection) Projection {
	return Projection{
		kind:         .orthographic
		orthographic: o
	}
}

// Projection.custom wraps a custom projection (Bevy's
// `Projection::custom`).
pub fn Projection.custom(p CameraProjection) Projection {
	return Projection{
		kind:   .custom
		custom: p
	}
}

// is_perspective reports whether the projection is a perspective (for a
// custom one: whether its matrix has `w_axis.w == 0`).
pub fn (p &Projection) is_perspective() bool {
	return match p.kind {
		.perspective { true }
		.orthographic { false }
		.custom { p.get_clip_from_view().w_axis.w == 0 }
	}
}

// get_clip_from_view returns the projection matrix.
pub fn (p &Projection) get_clip_from_view() math.Mat4 {
	return match p.kind {
		.perspective {
			p.perspective.get_clip_from_view()
		}
		.orthographic {
			p.orthographic.get_clip_from_view()
		}
		.custom {
			if c := p.custom {
				c.get_clip_from_view()
			} else {
				math.mat4_identity
			}
		}
	}
}

// update updates the projection for a viewport size.
pub fn (mut p Projection) update(width f32, height f32) {
	match p.kind {
		.perspective {
			p.perspective.update(width, height)
		}
		.orthographic {
			p.orthographic.update(width, height)
		}
		.custom {
			if mut c := p.custom {
				c.update(width, height)
				p.custom = c
			}
		}
	}
}

// far returns the far distance.
pub fn (p &Projection) far() f32 {
	return match p.kind {
		.perspective {
			p.perspective.far
		}
		.orthographic {
			p.orthographic.far
		}
		.custom {
			if c := p.custom {
				c.far()
			} else {
				f32(1000)
			}
		}
	}
}

// get_frustum_corners returns the view-space corners between two depths.
pub fn (p &Projection) get_frustum_corners(z_near f32, z_far f32) []math.Vec3A {
	return match p.kind {
		.perspective {
			p.perspective.get_frustum_corners(z_near, z_far)
		}
		.orthographic {
			p.orthographic.get_frustum_corners(z_near, z_far)
		}
		.custom {
			if c := p.custom {
				c.get_frustum_corners(z_near, z_far)
			} else {
				[]math.Vec3A{}
			}
		}
	}
}

// compute_frustum returns the frustum seen from `camera_transform`.
pub fn (p &Projection) compute_frustum(camera_transform &transform.GlobalTransform) Frustum {
	clip_from_world := p.get_clip_from_view() * math.mat4_from_affine3a(camera_transform.affine.inverse())
	back := camera_transform.forward().neg()
	return Frustum{shape.view_frustum_from_clip_from_world_custom_far(clip_from_world,
		camera_transform.translation(), back, p.far())}
}
