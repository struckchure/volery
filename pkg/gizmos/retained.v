// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module gizmos

import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.shape
import volery.pkg.transform

// Snapshot endpoints become asset-local positions; config is not baked in.
pub struct GizmoAsset {
pub:
	segments []GizmoSegment
	paths    []GizmoPath
}

// snapshot clones one group's geometry without baking its configuration.
pub fn (f &GizmoFrame) snapshot(group string) GizmoAsset {
	batch := f.groups[group] or { return GizmoAsset{} }
	return GizmoAsset{
		segments: batch.segments.clone()
		paths:    batch.paths.clone()
	}
}

// draw_asset replays paths that partition all segments in order, without empty ranges. Invalid
// data fails before emitting. There is no implicit Drop or renderer behavior.
pub fn (mut g Gizmos) draw_asset(data &GizmoAsset) {
	mut next := 0
	for path in data.paths {
		assert path.first == next && path.count > 0
		assert path.first <= data.segments.len - path.count
		next += path.count
	}
	assert next == data.segments.len
	for path in data.paths {
		segments := data.segments[path.first..path.first + path.count]
		g.append_path(segments, path.closed)
	}
}

pub struct Gizmo {
pub:
	asset        asset.Handle[GizmoAsset]
	config_group string       = default_group
	transform    math.Affine3 = math.affine3t_identity[f32]()
}

// required supplies an entity transform without replacing an existing one.
pub fn (instance Gizmo) required() []ecs.Required {
	return [ecs.require(transform.Transform{})]
}

// draw resolves and replays the asset, returning false if it is unavailable.
pub fn (instance &Gizmo) draw(mut g Gizmos, assets &asset.Assets[GizmoAsset]) bool {
	data := assets.get_handle(instance.asset) or { return false }
	mut context := g.with_group(instance.config_group).with_transform(g.transform * instance.transform)
	context.draw_asset(data)
	return true
}

pub struct ShowAabbGizmo {
pub:
	color        color.Color = color.color_white
	config_group string      = default_group
}

// required supplies the entity transform used for automatic bounds drawing.
pub fn (show ShowAabbGizmo) required() []ecs.Required {
	return [ecs.require(transform.Transform{})]
}

// draw emits explicit local bounds using this component's color and group.
pub fn (show &ShowAabbGizmo) draw(mut g Gizmos, bounds shape.Aabb3d) {
	mut context := g.with_group(show.config_group)
	context.aabb(bounds, show.color)
}

// Optional stores keep immediate and explicit Aabb drawing usable without
// AssetPlugin. Automatic instances apply GlobalTransform * asset-local transform.
pub struct DrawRetainedGizmos {
mut:
	world ecs.WorldAccess
}

// run emits loaded retained instances and opt-in bounds into the current frame.
pub fn (mut s DrawRetainedGizmos) run() ! {
	mut w := s.world.get_mut()
	mut frame_access := w.resource_mut[GizmoFrame]()
	mut frame := frame_access.get_mut()
	configs := w.resource[GizmoConfigStore]()
	mut g := new(mut frame, configs)
	gizmo_id := w.register_component[Gizmo]()
	show_id := w.register_component[ShowAabbGizmo]()
	if assets := w.get_resource[asset.Assets[GizmoAsset]]() {
		for e in w.entities_with_id(gizmo_id) {
			instance := w.get[Gizmo](e) or { continue }
			global := w.get[transform.GlobalTransform](e) or { continue }
			mut context := g.with_transform(global.affine.to_affine3())
			instance.draw(mut context, assets)
		}
	}
	meshes := w.get_resource[asset.Assets[mesh.Mesh]]()
	for e in w.entities_with_id(show_id) {
		show := w.get[ShowAabbGizmo](e) or { continue }
		global := w.get[transform.GlobalTransform](e) or { continue }
		mut context := g.with_transform(global.affine.to_affine3())
		if bounds := w.get[camera.Aabb](e) {
			show.draw(mut context, shape.Aabb3d{ min: bounds.min(), max: bounds.max() })
			continue
		}
		if store := meshes {
			mut handle := asset.Handle[mesh.Mesh]{}
			if m := w.get[mesh.Mesh3d](e) {
				handle = m.handle
			} else if m := w.get[mesh.Mesh2d](e) {
				handle = m.handle
			} else {
				continue
			}
			data := store.get_handle(handle) or { continue }
			bounds := camera.mesh_aabb(data) or { continue }
			show.draw(mut context, shape.Aabb3d{ min: bounds.min(), max: bounds.max() })
		}
	}
}
