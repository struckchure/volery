// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module gizmos

import volery.pkg.camera
import volery.pkg.color
import volery.pkg.math
import volery.pkg.shape
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import math as stdmath

fn test_lines_strips_rays_and_config_separation() {
	mut frame := GizmoFrame{}
	mut configs := GizmoConfigStore{}
	configs.set('thick', GizmoConfig{
		line_width:    4
		joints:        .round
		depth_bias:    -0.1
		render_layers: camera.RenderLayers.layer(3)
	})
	configs.set('hidden', GizmoConfig{ enabled: false })
	mut g := new(mut frame, &configs)
	g.linestrip([], color.color_white, false)
	g.linestrip([math.Vec3{}], color.color_white, true)
	assert frame.groups.len == 0
	g.ray(math.Vec3{1, 2, 3}, math.Vec3{2, 0, 0}, color.color_white)
	mut thick := g.with_group('thick')
	thick.linestrip([math.Vec3{}, math.Vec3{1, 0, 0}, math.Vec3{1, 1, 0}],
		color.color_black, true)
	mut hidden := g.with_group('hidden')
	hidden.line(math.Vec3{}, math.Vec3{1, 1, 1}, color.color_white)
	assert frame.groups.len == 2
	assert frame.groups[default_group].segments[0].end == math.Vec3{3, 2, 3}
	batch := frame.groups['thick']
	assert configs.get('thick').joints == .round
	assert configs.get('thick').depth_bias == -0.1
	assert configs.get('thick').render_layers == camera.RenderLayers.layer(3)
	assert batch.segments.len == 3
	assert batch.paths == [GizmoPath{0, 3, true}]
	assert batch.segments[2].end == batch.segments[0].start
	assert batch.segments[0].color == color.color_black
	assert configs.get(default_group).line_width == 1
	frame.clear()
	assert frame.groups.len == 0
	assert configs.get('thick').line_width == 4
	thick.line(math.Vec3{}, math.Vec3{1, 0, 0}, color.color_white)
	configs.set('thick', GizmoConfig{ enabled: false, line_width: 9 })
	thick.line(math.Vec3{}, math.Vec3{2, 0, 0}, color.color_white)
	assert frame.groups['thick'].segments.len == 1
	assert !configs.get('thick').enabled
	assert configs.get('thick').line_width == 9
}

fn near(a math.Vec3, b math.Vec3) bool {
	return (a - b).length() < 0.0001
}

fn test_curve_resolution_closure_and_arcs() {
	mut frame := GizmoFrame{}
	configs := GizmoConfigStore{}
	mut g := new(mut frame, &configs)
	g.circle_2d(math.Vec2{1, 2}, 2, color.color_white, segments: 4)
	circle := frame.groups[default_group]
	assert circle.segments.len == 4
	assert circle.paths[0].closed
	assert near(circle.segments[0].start, math.Vec3{3, 2, 0})
	assert near(circle.segments[0].end, math.Vec3{1, 4, 0})
	assert circle.segments.last().end == circle.segments[0].start
	frame.clear()
	g.ellipse_2d(math.Vec2{}, shape.Ellipse{ half_size: math.Vec2{3, 2} }, color.color_white,
		segments: 4
	)
	assert near(frame.groups[default_group].segments[0].end, math.Vec3{0, 2, 0})
	frame.clear()
	g.arc_2d(math.Vec2{}, 2, 0, f32(-stdmath.pi / 2), color.color_white, segments: 2)
	arc := frame.groups[default_group]
	assert arc.segments.len == 2
	assert !arc.paths[0].closed
	assert near(arc.segments.last().end, math.Vec3{0, -2, 0})
	g.arc_2d(math.Vec2{}, 2, 0, 0, color.color_white)
	assert frame.groups[default_group].segments.len == 2
}

