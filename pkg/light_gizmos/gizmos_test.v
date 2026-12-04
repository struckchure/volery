module light_gizmos

import math as stdmath
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.gizmos
import volery.pkg.light
import volery.pkg.math
import volery.pkg.transform

struct Captured {
mut:
	frames [][]gizmos.GizmoAsset
	styles [][]gizmos.GizmoConfig
}

struct Capture {
mut:
	frame    ecs.Res[gizmos.GizmoFrame]
	configs  ecs.Res[gizmos.GizmoConfigStore]
	captured ecs.ResMut[Captured]
}

fn (mut s Capture) run() ! {
	mut assets := []gizmos.GizmoAsset{}
	mut styles := []gizmos.GizmoConfig{}
	for name in s.frame.get().groups.keys().sorted() {
		assets << s.frame.get().snapshot(name)
		styles << s.configs.get().get(name)
	}
	s.captured.get_mut().frames << assets
	s.captured.get_mut().styles << styles
}

fn standalone() &app.App {
	mut a := app.App.new()
	a.init_resource[Captured]()
	// Consumer first: scheduling, not registration order, establishes handoff.
	a.add_systems(app.post_update, ecs.system(Capture{}).after(ecs.set(gizmos.GizmoSystems.draw)))
	a.add_plugins(LightGizmoPlugin{})
	assert a.is_plugin_added[transform.TransformPlugin]()
	assert a.is_plugin_added[camera.VisibilityPlugin]()
	assert a.is_plugin_added[gizmos.GizmoPlugin]()
	a.finish()
	return a
}

fn test_standalone_translation_style_layers_opt_in_and_frame_clear() ! {
	mut a := standalone()
	mut w := a.world_mut()
	unmarked := w.spawn(light.PointLight{ range: 3 })
	e := w.spawn(LightGizmo{})
	w.insert(e, light.PointLight{ range: 2, radius: 0.25, color: color.srgb(0, 1, 0) })!
	w.insert(e, transform.from_xyz(5, 3, 1))!
	w.insert(e, camera.RenderLayers.from_layers([2, 130, 260]))!
	mut configs := w.resource_mut[gizmos.GizmoConfigStore]()
	configs.get_mut().set('light', gizmos.GizmoConfig{ line_width: 7, joints: .round, depth_bias: 0.01 })
	a.update()
	assert w.get[camera.InheritedVisibility](e)?.visible
	c := w.resource[Captured]()
	assert c.frames[0].len == 1
	assert c.frames[0][0].segments.len == 192
	assert c.frames[0][0].segments[0].start == math.Vec3{7, 3, 1}
	assert c.styles[0][0].line_width == 7
	assert c.styles[0][0].joints == .round
	assert c.styles[0][0].depth_bias == 0.01
	assert c.styles[0][0].render_layers == camera.RenderLayers.from_layers([2, 130, 260])
	assert w.resource[gizmos.GizmoFrame]().groups.len == 0
	a.insert_resource(LightGizmoConfig{ all_lights: true })
	a.update()
	assert c.frames[1].len == 2 // includes transformless unmarked light
	w.insert(e, LightGizmo{ enabled: false })!
	w.insert(unmarked, camera.Visibility.hidden)!
	a.update()
	assert c.frames[2].len == 0
}

fn test_physical_range_and_direction_ignore_parent_scale() ! {
	mut a := standalone()
	mut w := a.world_mut()
	parent := w.spawn(transform.Transform{
		translation: math.Vec3{10, 2, 3}
		rotation:    math.quat_from_rotation_y(f32(stdmath.pi / 2))
		scale:       math.Vec3{2, 3, 4}
	})
	directional := w.spawn(LightGizmo{})
	w.insert(directional, light.DirectionalLight{})!
	w.insert(directional, ecs.ChildOf{parent})!
	point := w.spawn(LightGizmo{})
	w.insert(point, light.PointLight{ range: 2, radius: 0.25 })!
	w.insert(point, ecs.ChildOf{parent})!
	spot := w.spawn(LightGizmo{})
	w.insert(spot, light.SpotLight{ range: 3, radius: 0.1, inner_angle: 0.2, outer_angle: 0.6 })!
	w.insert(spot, ecs.ChildOf{parent})!
	a.update()
	c := w.resource[Captured]()
	assert c.frames[0].len == 3
	assert c.frames[0][0].segments[0].end.abs_diff_eq(math.Vec3{9, 2, 3}, 0.0001)
	assert c.frames[0][1].segments[0].start.abs_diff_eq(math.Vec3{12, 2, 3}, 0.0001)
	s := c.frames[0][2]
	assert s.segments.len == 169
	for index in [0, 32, 36, 68] {
		assert stdmath.abs((s.segments[index].end - math.Vec3{10, 2, 3}).length() - 3) < 0.0001
	}
	w.insert(parent, camera.Visibility.hidden)!
	w.insert(point, camera.Visibility.inherited)!
	a.update()
	assert c.frames[1].len == 0
}

fn test_invalid_light_inputs_skip_atomically() ! {
	mut a := standalone()
	mut w := a.world_mut()
	for data in [light.PointLight{ range: -1 }, light.PointLight{ radius: math.f32_nan },
		light.PointLight{ range: math.f32_infinity }, light.PointLight{ intensity: -1 },
		light.PointLight{ color: color.linear_rgba(math.f32_nan, 0, 0, 1) }] {
		e := w.spawn(LightGizmo{})
		w.insert(e, data)!
	}
	e := w.spawn(LightGizmo{})
	w.insert(e, light.SpotLight{ inner_angle: 1, outer_angle: 0.5 })!
	a.update()
	assert w.resource[Captured]().frames[0].len == 0
}

fn test_builtin_message_registry_accessor_preserves_absence_and_live_state() {
	mut world := ecs.World.new()
	assert world.get_message_registry() == none
	// A read must not register or create the resource.
	assert world.get_message_registry() == none
	mut registry := world.message_registry()
	registry.should_update = .waiting
	found := world.get_message_registry() or { panic('created registry missing') }
	assert found.should_update == .waiting
	registry.should_update = .ready
	assert found.should_update == .ready // the accessor borrows live storage
}

fn test_rect_light_outline_follows_rotation() ! {
	mut a := standalone()
	mut w := a.world_mut()
	e := w.spawn(LightGizmo{})
	w.insert(e, light.RectLight{ width: 2, height: 1 })!
	// Turned a quarter about y: the rectangle's width runs along z.
	w.insert(e, transform.Transform{
		translation: math.Vec3{0, 3, 0}
		rotation:    math.quat_from_rotation_y(f32(stdmath.pi / 2))
	})!
	a.update()
	c := a.world().resource[Captured]()
	s := c.frames[0][0]
	assert s.segments.len > 4
	// The first edge joins (hw, hh) and (-hw, hh): two metres along -z/+z.
	assert s.segments[0].start.abs_diff_eq(math.Vec3{0, 3.5, -1}, 0.0001)
	assert s.segments[0].end.abs_diff_eq(math.Vec3{0, 3.5, 1}, 0.0001)
}
