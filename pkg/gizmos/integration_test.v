// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module gizmos

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.shape
import volery.pkg.transform
import math as stdmath

fn near(a math.Vec3, b math.Vec3) bool {
	return (a - b).length() < 0.0001
}

struct CapturedGizmos {
mut:
	frames []map[string]GizmoAsset
}

struct CaptureGizmos {
mut:
	frame ecs.Res[GizmoFrame]
	seen  ecs.ResMut[CapturedGizmos]
}

fn (mut s CaptureGizmos) run() ! {
	frame := s.frame.get()
	mut groups := map[string]GizmoAsset{}
	for name, _ in frame.groups {
		groups[name] = frame.snapshot(name)
	}
	s.seen.get_mut().frames << groups
}

fn integration_app() &app.App {
	mut a := app.App.new()
	a.init_resource[CapturedGizmos]()
	// Consumer first: ordering must not depend on insertion order.
	a.add_systems(app.post_update, ecs.system(CaptureGizmos{}).after(ecs.set(GizmoSystems.draw)))
	a.add_plugins(GizmoPlugin{})
	a.add_plugins(transform.TransformPlugin{})
	return a
}

fn line_asset() GizmoAsset {
	return GizmoAsset{
		segments: [GizmoSegment{math.Vec3{1, 0, 0}, math.Vec3{0, 1, 0}, color.color_black}]
		paths:    [GizmoPath{0, 1, false}]
	}
}

fn test_app_retained_traversal_hierarchy_missing_assets_and_live_configs() {
	mut a := integration_app()
	a.add_plugins(asset.AssetPlugin{})
	a.finish()
	mut w := a.world_mut()
	assert w.contains_resource[asset.Assets[GizmoAsset]]()
	mut assets := w.resource_mut[asset.Assets[GizmoAsset]]()
	h := assets.get_mut().add(line_asset())
	parent := w.spawn(transform.Transform{
		translation: math.Vec3{10, 20, 30}
		rotation:    math.quat_from_rotation_z(f32(stdmath.pi / 2))
		scale:       math.Vec3{2, 3, 4}
	})
	instance := w.spawn(Gizmo{
		asset:        h
		config_group: 'retained'
		transform:    math.affine3t_from_translation[f32](math.Vec3{1, 2, 3})
	})
	// Nonuniform scale above a rotation produces a sheared global affine.
	w.insert(instance, transform.Transform{
		translation: math.Vec3{4, 5, 6}
		rotation:    math.quat_from_rotation_z(f32(stdmath.pi / 4))
	})!
	w.insert(instance, ecs.ChildOf{parent})!
	second := w.spawn(Gizmo{ asset: h, config_group: 'second' })
	w.insert(second, transform.from_xyz(-10, 0, 0))!
	w.spawn(Gizmo{ asset: asset.handle_from_uuid[GizmoAsset]('unloaded') })
	w.spawn(Gizmo{ asset: h, config_group: 'disabled' })
	mut configs := w.resource_mut[GizmoConfigStore]()
	configs.get_mut().set('disabled', GizmoConfig{ enabled: false })
	configs.get_mut().set('retained', GizmoConfig{ line_width: 6, render_layers: camera.RenderLayers.layer(2) })
	a.update()
	first := w.resource[CapturedGizmos]().frames[0]
	assert first.len == 2
	assert first['retained'].paths == [GizmoPath{0, 1, false}]
	segment := first['retained'].segments[0]
	assert near(segment.start, math.Vec3{-13.485281, 28, 66})
	assert near(segment.end, math.Vec3{-13.485281, 25.171573, 66})
	assert segment.color == color.color_black
	assert first['second'].segments[0].start == math.Vec3{-9, 0, 0}
	assert w.resource[GizmoFrame]().groups.len == 0
	assert w.resource[GizmoConfigStore]().get('retained').line_width == 6
	assert w.resource[GizmoConfigStore]().get('retained').render_layers == camera.RenderLayers.layer(2)
	w.insert(parent, transform.from_xyz(100, 0, 0))!
	configs = w.resource_mut[GizmoConfigStore]()
	configs.get_mut().set('second', GizmoConfig{ enabled: false })
	configs.get_mut().set('disabled', GizmoConfig{ enabled: true })
	a.update()
	next := w.resource[CapturedGizmos]().frames[1]
	assert next.len == 2
	assert next['retained'].segments.len == 1
	assert near(next['retained'].segments[0].start, math.Vec3{104, 7.828427, 9})
	assert next['disabled'].segments.len == 1
	assert 'second' !in next
	assets = w.resource_mut[asset.Assets[GizmoAsset]]()
	assets.get_mut().remove(h.id)
	a.update()
	assert w.resource[CapturedGizmos]().frames[2].len == 0
	assert w.resource[GizmoFrame]().groups.len == 0
}