fn test_rectangles_sphere_boxes_and_axes() {
	mut frame := GizmoFrame{}
	configs := GizmoConfigStore{}
	mut g := new(mut frame, &configs)
	g.rect_2d(math.Vec2{}, shape.Rectangle{}, color.color_white)
	assert frame.groups[default_group].segments.len == 4
	assert frame.groups[default_group].segments.last().end == math.Vec3{-0.5, -0.5, 0}
	frame.clear()
	g.rounded_rect_2d(math.Vec2{}, shape.Rectangle{ half_size: math.Vec2{3, 2} }, 1,
		color.color_white,
		segments: 2
	)
	rounded := frame.groups[default_group]
	assert rounded.segments.len == 12
	assert near(rounded.segments[0].start, math.Vec3{3, 1, 0})
	assert near(rounded.segments[1].end, math.Vec3{2, 2, 0})
	assert rounded.segments.last().end == rounded.segments[0].start
	frame.clear()
	g.rounded_rect_2d(math.Vec2{}, shape.Rectangle{}, 0, color.color_white)
	assert frame.groups[default_group].segments.len == 4
	frame.clear()
	g.sphere(math.Vec3{}, shape.Sphere{ radius: 2 }, color.color_white, segments: 4)
	assert frame.groups[default_group].segments.len == 12
	assert frame.groups[default_group].paths.len == 3
	for segment in frame.groups[default_group].segments {
		assert stdmath.abs(segment.start.length() - 2) < 0.0001
	}
	frame.clear()
	g.cuboid(math.Vec3{1, 2, 3}, shape.Cuboid{ half_size: math.Vec3{1, 2, 3} },
		color.color_white)
	box := frame.groups[default_group]
	assert box.segments.len == 12
	mut edges := map[string]bool{}
	for segment in box.segments {
		assert segment.start != segment.end
		edges['${segment.start}:${segment.end}'] = true
		assert segment.start.x in [f32(0), 2]
		assert segment.start.y in [f32(0), 4]
		assert segment.start.z in [f32(0), 6]
	}
	assert edges.len == 12
	frame.clear()
	g.aabb_2d(shape.Aabb2d{ min: math.Vec2{-1, -2}, max: math.Vec2{3, 4} }, color.color_white)
	assert frame.groups[default_group].segments[0].start == math.Vec3{-1, -2, 0}
	frame.clear()
	g.axes(math.Vec3{}, 3)
	assert frame.groups[default_group].segments.len == 3
	assert frame.groups[default_group].segments[2].end == math.Vec3{0, 0, 3}
	assert frame.groups[default_group].segments[0].color == color.srgb(1, 0, 0)
}

fn test_grids_arrows_and_transforms() {
	mut frame := GizmoFrame{}
	configs := GizmoConfigStore{}
	mut g := new(mut frame, &configs)
	g.grid_2d(math.Vec2{}, math.UVec2{2, 1}, math.Vec2{2, 4}, color.color_white)
	assert frame.groups[default_group].segments.len == 5
	assert frame.groups[default_group].segments[0].start == math.Vec3{-2, -2, 0}
	assert frame.groups[default_group].segments[2].end == math.Vec3{2, 2, 0}
	frame.clear()
	g.grid_3d(math.Vec3{}, math.UVec3{1, 2, 3}, math.Vec3{2, 2, 2}, color.color_white,
		GridOptions{}.all_outer_edges())
	assert frame.groups[default_group].segments.len == 2 * 3 + 2 * 4 + 3 * 4
	// Bevy's order: lines along x, then y, then z.
	assert frame.groups[default_group].segments[0].start == math.Vec3{-1, -2, -3}
	assert frame.groups[default_group].segments[0].end == math.Vec3{1, -2, -3}
	assert frame.groups[default_group].segments[25].start == math.Vec3{1, 2, -3}
	assert frame.groups[default_group].segments[25].end == math.Vec3{1, 2, 3}
	frame.clear()
	// Without outer edges (Bevy's default) only the inner lines remain:
	// along x 1x2, along y 2x1 (one line when there is one cell), along z
	// 1x1.
	g.grid_3d(math.Vec3{}, math.UVec3{1, 2, 3}, math.Vec3{2, 2, 2}, color.color_white)
	assert frame.groups[default_group].segments.len == 2 + 2 + 1
	assert frame.groups[default_group].segments[0].start == math.Vec3{-1, 0, -1}
	frame.clear()
	g.grid_3d(math.Vec3{}, math.UVec3{5, 4, 3}, math.Vec3{1, 1, 1}, color.color_white,
		outer_edges_y: true
	)
	assert frame.groups[default_group].segments.len == 3 * 2 + 4 * 6 + 4 * 3
	frame.clear()
	g.cube(math.affine3_from_cols(math.Vec3{2, 0, 0}, math.Vec3{0, 2, 0}, math.Vec3{0, 0, 2},
		math.Vec3{1, 0, 0}), color.color_white)
	assert frame.groups[default_group].segments.len == 12
	for seg in frame.groups[default_group].segments {
		assert seg.start.x in [f32(0), 2] && seg.start.y in [f32(-1), 1]
	}
	frame.clear()
	g.arrow(math.Vec3{}, math.Vec3{}, 1, color.color_white)
	assert frame.groups.len == 0
	g.arrow_2d(math.Vec2{}, math.Vec2{2, 0}, 1, color.color_white)
	assert frame.groups[default_group].segments.len == 3
	assert frame.groups[default_group].segments[1].end == math.Vec3{1, 0.5, 0}
	frame.clear()
	g.arrow(math.Vec3{}, math.Vec3{0, 2, 0}, 1, color.color_white)
	assert frame.groups[default_group].segments.len == 5
	for segment in frame.groups[default_group].segments[1..] {
		assert near(segment.start, math.Vec3{0, 2, 0})
		assert stdmath.abs((segment.end - math.Vec3{0, 1, 0}).length() - 0.5) < 0.0001
	}
	frame.clear()
	transform := math.affine3t_from_translation[f32](math.Vec3{10, 20, 30}) *
		math.affine3t_from_rotation_z[f32](f32(stdmath.pi / 2)) *
		math.affine3t_from_scale[f32](math.Vec3{2, 3, 4})
	mut transformed := g.with_transform(transform)
	transformed.line_2d(math.Vec2{1, 0}, math.Vec2{0, 1}, color.color_white)
	assert near(frame.groups[default_group].segments[0].start, math.Vec3{10, 22, 30})
	assert near(frame.groups[default_group].segments[0].end, math.Vec3{7, 20, 30})
	g.line(math.Vec3{}, math.Vec3{1, 0, 0}, color.color_white)
	assert frame.groups[default_group].segments[1].start == math.Vec3{}
}

