module gizmos_render

import math as stdmath
import volery.pkg.color
import volery.pkg.gizmos
import volery.pkg.math
import volery.pkg.render

fn identity_view() render.ExtractedView {
	return render.ExtractedView{
		clip_from_view:  math.mat4_identity
		world_from_view: math.mat4_identity
		viewport:        [10, 20, 200, 100]!
	}
}

fn line_asset(points []math.Vec3, closed bool) gizmos.GizmoAsset {
	mut frame := gizmos.GizmoFrame{}
	configs := gizmos.GizmoConfigStore{}
	mut g := gizmos.new(mut frame, &configs)
	g.linestrip(points, color.srgb(1, 0, 0), closed)
	return frame.snapshot(gizmos.default_group)
}

fn test_instanced_body_width_bias_and_no_cpu_body_triangles() ! {
	view := identity_view()
	data := line_asset([math.Vec3{-0.5, 0, 0.5}, math.Vec3{0.5, 0, 0.5}], false)
	g := prepare_geometry(&data, gizmos.GizmoConfig{ line_width: 4, depth_bias: 0.1 }, &view)!
	assert g.instances.len == 12 // one instance, NOT six CPU vertices
	assert g.joints.len == 0
	assert g.instances[0] == -0.5
	assert g.instances[4] == 0.5
	assert stdmath.abs(g.instances[2] - 0.6) < 0.00001
	assert stdmath.abs(g.instances[7] - 0.04) < 0.00001 // four physical pixels
	assert g.instances[8..12] == [f32(1), 0, 0, 1]
}

fn test_joint_styles_are_joint_only_and_respect_path_boundaries() ! {
	view := identity_view()
	data := line_asset([math.Vec3{-0.5, 0, 0.5}, math.Vec3{0, 0, 0.5}, math.Vec3{0, 0.5, 0.5}], false)
	for style in [gizmos.GizmoLineJoints.none, .bevel, .miter, .round] {
		g := prepare_geometry(&data, gizmos.GizmoConfig{ line_width: 4, joints: style }, &view)!
		assert g.instances.len == 24
		count := match style {
			.none { 0 }
			.bevel { 3 }
			.miter { 6 }
			.round { 18 }
		}
		assert g.joints.len == count * 8
		assert g.joints.all(!stdmath.is_nan(it) && !stdmath.is_inf(it, 0))
	}
	independent := gizmos.GizmoAsset{
		segments: data.segments
		paths:    [gizmos.GizmoPath{0, 1, false}, gizmos.GizmoPath{1, 1, false}]
	}
	g := prepare_geometry(&independent, gizmos.GizmoConfig{ joints: .round }, &view)!
	assert g.joints.len == 0
	closed := line_asset([math.Vec3{-0.5, -0.5, 0.5}, math.Vec3{0.5, -0.5, 0.5},
		math.Vec3{0.5, 0.5, 0.5}, math.Vec3{-0.5, 0.5, 0.5}], true)
	c := prepare_geometry(&closed, gizmos.GizmoConfig{ joints: .bevel }, &view)!
	assert c.instances.len == 4 * 12
	assert c.joints.len == 4 * 3 * 8
}

fn test_homogeneous_clipping_depth_and_expanded_stroke_volume() {
	a := math.Vec4{-2, 0, 0.5, 1}
	b := math.Vec4{2, 0, 0.5, 1}
	clipped := clip_segment(a, b, math.Vec2{}) or { panic('visible crossing') }
	assert clipped.start.x == -1 && clipped.end.x == 1
	depth := clip_segment(math.Vec4{0, 0, -1, 1}, math.Vec4{0.5, 0, 2, 1},
		math.Vec2{}) or { panic('crosses depth volume') }
	assert depth.start.z == 0 && depth.end.z == 1
	assert clip_segment(math.Vec4{0, 0, -2, 1}, math.Vec4{1, 0, -1, 1}, math.Vec2{}) == none
	assert clip_segment(math.Vec4{0, 0, 0, -1}, math.Vec4{1, 0, 0, -1}, math.Vec2{}) == none
	assert clip_segment(math.Vec4{math.f32_nan, 0, 0, 1}, b, math.Vec2{}) == none
	start, end := math.Vec4{-0.5, 1.01, 0.5, 1}, math.Vec4{0.5, 1.01, 0.5, 1}
	assert clip_segment(start, end, math.Vec2{}) == none
	assert clip_segment(start, end, math.Vec2{0.04, 0.04}) != none
}

fn test_invalid_config_paths_and_degenerate_segments() ! {
	view := identity_view()
	data := line_asset([math.Vec3{0, 0, 0.5}, math.Vec3{0, 0, 0.5}], false)
	g := prepare_geometry(&data, gizmos.GizmoConfig{}, &view)!
	assert g.instances.len == 0
	for config in [gizmos.GizmoConfig{ line_width: -1 },
		gizmos.GizmoConfig{ depth_bias: math.f32_nan }] {
		if _ := prepare_geometry(&data, config, &view) {
			assert false, 'invalid config accepted'
		}
	}
	invalid := gizmos.GizmoAsset{ segments: data.segments }
	if _ := prepare_geometry(&invalid, gizmos.GizmoConfig{}, &view) {
		assert false, 'uncovered segment accepted'
	}
}

fn test_joint_clipping_discontinuity_and_miter_limit() ! {
	view := identity_view()
	for points in [
		[math.Vec3{-0.5, 0, 0.5}, math.Vec3{0, 0, -0.5}, math.Vec3{0, 0.5, 0.5}],
		[math.Vec3{-0.5, 0, 0.5}, math.Vec3{0, 0, 0.5}, math.Vec3{-0.5, 0.01, 0.5}],
	] {
		data := line_asset(points, false)
		geometry := prepare_geometry(&data, gizmos.GizmoConfig{ joints: .miter }, &view)!
		assert geometry.instances.len == 24
		if points[1].z < 0 {
			assert geometry.joints.len == 0 // never reconnect outside depth volume
		} else {
			assert geometry.joints.len == 24 // sharp miter falls back to one bevel
		}
	}
	data := gizmos.GizmoAsset{
		segments: [
			gizmos.GizmoSegment{math.Vec3{-0.5, 0, 0.5}, math.Vec3{0, 0, 0.5}, color.color_white},
			gizmos.GizmoSegment{math.Vec3{0.1, 0, 0.5}, math.Vec3{0, 0.5, 0.5}, color.color_white},
		]
		paths:    [gizmos.GizmoPath{0, 2, false}]
	}
	geometry := prepare_geometry(&data, gizmos.GizmoConfig{ joints: .round }, &view)!
	assert geometry.joints.len == 0 // path topology never invents an edge
}