fn test_app_headless_bounds_and_absent_asset_stores() {
	mut a := integration_app()
	a.finish()
	mut w := a.world_mut()
	assert !w.contains_resource[asset.AssetServer]()
	assert !w.contains_resource[asset.Assets[GizmoAsset]]()
	assert !w.contains_resource[asset.Assets[mesh.Mesh]]()
	w.spawn(Gizmo{ asset: asset.handle_from_uuid[GizmoAsset]('no store') })
	e := w.spawn(ShowAabbGizmo{ config_group: 'bounds', color: color.color_black })
	w.insert(e, camera.Aabb.from_min_max(math.Vec3{-1, -2, -3}, math.Vec3{1, 2, 3}))!
	w.insert(e, transform.Transform{
		translation: math.Vec3{10, 20, 30}
		rotation:    math.quat_from_rotation_z(f32(stdmath.pi / 2))
		scale:       math.Vec3{2, 3, 4}
	})!
	w.spawn(ShowAabbGizmo{})
	a.update()
	first := w.resource[CapturedGizmos]().frames[0]
	assert first.len == 1
	box := first['bounds']
	assert box.segments.len == 12
	assert near(box.segments[0].start, math.Vec3{16, 18, 18})
	for segment in box.segments {
		assert segment.color == color.color_black
	}
	assert w.resource[GizmoFrame]().groups.len == 0
	assert !w.contains_resource[asset.Assets[GizmoAsset]]()
	mut configs := w.resource_mut[GizmoConfigStore]()
	configs.get_mut().set('bounds', GizmoConfig{ enabled: false })
	a.update()
	assert w.resource[CapturedGizmos]().frames[1].len == 0
}

fn test_app_standalone_stores_mesh_bounds_fallback_and_explicit_bounds_priority() {
	mut a := integration_app()
	mut meshes := asset.Assets.new[mesh.Mesh]()
	h := meshes.add(mesh.cuboid(shape.Cuboid{ half_size: math.Vec3{1, 2, 3} }))
	empty := meshes.add(mesh.Mesh{})
	mut gizmo_assets := asset.Assets.new[GizmoAsset]()
	g := gizmo_assets.add(line_asset())
	a.insert_resource(meshes)
	a.insert_resource(gizmo_assets)
	a.finish()
	mut w := a.world_mut()
	e2 := w.spawn(mesh.Mesh2d{h})
	w.insert(e2, ShowAabbGizmo{ config_group: '2d' })!
	w.insert(e2, transform.from_xyz(5, 0, 0))!
	e3 := w.spawn(mesh.Mesh3d{h})
	w.insert(e3, ShowAabbGizmo{ config_group: '3d' })!
	w.insert(e3, transform.from_scale(math.Vec3{2, 3, 4}))!
	overridden := w.spawn(mesh.Mesh3d{h})
	w.insert(overridden, ShowAabbGizmo{ config_group: 'explicit' })!
	w.insert(overridden, camera.Aabb.from_min_max(math.Vec3{}, math.Vec3{1, 1, 1}))!
	missing := w.spawn(mesh.Mesh3d{asset.handle_from_uuid[mesh.Mesh]('missing')})
	w.insert(missing, ShowAabbGizmo{})!
	unbounded := w.spawn(mesh.Mesh2d{empty})
	w.insert(unbounded, ShowAabbGizmo{})!
	w.spawn(Gizmo{ asset: g, config_group: 'standalone' })
	a.update()
	first := w.resource[CapturedGizmos]().frames[0]
	assert first.len == 4
	assert first['2d'].segments.len == 12
	assert first['2d'].segments[0].start == math.Vec3{4, -2, -3}
	assert first['3d'].segments.len == 12
	assert first['3d'].segments[0].start == math.Vec3{-2, -6, -12}
	assert first['explicit'].segments[0].start == math.Vec3{}
	assert first['standalone'].segments.len == 1
	assert w.resource[GizmoFrame]().groups.len == 0
	assert !w.contains_resource[asset.AssetServer]()
}

fn test_plugin_registers_assets_at_build_with_server_and_preserves_existing_store() {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(GizmoPlugin{})
	assert a.world().contains_resource[asset.Assets[GizmoAsset]]()
	mut assets := a.world_mut().resource_mut[asset.Assets[GizmoAsset]]()
	h := assets.get_mut().add(line_asset())
	a.finish()
	assert a.world().resource[asset.Assets[GizmoAsset]]().get_handle(h) != none
}
