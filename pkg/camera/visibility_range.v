module camera

import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.transform

// Visibility ranges, also known as hierarchical levels of detail (Bevy's
// `bevy_camera::visibility::range`, 0.20.1): entities are shown or hidden by
// their distance to each camera, with a dithered crossfade inside each
// margin (the render side is in pbr's mesh pipeline).

// DistanceRange is a half-open range of distances in world units, Bevy's
// `Range<f32>` (`start..end`).
pub struct DistanceRange {
pub:
	start f32
	end   f32
}

// VisibilityRange is the range of distances from the camera at which an
// entity is rendered (Bevy's `VisibilityRange`). Between `start_margin.start`
// and `start_margin.end` it fades in as the camera zooms out, between
// `end_margin.start` and `end_margin.end` it fades out. The end margin of a
// higher level of detail is usually the start margin of the next lower one,
// so the two crossfade. Not propagated to children: put it on every mesh of
// a level.
pub struct VisibilityRange {
pub:
	start_margin DistanceRange
	end_margin   DistanceRange
	// use_aabb measures the distance from the centre of the entity's `Aabb`
	// instead of its origin. The crossfade itself always uses the origin, as
	// in Bevy, so leave it off for crossfading levels.
	use_aabb bool
}

// VisibilityRange.abrupt is a range with no crossfade: the entity shows
// from `start` to `end` units away (Bevy's `VisibilityRange::abrupt`).
pub fn VisibilityRange.abrupt(start f32, end f32) VisibilityRange {
	return VisibilityRange{
		start_margin: DistanceRange{start, start}
		end_margin:   DistanceRange{end, end}
	}
}

// is_abrupt reports whether neither transition crossfades.
pub fn (r &VisibilityRange) is_abrupt() bool {
	return r.start_margin.start == r.start_margin.end && r.end_margin.start == r.end_margin.end
}

// is_visible_at_all reports whether the entity is visible at all, even
// fully dithered, from `camera_distance` units away.
pub fn (r &VisibilityRange) is_visible_at_all(camera_distance f32) bool {
	return camera_distance >= r.start_margin.start && camera_distance < r.end_margin.end
}

// is_culled is `!is_visible_at_all`.
pub fn (r &VisibilityRange) is_culled(camera_distance f32) bool {
	return !r.is_visible_at_all(camera_distance)
}

// position returns the world-space point distances are measured from: the
// origin, or the centre of `aabb` with `use_aabb`.
pub fn (r &VisibilityRange) position(gt &transform.GlobalTransform, aabb ?Aabb) math.Vec3A {
	if r.use_aabb {
		if b := aabb {
			return gt.affine.transform_point3a(b.center)
		}
	}
	return gt.affine.translation
}

// VisibleEntityRanges records which entities with a `VisibilityRange` are
// in range of which views (Bevy's `VisibleEntityRanges`): a bit per view,
// at most 32 views. It does not include frustum culling.
pub struct VisibleEntityRanges {
mut:
	views    map[u64]u8
	entities map[u64]u32
}

fn (mut r VisibleEntityRanges) clear() {
	r.views.clear()
	r.entities.clear()
}

// entity_is_in_range_of_view reports whether `entity`, which has a
// `VisibilityRange`, is in range of `view`; false for entities without one.
pub fn (r &VisibleEntityRanges) entity_is_in_range_of_view(entity ecs.Entity, view ecs.Entity) bool {
	mask := r.entities[entity.to_bits()] or { return false }
	index := r.views[view.to_bits()] or { return false }
	return mask & (u32(1) << index) != 0
}

// CheckVisibilityRanges checks every entity with a `VisibilityRange`
// against every camera (Bevy's `check_visibility_ranges`); it runs before
// `CheckVisibility`, which hides the entities out of range.
pub struct CheckVisibilityRanges {
mut:
	world ecs.WorldAccess
}

fn (mut s CheckVisibilityRanges) run() ! {
	mut w := s.world.get_mut()
	vr_id := w.register_component[VisibilityRange]()
	cam_id := w.register_component[Camera]()
	gt_id := w.register_component[transform.GlobalTransform]()
	aabb_id := w.register_component[Aabb]()
	ncc_id := w.register_component[NoCpuCulling]()
	mut res := w.get_resource_mut[VisibleEntityRanges]() or { return }
	mut ranges := res.bypass()
	ranges.clear()
	// Early out when the feature is not in use.
	if w.entities_with_id(vr_id).len == 0 {
		return
	}
	mut views := []math.Vec3A{}
	for view in w.entities_with_id(cam_id) {
		if views.len == 32 {
			break
		}
		gp := w.get_by_id(view, gt_id) or { continue }
		ranges.views[view.to_bits()] = u8(views.len)
		views << unsafe { &transform.GlobalTransform(gp) }.affine.translation
	}
	for e in w.entities_with_id(vr_id) {
		if _ := w.get_by_id(e, ncc_id) {
			continue
		}
		gp := w.get_by_id(e, gt_id) or { continue }
		rp := w.get_by_id(e, vr_id) or { continue }
		r := unsafe { &VisibilityRange(rp) }
		aabb := if ap := w.get_by_id(e, aabb_id) {
			?Aabb(*unsafe { &Aabb(ap) })
		} else {
			?Aabb(none)
		}
		position := r.position(unsafe { &transform.GlobalTransform(gp) }, aabb)
		mut mask := u32(0)
		for i, view_position in views {
			if r.is_visible_at_all((view_position - position).length()) {
				mask |= u32(1) << i
			}
		}
		// Entities out of range of every view have no entry.
		if mask != 0 {
			ranges.entities[e.to_bits()] = mask
		}
	}
}
