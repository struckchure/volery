module picking

import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

// Picking backends, ported from Bevy 0.20 `bevy_picking/src/backend.rs`.
//
// A backend reads pointer locations (or `RayMap`'s rays) and writes a
// `PointerHits` message per pointer and camera: the entities under the
// pointer with their depth. Hover and events are built from those messages.

// HitDataExtra is backend-specific data on a hit (Bevy's `HitDataExtra`,
// an `Arc<dyn Any>`); match it with `is`.
pub interface HitDataExtra {}

// HitData is where an entity was hit (Bevy's `HitData`). `depth` is the
// distance from the camera; smaller is nearer.
pub struct HitData {
pub:
	camera   ecs.Entity
	depth    f32
	position ?math.Vec3
	normal   ?math.Vec3
	extra    ?HitDataExtra
}

// hit_data returns a hit without extra data (`HitData::new`).
pub fn hit_data(cam ecs.Entity, depth f32, position ?math.Vec3, normal ?math.Vec3) HitData {
	return HitData{
		camera:   cam
		depth:    depth
		position: position
		normal:   normal
	}
}

// == compares hits as Bevy does, ignoring `extra`.
pub fn (a HitData) == (b HitData) bool {
	return a.camera == b.camera && a.depth == b.depth && opt_vec3_eq(a.position, b.position)
		&& opt_vec3_eq(a.normal, b.normal)
}

fn opt_vec3_eq(a ?math.Vec3, b ?math.Vec3) bool {
	if x := a {
		if y := b {
			return x == y
		}
		return false
	}
	return b == none
}

// PointerHits is one backend's hits for one pointer (Bevy's `PointerHits`
// message). `order` ranks backends and cameras: higher is on top (a
// camera's order, or `-inf` for the window itself).
pub struct PointerHits {
pub:
	pointer PointerId
	picks   []EntityHit
	order   f32
}

// RayId is a camera and pointer pair (Bevy's `RayId`).
pub struct RayId {
pub:
	camera  ecs.Entity
	pointer PointerId
}

// RayEntry is one ray of `RayMap`.
pub struct RayEntry {
pub:
	id  RayId
	ray shape.Ray3d
}

// RayMap holds the ray from each active camera through each pointer that
// lies inside its viewport (Bevy's `RayMap`), for ray-casting backends.
pub struct RayMap {
pub mut:
	map []RayEntry
}

// get returns the ray of `camera` and `pointer`.
pub fn (r &RayMap) get(cam ecs.Entity, pointer PointerId) ?shape.Ray3d {
	for e in r.map {
		if e.id.camera == cam && e.id.pointer == pointer {
			return e.ray
		}
	}
	return none
}

// primary_window returns the entity of the primary window.
pub fn primary_window(w &ecs.World) ?ecs.Entity {
	pid := w.component_id[window.PrimaryWindow]()?
	for e in w.entities_with_id(pid) {
		return e
	}
	return none
}

// make_ray returns the ray of `cam` through the pointer, if the pointer is in
// its viewport (Bevy's `ray::make_ray`).
pub fn make_ray(primary ?ecs.Entity, cam &camera.Camera, target &camera.RenderTarget, cam_transform &transform.GlobalTransform, loc &PointerLocation) ?shape.Ray3d {
	l := loc.location?
	if !l.is_in_viewport(cam, target, primary) {
		return none
	}
	return cam.viewport_to_world(cam_transform, l.position) or { return none }
}

// RayMapRepopulate rebuilds `RayMap` every frame (Bevy's
// `RayMap::repopulate`).
pub struct RayMapRepopulate {
mut:
	world ecs.WorldAccess
}

fn (mut s RayMapRepopulate) run() ! {
	mut w := s.world.get_mut()
	mut rays := []RayEntry{}
	primary := primary_window(w)
	cam_cid := w.component_id[camera.Camera]()
	pid_cid := w.component_id[PointerId]()
	if cc := cam_cid {
		if pc := pid_cid {
			for ce in w.entities_with_id(cc) {
				cam := w.get[camera.Camera](ce) or { continue }
				if !cam.is_active {
					continue
				}
				target := w.get[camera.RenderTarget](ce) or { continue }
				tf := w.get[transform.GlobalTransform](ce) or { continue }
				for pe in w.entities_with_id(pc) {
					id := *(w.get[PointerId](pe) or { continue })
					loc := w.get[PointerLocation](pe) or { continue }
					if ray := make_ray(primary, cam, target, tf, loc) {
						rays << RayEntry{RayId{ce, id}, ray}
					}
				}
			}
		}
	}
	mut m := w.resource_mut[RayMap]()
	m.get_mut().map = rays
}

// UpdateWindowHits makes each window a hit target behind everything else,
// for every pointer over it (Bevy's `window::update_window_hits`).
pub struct UpdateWindowHits {
mut:
	world ecs.WorldAccess
}

fn (mut s UpdateWindowHits) run() ! {
	mut w := s.world.get_mut()
	settings := w.get_resource[PickingSettings]() or { return }
	if !settings.is_enabled || !settings.is_window_picking_enabled {
		return
	}
	rays := (w.get_resource[RayMap]() or { return }).map.clone()
	pointer_map := w.get_resource[PointerMap]() or { return }
	mut out := []PointerHits{}
	for r in rays {
		pe := pointer_map.get_entity(r.id.pointer) or { continue }
		loc := w.get[PointerLocation](pe) or { continue }
		l := loc.location or { continue }
		if l.target.kind != .window {
			continue
		}
		hit := hit_data(r.id.camera, 0, math.vec3(l.position.x, l.position.y, 0), none)
		out << PointerHits{
			pointer: r.id.pointer
			picks:   [EntityHit{l.target.window, hit}]
			order:   math.f32_neg_infinity
		}
	}
	for h in out {
		w.write_message(h)
	}
}