fn test_retained_asset_snapshot_handle_and_transform() {
	mut frame := GizmoFrame{}
	mut configs := GizmoConfigStore{}
	configs.set('retained', GizmoConfig{ line_width: 7 })
	mut g := new(mut frame, &configs)
	g.rect_2d(math.Vec2{}, shape.Rectangle{}, color.color_white)
	data := frame.snapshot(default_group)
	g.line(math.Vec3{}, math.Vec3{9, 9, 9}, color.color_black)
	assert data.segments.len == 4
	mut assets := asset.Assets.new[GizmoAsset]()
	handle := assets.add(data)
	instance := Gizmo{
		asset:        handle
		config_group: 'retained'
		transform:    math.affine3t_from_translation[f32](math.Vec3{5, 6, 7})
	}
	frame.clear()
	assert instance.draw(mut g, &assets)
	batch := frame.groups['retained']
	assert batch.segments.len == 4
	assert batch.paths[0].closed
	assert configs.get('retained').line_width == 7
	assert batch.segments[0].start == math.Vec3{4.5, 5.5, 7}
	assert data.segments[0].start == math.Vec3{-0.5, -0.5, 0}
	missing := Gizmo{ asset: asset.handle_from_uuid[GizmoAsset]('missing') }
	assert !missing.draw(mut g, &assets)
	assert frame.groups['retained'].segments.len == 4
	mut world := ecs.World.new()
	world.insert_resource(assets)
	entity := world.spawn(instance)
	assert world.get[Gizmo](entity) or { panic('missing Gizmo component') } == instance
}

fn test_retained_paths_preserve_colors_offsets_and_composed_transforms() {
	mut frame := GizmoFrame{}
	configs := GizmoConfigStore{}
	mut g := new(mut frame, &configs)
	data := GizmoAsset{
		segments: [
			GizmoSegment{math.Vec3{}, math.Vec3{1, 0, 0}, color.color_white},
			GizmoSegment{math.Vec3{1, 0, 0}, math.Vec3{1, 1, 0}, color.color_black},
		]
		paths:    [GizmoPath{0, 2, false}]
	}
	mut assets := asset.Assets.new[GizmoAsset]()
	instance := Gizmo{
		asset:     assets.add(data)
		transform: math.affine3t_from_translation[f32](math.Vec3{1, 2, 3})
	}
	mut parent := g.with_transform(math.affine3t_from_scale[f32](math.Vec3{2, 3, 4}))
	assert instance.draw(mut parent, &assets)
	assert instance.draw(mut parent, &assets)
	batch := frame.groups[default_group]
	assert batch.paths == [GizmoPath{0, 2, false}, GizmoPath{2, 2, false}]
	assert batch.segments[0].start == math.Vec3{2, 6, 12}
	assert batch.segments[1].end == math.Vec3{4, 9, 12}
	assert batch.segments[1].color == color.color_black
	assert batch.segments[3] == batch.segments[1]
	frame.clear()
	show := ShowAabbGizmo{ config_group: 'bounds', color: color.color_black }
	show.draw(mut g, shape.aabb3d(math.Vec3A{}, math.Vec3{1, 2, 3}.to_vec3a()))
	assert frame.groups['bounds'].segments.len == 12
	assert frame.groups['bounds'].segments[0].color == color.color_black
}

