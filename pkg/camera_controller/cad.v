// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module camera_controller

import math as stdmath
import volery.pkg.camera

pub enum OrbitAxis {
	front
	right
	top
}

// snap_axis selects an immediate axis view without changing focus or radius.
pub fn (mut c PanOrbitCamera) snap_axis(axis OrbitAxis, reverse bool) ! {
	c.validate()!
	mut next := c
	match axis {
		.front {
			next.yaw = if reverse { stdmath.pi } else { 0 }
			next.pitch = 0
		}
		.right {
			next.yaw = if reverse { -stdmath.pi / 2 } else { stdmath.pi / 2 }
			next.pitch = 0
		}
		.top {
			next.yaw = 0
			next.pitch = if reverse { -pitch_limit } else { pitch_limit }
		}
	}
	c = next
}

// dolly_zoom retains apparent size at focus and fails rather than violating radius limits.
pub fn (mut c PanOrbitCamera) dolly_zoom(mut p camera.Projection, fov f64) ! {
	c.validate()!
	valid_number(fov)!
	old := f64(p.perspective.fov)
	valid_number(old)!
	if p.kind != .perspective || fov <= 0 || fov >= stdmath.pi || old <= 0
		|| old >= stdmath.pi || f32(fov) <= 0 || f32(fov) >= f32(stdmath.pi) {
		return error('dolly zoom requires a perspective with FOV in (0, pi)')
	}
	radius := c.radius * stdmath.tan(old / 2) / stdmath.tan(fov / 2)
	valid_number(radius)!
	if radius < c.min_radius || radius > c.max_radius {
		return error('dolly zoom exceeds orbit radius limits')
	}
	c.radius = radius
	p.perspective.fov = f32(fov)
}

// toggle_projection preserves vertical world extent at focus. Retained perspective fields allow
// a round trip through the existing camera Projection representation.
pub fn (c PanOrbitCamera) toggle_projection(mut p camera.Projection, viewport_height f64) ! {
	c.validate()!
	valid_number(viewport_height)!
	fov := f64(p.perspective.fov)
	valid_number(fov)!
	if viewport_height <= 0 || fov <= 0 || fov >= stdmath.pi || c.radius <= 0 {
		return error('projection toggle needs a positive viewport, radius and valid FOV')
	}
	height := 2 * c.radius * stdmath.tan(fov / 2)
	if !(f32(height) > 0 && f32(height) <= f32(3.4028234663852886e38)) {
		return error('projection extent exceeds f32 range')
	}
	match p.kind {
		.perspective {
			p.orthographic.scaling_mode = camera.ScalingMode{
				kind: .fixed_vertical
				a:    f32(height)
			}
			p.orthographic.scale = 1
			p.kind = .orthographic
		}
		.orthographic {
			ortho_height := f64(p.orthographic.area.height())
			new_fov := 2 * stdmath.atan(ortho_height / (2 * c.radius))
			if new_fov <= 0 || new_fov >= stdmath.pi {
				return error('invalid orthographic extent')
			}
			p.perspective.fov = f32(new_fov)
			p.kind = .perspective
		}
		.custom {
			return error('custom projections are not supported by CAD toggles')
		}
	}
}
