// Retained atlas-quad batch API adapted from frozen Phase 6 algorithms.
// This adapter owns its data types; no legacy render types are imported.
module sprite_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.sprite
import volery.pkg.transform

pub struct QuadInstance {
pub:
	local_from_instance math.Mat4        = math.mat4_identity
	uv_rect             math.Vec4        = math.Vec4{0, 0, 1, 1}
	tint                color.LinearRgba = color.LinearRgba{1, 1, 1, 1}
}

pub struct InstanceSprites {
pub:
	image asset.Handle[image.Image]
mut:
	items    []QuadInstance
	revision u64 = 1
}

// InstanceSprites.new creates an empty retained atlas-quad batch for one image.
pub fn InstanceSprites.new(texture asset.Handle[image.Image]) InstanceSprites {
	return InstanceSprites{ image: texture }
}

fn validate_quad_instance(item QuadInstance) ! {
	t := item.tint
	if !item.local_from_instance.is_finite() || !item.uv_rect.is_finite()
		|| !math.Vec4{t.red, t.green, t.blue, t.alpha}.is_finite()
		|| item.local_from_instance.row(3) != math.Vec4{0, 0, 0, 1} {
		return error('instance sprites: finite affine transforms, UVs and tints required')
	}
	for p in [math.Vec3{}, math.Vec3{1, 0, 0}, math.Vec3{1, 1, 0}, math.Vec3{0, 1, 0}] {
		if !item.local_from_instance.transform_point3(p).is_finite() {
			return error('instance sprites: transformed bounds must be finite')
		}
	}
}

// replace validates every quad before copying the input, leaving the batch
// unchanged on failure. Identical replacements do not advance its revision.
pub fn (mut batch InstanceSprites) replace(items []QuadInstance) ! {
	if items.len > 1000000 {
		return error('instance sprites: at most 1000000 instances per batch')
	}
	for item in items {
		validate_quad_instance(item)!
	}
	if batch.items != items {
		batch.items = items.clone()
		batch.revision++
	}
}

// set validates and replaces one existing quad without changing painter order.
pub fn (mut batch InstanceSprites) set(index int, item QuadInstance) ! {
	if index < 0 || index >= batch.items.len {
		return error('instance sprites: index out of bounds')
	}
	validate_quad_instance(item)!
	if batch.items[index] != item {
		batch.items[index] = item
		batch.revision++
	}
}

// remove deletes one quad while preserving the remaining quads' relative order.
pub fn (mut batch InstanceSprites) remove(index int) ! {
	if index < 0 || index >= batch.items.len {
		return error('instance sprites: index out of bounds')
	}
	batch.items.delete(index)
	batch.revision++
}

// instances returns a detached snapshot in the batch's painter order.
pub fn (batch InstanceSprites) instances() []QuadInstance {
	return batch.items.clone()
}

// geometry_revision returns the local edit counter, excluding no-op writes.
pub fn (batch InstanceSprites) geometry_revision() u64 {
	return batch.revision
}

// bounds encloses all transformed unit-quad corners, or returns none when empty.
pub fn (batch InstanceSprites) bounds() ?camera.Aabb {
	if batch.items.len == 0 {
		return none
	}
	mut low := batch.items[0].local_from_instance.transform_point3(math.Vec3{})
	mut high := low
	for item in batch.items {
		for p in [math.Vec3{}, math.Vec3{1, 0, 0}, math.Vec3{1, 1, 0}, math.Vec3{0, 1, 0}] {
			q := item.local_from_instance.transform_point3(p)
			low = low.min(q)
			high = high.max(q)
		}
	}
	return camera.Aabb.from_min_max(low, high)
}

// required supplies the transform and inherited visibility of the batch owner.
pub fn (batch InstanceSprites) required() []ecs.Required {
	return [ecs.require(transform.Transform{}), ecs.require(camera.Visibility.inherited)]
}

struct QuadAffine {
	local math.Affine3A
}

struct QuadDraws {
	children []ecs.Entity
}

struct SyncQuadInstances {
mut:
	world ecs.WorldAccess
}

