module camera

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.math
import volery.pkg.transform
import volery.pkg.window

// Sub camera views: the sub-view matrices against the whole view's, and
// `camera_system` applying `Camera.sub_camera_view` (Bevy's
// `get_clip_from_view_for_sub` and `camera_system`).

fn test_sub_camera_view_defaults_are_bevys() {
	s := SubCameraView{}
	assert s.full_size == math.UVec2{1, 1}
	assert s.size == math.UVec2{1, 1}
	assert s.offset == math.Vec2{0, 0}
	assert same_sub_camera_view(none, none)
	assert same_sub_camera_view(s, SubCameraView{})
	assert !same_sub_camera_view(s, none)
	assert !same_sub_camera_view(none, s)
	assert !same_sub_camera_view(s, SubCameraView{ offset: math.Vec2{1, 0} })
}

fn test_perspective_sub_view_of_the_whole_view_is_the_plain_matrix() {
	mut p := PerspectiveProjection{}
	p.update(1600, 900)
	whole := p.get_clip_from_view_for_sub(SubCameraView{
		full_size: math.UVec2{1600, 900}
		size:      math.UVec2{1600, 900}
	})
	assert whole.abs_diff_eq(p.get_clip_from_view(), 1e-5)
	// Only the ratios matter.
	scaled := p.get_clip_from_view_for_sub(SubCameraView{
		full_size: math.UVec2{16, 9}
		size:      math.UVec2{16, 9}
	})
	assert scaled.abs_diff_eq(whole, 1e-5)
}

// ndc_in_sub maps a point's NDC in the whole view to the NDC it must have in
// a sub view covering `u0..u1` (left to right) and `v0..v1` (top to bottom)
// of the whole view, both as fractions.
fn ndc_in_sub(full math.Vec3, u0 f32, u1 f32, v0 f32, v1 f32) math.Vec2 {
	u := (full.x * 0.5 + 0.5 - u0) / (u1 - u0)
	v := (0.5 - full.y * 0.5 - v0) / (v1 - v0)
	return math.Vec2{u * 2 - 1, 1 - v * 2}
}

fn test_perspective_sub_view_shows_its_part_of_the_whole_view() {
	mut p := PerspectiveProjection{}
	// The camera's own aspect is the sub view's; the whole view is 2:1.
	p.update(100, 100)
	mut whole_p := PerspectiveProjection{}
	whole_p.update(200, 100)
	whole := whole_p.get_clip_from_view()
	// The right half, then the bottom-right quarter of a 2x2 grid.
	right := p.get_clip_from_view_for_sub(SubCameraView{
		full_size: math.UVec2{200, 100}
		offset:    math.Vec2{100, 0}
		size:      math.UVec2{100, 100}
	})
	bottom_right := p.get_clip_from_view_for_sub(SubCameraView{
		full_size: math.UVec2{200, 100}
		offset:    math.Vec2{100, 50}
		size:      math.UVec2{100, 50}
	})
	for point in [math.Vec3{0.3, 0.1, -2}, math.Vec3{1.5, -0.7, -5}, math.Vec3{-0.2, 0.4, -1},
		math.Vec3{0, 0, -0.5}] {
		full := whole.project_point3(point)
		got := right.project_point3(point)
		want := ndc_in_sub(full, 0.5, 1, 0, 1)
		assert (math.Vec2{got.x, got.y} - want).length() < 1e-4, '${point}: ${got} want ${want}'
		// Depth is the whole view's.
		assert (got.z - full.z) < 1e-6 && (full.z - got.z) < 1e-6
		got2 := bottom_right.project_point3(point)
		want2 := ndc_in_sub(full, 0.5, 1, 0.5, 1)
		assert (math.Vec2{got2.x, got2.y} - want2).length() < 1e-4, '${point}: ${got2} want ${want2}'
	}
}

