module camera

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.shape
import volery.pkg.transform

// Bevy's `VisibilityRange` predicates.
fn test_visibility_range_predicates() {
	r := VisibilityRange{
		start_margin: DistanceRange{3, 4}
		end_margin:   DistanceRange{8, 9}
	}
	assert !r.is_abrupt()
	assert !r.is_visible_at_all(2.99) && r.is_culled(2.99)
	assert r.is_visible_at_all(3) && r.is_visible_at_all(8.99)
	assert !r.is_visible_at_all(9)
	a := VisibilityRange.abrupt(1, 5)
	assert a.is_abrupt() && a.start_margin.end == 1 && a.end_margin.start == 5
}

// T11ah: CPU culling hides entities out of their range of each camera (Bevy's
// `check_visibility_ranges` before `check_visibility_cpu_culling`); the
// distance is from the origin, or the AABB centre with `use_aabb`.
fn test_visibility_ranges_cull_by_camera_distance() {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(CameraPlugin{})
	mut w := a.world_mut()
	mut ms := w.resource_mut[asset.Assets[mesh.Mesh]]()
	h := ms.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	// A cuboid whose box is centred 3 units in front of its origin.
	mut shifted_mesh := mesh.cuboid(shape.Cuboid{})
	shifted_mesh.translate_by(math.Vec3{0, 0, 3})
	shifted := ms.get_mut().add(shifted_mesh)
	cam := w.spawn(Camera3d{})
	w.insert(cam, transform.from_xyz(0, 0, 5))!
	w.insert(cam, RenderTarget{
		kind: .none
	})!
	// The camera is 5 units from each origin.
	high := w.spawn(mesh.Mesh3d{h})
	w.insert(high, VisibilityRange{
		end_margin: DistanceRange{3, 4}
	})!
	low := w.spawn(mesh.Mesh3d{h})
	w.insert(low, VisibilityRange{
		start_margin: DistanceRange{3, 4}
		end_margin:   DistanceRange{8, 9}
	})!
	plain := w.spawn(mesh.Mesh3d{h})
	by_aabb := w.spawn(mesh.Mesh3d{shifted})
	w.insert(by_aabb, VisibilityRange{
		end_margin: DistanceRange{3, 4}
		use_aabb:   true
	})!
	a.update()
	w = a.world_mut()
	ranges := w.resource[VisibleEntityRanges]()
	assert !ranges.entity_is_in_range_of_view(high, cam)
	assert ranges.entity_is_in_range_of_view(low, cam)
	assert !ranges.entity_is_in_range_of_view(plain, cam) // no range: no entry
	assert ranges.entity_is_in_range_of_view(by_aabb, cam) // 2 units from the box centre
	ve := w.get[VisibleEntities](cam)?
	visible := ve.get(visibility_class_id[mesh.Mesh3d]())
	assert low in visible && plain in visible && by_aabb in visible
	assert high !in visible
	assert !w.get[ViewVisibility](high)?.get()
}