struct Observations {
mut:
	runs   int
	counts []int
}

struct DrawTestGizmos {
mut:
	gizmos Gizmos
	seen   ecs.ResMut[Observations]
}

fn (mut s DrawTestGizmos) run() ! {
	mut seen := s.seen.get_mut()
	seen.runs++
	if seen.runs == 1 {
		s.gizmos.line(math.Vec3{}, math.Vec3{1, 0, 0}, color.color_white)
	}
}

struct InspectTestGizmos {
mut:
	frame ecs.Res[GizmoFrame]
	seen  ecs.ResMut[Observations]
}

fn (mut s InspectTestGizmos) run() ! {
	mut seen := s.seen.get_mut()
	frame := s.frame.get()
	batch := frame.groups[default_group] or { GizmoGroup{} }
	seen.counts << batch.segments.len
}

fn test_app_system_param_buffers_visible_before_last_and_clear_each_frame() {
	mut a := app.App.new()
	a.add_plugins(GizmoPlugin{})
	a.init_resource[Observations]()
	a.add_systems(app.update, ecs.system(DrawTestGizmos{}))
	a.add_systems(app.post_update, ecs.system(InspectTestGizmos{}))
	a.update()
	world := a.world()
	assert world.resource[GizmoFrame]().groups.len == 0
	a.update()
	assert world.resource[Observations]().counts == [1, 0]
	assert world.resource[GizmoFrame]().groups.len == 0
}

fn is_system_param[T]() bool {
	$if T is ecs.SystemParam {
		return true
	}
	return false
}

// SystemParam is a marker (see ecs.QueryTerm); Gizmos must declare it.
fn test_gizmos_is_a_system_param() {
	assert is_system_param[Gizmos]()
}

fn test_stroke_text_layout_and_gizmos() {
	// Bevy's Simplex font: cap height 21, glyph height 28, line height 1.3.
	layout := stroke_text_layout([TextSection{
		text: 'text gizmo'
	}], 21)
	assert layout.scale == 1
	assert layout.space_advance == 16
	size := layout.measure()
	// Advances: t 12, e 18, x 17, space 16, g 19, i 8, z 17, m 30, o 19.
	assert size.x == 12 + 18 + 17 + 12 + 16 + 19 + 8 + 17 + 30 + 19
	assert f32_close(size.y, 1.3 * 28)
	two_lines := stroke_text_layout([TextSection{
		text: 'ab\ncd\t'
	}], 42)
	assert f32_close(two_lines.measure().y, 2 * 1.3 * 56)
	strokes := layout.render()
	// t 2, e 1, x 2, t 2, g 2, i 2, z 3, m 3, o 1 strokes.
	assert strokes.len == 18
	mut frame := GizmoFrame{}
	configs := GizmoConfigStore{}
	mut g := new(mut frame, &configs)
	g.text(math.Vec3{0, 1.5, 0}, 'text gizmo', 0.3, math.Vec2{}, color.color_white)
	assert frame.groups[default_group].paths.len == 18
	// Centred on (0, 1.5): the layout spans half its width either side.
	mut min_x := f32(1000)
	mut max_x := f32(-1000)
	for seg in frame.groups[default_group].segments {
		min_x = if seg.start.x < min_x { seg.start.x } else { min_x }
		max_x = if seg.start.x > max_x { seg.start.x } else { max_x }
		assert seg.start.z == 0
	}
	assert min_x > -size.x * 0.3 / 21 * 0.5 - 0.001 && max_x < size.x * 0.3 / 21 * 0.5 + 0.001
}

fn f32_close(a f32, b f32) bool {
	return a - b < 0.0001 && b - a < 0.0001
}
