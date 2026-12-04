module light

import volery.pkg.camera
import volery.pkg.color
import volery.pkg.math

// RectLight is a rectangular area light (Bevy's `RectLight`, `bevy_light`
// 0.20). The rectangle lies in the XY plane of the entity's local frame and
// faces local -Z. intensity is luminous power in lumens over the whole
// emitting area; range culls the light like a point light's. Like Bevy's,
// rect lights cast no shadows. They are shaded with linearly transformed
// cosines (the LTC lookup tables of `pbr`).
pub struct RectLight {
pub mut:
	color     color.Color = color.color_white
	intensity f32         = 1000000 // Bevy's light_consts::lumens::VERY_LARGE_CINEMA_LIGHT
	range     f32         = 20
	width     f32         = 1
	height    f32         = 1
}

// cluster_bounds returns the view-space influence sphere: the range around
// the light's centre, as Bevy clusters rect lights.
pub fn (r RectLight) cluster_bounds(view_position math.Vec3A) !camera.Sphere {
	if !finite(r.width) || !finite(r.height) || r.width <= 0 || r.height <= 0 {
		return error('light: rect light width and height must be finite and positive')
	}
	return influence_sphere(view_position, r.range)
}
