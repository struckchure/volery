module render

import volery.pkg.math

// ViewRangefinder3d gives the draw-order distance of a point from a view
// (Bevy's `ViewRangefinder3d`): its view-space z.
pub struct ViewRangefinder3d {
	view_from_world_row_2 math.Vec4
}

// ViewRangefinder3d.from_world_from_view makes a rangefinder for a view
// transform.
pub fn ViewRangefinder3d.from_world_from_view(world_from_view math.Affine3A) ViewRangefinder3d {
	view_from_world := world_from_view.inverse()
	return ViewRangefinder3d{
		view_from_world_row_2: math.mat4_from_affine3a(view_from_world).row(2)
	}
}

// distance returns the view-space z of a world-space position: row 2 of
// the view-from-world matrix dotted with the position.
pub fn (r &ViewRangefinder3d) distance(p math.Vec3) f32 {
	v := r.view_from_world_row_2
	return v.x * p.x + v.y * p.y + v.z * p.z + v.w
}