fn test_orthographic_sub_view_shows_its_part_of_the_whole_view() {
	mut o := OrthographicProjection{
		scaling_mode: ScalingMode{
			kind: .fixed_vertical
			a:    6
		}
	}
	o.update(100, 100)
	mut whole_o := o
	whole_o.update(200, 100)
	whole := whole_o.get_clip_from_view()
	same := whole_o.get_clip_from_view_for_sub(SubCameraView{
		full_size: math.UVec2{200, 100}
		size:      math.UVec2{200, 100}
	})
	assert same.abs_diff_eq(whole, 1e-5)
	// The top-left quarter: the whole view is 12 x 6 units, so this is
	// x -6..0, y 0..3.
	top_left := o.get_clip_from_view_for_sub(SubCameraView{
		full_size: math.UVec2{200, 100}
		size:      math.UVec2{100, 50}
	})
	corner := top_left.project_point3(math.Vec3{-6, 3, -1})
	assert (math.Vec2{corner.x, corner.y} - math.Vec2{-1, 1}).length() < 1e-5
	opposite := top_left.project_point3(math.Vec3{0, 0, -1})
	assert (math.Vec2{opposite.x, opposite.y} - math.Vec2{1, -1}).length() < 1e-5
	for point in [math.Vec3{-3, 1, -2}, math.Vec3{2, -2.5, -10}, math.Vec3{-5.5, 2.9, 0}] {
		full := whole.project_point3(point)
		got := top_left.project_point3(point)
		want := ndc_in_sub(full, 0, 0.5, 0, 0.5)
		assert (math.Vec2{got.x, got.y} - want).length() < 1e-4, '${point}: ${got} want ${want}'
	}
}

fn test_custom_projection_ignores_the_sub_view() {
	mut p := PerspectiveProjection{}
	p.update(4, 3)
	c := Projection.custom(p)
	assert c.get_clip_from_view_for_sub(SubCameraView{
		full_size: math.UVec2{2, 2}
	}) == p.get_clip_from_view()
}

fn test_camera_system_applies_and_follows_the_sub_camera_view() {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(CameraPlugin{})
	mut w := a.world_mut()
	win := w.spawn(window.Window{
		resolution: window.WindowResolution.new(800, 600)
	})
	w.insert(win, window.PrimaryWindow{})!
	sub := SubCameraView{
		full_size: math.UVec2{1600, 1200}
		offset:    math.Vec2{800, 0}
		size:      math.UVec2{800, 600}
	}
	cam := w.spawn(Camera3d{})
	w.insert(cam, Camera{ sub_camera_view: sub })!
	plain := w.spawn(Camera3d{})
	a.update()
	w = a.world_mut()
	p := w.get[Projection](cam)?
	c := w.get[Camera](cam)?
	assert c.computed.clip_from_view == p.get_clip_from_view_for_sub(sub)
	assert c.computed.clip_from_view != p.get_clip_from_view()
	assert same_sub_camera_view(c.computed.old_sub_camera_view, sub)
	pc := w.get[Camera](plain)?
	assert pc.computed.clip_from_view == w.get[Projection](plain)?.get_clip_from_view()
	// Changing only the sub view recomputes the matrix.
	moved := SubCameraView{
		...sub
		offset: math.Vec2{0, 600}
	}
	mut cm := w.get_mut[Camera](cam)?
	cm.get_mut().sub_camera_view = moved
	a.update()
	w = a.world_mut()
	c2 := w.get[Camera](cam)?
	assert c2.computed.clip_from_view == p.get_clip_from_view_for_sub(moved)
	// Removing it returns the plain projection.
	mut cm2 := w.get_mut[Camera](cam)?
	cm2.get_mut().sub_camera_view = none
	a.update()
	w = a.world_mut()
	c3 := w.get[Camera](cam)?
	assert c3.computed.clip_from_view == p.get_clip_from_view()
	assert c3.computed.old_sub_camera_view == none
}