fn (mut s SyncQuadInstances) run() ! {
	mut w := s.world.get_mut()
	id := w.register_component[InstanceSprites]()
	draw_id := w.register_component[QuadDraws]()
	images := w.get_resource[asset.Assets[image.Image]]() or { return }
	mut live := map[u64]bool{}
	for e in w.entities_with_id(id) {
		p := w.get_by_id(e, id) or { continue }
		batch := unsafe { *(&InstanceSprites(p)) }
		mut children := []ecs.Entity{}
		if dp := w.get_by_id(e, draw_id) {
			children = unsafe { &QuadDraws(dp) }.children.clone()
		}
		mut count := 0
		if im := images.get(batch.image.id) {
			count = batch.items.len
			for i, item in batch.items {
				r := item.uv_rect
				x0, x1 := if r.x < r.z { r.x } else { r.z }, if r.x < r.z { r.z } else { r.x }
				y0, y1 := if r.y < r.w { r.y } else { r.w }, if r.y < r.w { r.w } else { r.y }
				sp := sprite.Sprite{
					image:       batch.image
					rect:        math.rect(x0 * f32(im.width), y0 * f32(im.height),
						x1 * f32(im.width), y1 * f32(im.height))
					custom_size: math.Vec2{1, 1}
					anchor:      sprite.anchor_bottom_left
					flip_x:      r.x > r.z
					// UV endpoints are top-left/bottom-right image coordinates.
					flip_y:      r.y > r.w
					color:       color.linear_rgba(item.tint.red, item.tint.green, item.tint.blue, item.tint.alpha)
				}
				if i >= children.len {
					child := w.spawn(sp)
					w.insert(child, ecs.ChildOf{ parent: e })!
					children << child
				}
				w.insert(children[i], sp)!
				w.insert(children[i], QuadAffine{math.affine3a_from_mat4(item.local_from_instance)})!
				sync_draw_settings(mut w, e, children[i])!
			}
		}
		for children.len > count {
			w.despawn(children.pop())
		}
		w.insert(e, QuadDraws{children})!
		live[e.to_bits()] = true
	}
	for e in w.entities_with_id(draw_id) {
		if e.to_bits() in live {
			continue
		}
		dp := w.get_by_id(e, draw_id) or { continue }
		children := unsafe { &QuadDraws(dp) }.children.clone()
		for child in children {
			w.despawn(child)
		}
		w.remove[QuadDraws](e)!
	}
}

// Preserve arbitrary finite affine transforms (including shear), rather than
// decomposing them through TRS. Apply before visibility and extraction.
struct ApplyQuadAffines {
mut:
	world ecs.WorldAccess
}

fn (mut s ApplyQuadAffines) run() ! {
	mut w := s.world.get_mut()
	id := w.register_component[QuadAffine]()
	parent_id := w.register_component[ecs.ChildOf]()
	gt_id := w.register_component[transform.GlobalTransform]()
	draw_id := w.register_component[SpriteDraw]()
	for e in w.entities_with_id(id) {
		p := w.get_by_id(e, id) or { continue }
		local := unsafe { &QuadAffine(p) }.local
		pp := w.get_by_id(e, parent_id) or { continue }
		parent := unsafe { &ecs.ChildOf(pp) }.parent
		gp := w.get_by_id(parent, gt_id) or { continue }
		pose := unsafe { &transform.GlobalTransform(gp) }.affine * local
		w.insert(e, transform.GlobalTransform{ affine: pose })!
		if dp := w.get_by_id(e, draw_id) {
			child := unsafe { &SpriteDraw(dp) }.child
			t := w.get[transform.Transform](child) or { continue }
			draw_pose := pose * t.compute_affine()
			w.insert(child, transform.GlobalTransform{ affine: draw_pose })!
			wire_id := w.register_component[WireframeDraw]()
			if wp := w.get_by_id(child, wire_id) {
				wire_child := unsafe { &WireframeDraw(wp) }.child
				w.insert(wire_child, transform.GlobalTransform{ affine: draw_pose })!
			}
		}
	}
}

pub struct InstanceSpritePlugin {}

// build installs the canonical sprite adapter used by retained atlas quads.
pub fn (p InstanceSpritePlugin) build(mut a app.App) {
	if !a.is_plugin_added[SpriteRenderPlugin]() {
		a.add_plugins(SpriteRenderPlugin{})
	}
}

fn install_quad_instances(mut a app.App) {
	a.add_systems(app.post_update, ecs.system(SyncQuadInstances{})
		.before(ecs.system_set[SyncSprites]())
		.before(ecs.set(transform.TransformSystems.propagate)))
	a.add_systems(app.post_update, ecs.system(ApplyQuadAffines{})
		.after(ecs.set(transform.TransformSystems.propagate))
		.before(ecs.set(camera.VisibilitySystems.check_visibility)))
}
