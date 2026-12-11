module sprite_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.sprite
import volery.pkg.transform

// The text-facing CPU instance input. Retained child draws share cached
// geometry/materials and are instanced by canonical sorted-phase batching;
// no parallel device, mesh ABI or renderer is introduced.
pub struct SpriteInstance {
pub:
	sprite    sprite.Sprite
	transform transform.Transform
}

pub struct SpriteInstances {
pub mut:
	instances []SpriteInstance
}

// required supplies the transform and inherited visibility of the list owner.
pub fn (s SpriteInstances) required() []ecs.Required {
	return [ecs.require(transform.Transform{}), ecs.require(camera.Visibility.inherited)]
}

// Child handles are not asset ownership. ChildOf owns entity lifetimes.
struct InstanceDraws {
	children []ecs.Entity
}

// SyncSpriteInstances keeps one child sprite per instance. Like Bevy's
// change-detection-driven extraction, it only rebuilds an owner whose
// instance list, chunk, image set or draw settings changed since its last
// run, and only writes children whose sprite or transform differs from what
// it wrote before, so unchanged tiles keep their change ticks and the
// systems after it (SyncSprites, transform propagation) skip them.
struct SyncSpriteInstances {
mut:
	world ecs.WorldAccess
	last  u32
	ran   bool
	// written holds, per owner, the instances last written to its children,
	// and chunks the chunk they came from.
	written map[u64][]SpriteInstance
	chunks  map[u64]ChunkSeen
}

// ChunkSeen is what a chunk's children were built from. `image_revision`
// is the image asset's revision (0 while it is not loaded): the server
// inserts loaded and reloaded images without marking `Assets[Image]`
// changed, so the resource's change tick does not show them.
struct ChunkSeen {
	revision       u64
	image          asset.AssetId[image.Image]
	image_revision u64
	columns        int
	rows           int
	tile_size      math.Vec2
}

fn chunk_seen(c &TilemapChunk, images ?&asset.Assets[image.Image]) ChunkSeen {
	mut image_revision := u64(0)
	if im := images {
		image_revision = im.revision(c.image.id) or { u64(0) }
	}
	return ChunkSeen{c.revision, c.image.id, image_revision, c.columns, c.rows, c.tile_size}
}

fn (mut s SyncSpriteInstances) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	first := !s.ran
	s.ran = true
	s.last = this
	batch_id := w.register_component[SpriteInstances]()
	tile_id := w.register_component[TilemapChunk]()
	draws_id := w.register_component[InstanceDraws]()
	layers_id := w.register_component[camera.RenderLayers]()
	nfc_id := w.register_component[camera.NoFrustumCulling]()
	mut images_changed := first
	if t := w.resource_ticks[asset.Assets[image.Image]]() {
		images_changed = images_changed || t.is_changed(last, this)
	}
	mut settings_removed := map[u64]bool{}
	for e in w.removed[camera.RenderLayers]() {
		settings_removed[e.to_bits()] = true
	}
	for e in w.removed[camera.NoFrustumCulling]() {
		settings_removed[e.to_bits()] = true
	}
	mut owners := w.entities_with_id(batch_id)
	for e in w.entities_with_id(tile_id) {
		if e !in owners {
			owners << e
		}
	}
	mut live := map[u64]bool{}
	for e in owners {
		key := e.to_bits()
		live[key] = true
		has_draws := if _ := w.get_by_id(e, draws_id) { true } else { false }
		settings_dirty := first || key in settings_removed
			|| changed_since(w, e, layers_id, last, this)
			|| changed_since(w, e, nfc_id, last, this)
		is_tile := if _ := w.get_by_id(e, batch_id) { false } else { true }
		// A chunk marked changed only counts when its tiles, layout or
		// image did: mutable query access marks it every frame. A chunk
		// whose image is not loaded yet is retried every frame.
		mut chunk_dirty := false
		if is_tile {
			if p := w.get_by_id(e, tile_id) {
				seen := s.chunks[key] or { ChunkSeen{} }
				now := chunk_seen(unsafe { &TilemapChunk(p) }, w.get_resource[asset.Assets[image.Image]]())
				chunk_dirty = now.image_revision == 0 || now != seen
			}
		}
		dirty := !has_draws || key !in s.written || settings_dirty || chunk_dirty
			|| changed_since(w, e, batch_id, last, this) || (is_tile && images_changed)
		if !dirty {
			continue
		}
		mut values := []SpriteInstance{}
		if p := w.get_by_id(e, batch_id) {
			values = unsafe { &SpriteInstances(p) }.instances.clone()
		} else if p := w.get_by_id(e, tile_id) {
			chunk := unsafe { *(&TilemapChunk(p)) }
			s.chunks[key] = chunk_seen(&chunk, w.get_resource[asset.Assets[image.Image]]())
			if images := w.get_resource[asset.Assets[image.Image]]() {
				if im := images.get(chunk.image.id) {
					if _ := chunk.validate_image_size(im.size()) {
						values = chunk.sprite_instances() or { []SpriteInstance{} }
					}
				}
			}
		}
		mut children := []ecs.Entity{}
		if p := w.get_by_id(e, draws_id) {
			children = unsafe { &InstanceDraws(p) }.children.clone()
		}
		old := s.written[key] or { []SpriteInstance{} }
		for children.len > values.len {
			w.despawn(children.pop())
		}
		for i, value in values {
			fresh := i >= children.len
			if fresh {
				child := w.spawn(value.sprite)
				w.insert(child, ecs.ChildOf{ parent: e })!
				children << child
			}
			if fresh || i >= old.len || old[i].sprite != value.sprite {
				w.insert(children[i], value.sprite)!
			}
			if fresh || i >= old.len || old[i].transform != value.transform {
				w.insert(children[i], value.transform)!
			}
			if fresh || settings_dirty {
				sync_draw_settings(mut w, e, children[i])!
			}
		}
		if !has_draws || children.len != old.len || values.len != old.len {
			w.insert(e, InstanceDraws{children})!
		}
		s.written[key] = values
	}
	for key, _ in s.written.clone() {
		if key !in live {
			s.written.delete(key)
			s.chunks.delete(key)
		}
	}
	for e in w.entities_with_id(draws_id) {
		if e in owners {
			continue
		}
		p := w.get_by_id(e, draws_id) or { continue }
		children := unsafe { &InstanceDraws(p) }.children.clone()
		for child in children {
			w.despawn(child)
		}
		w.remove[InstanceDraws](e)!
	}
}

// changed_since reports whether `e` has component `id` and it was added or
// changed after the system's last run.
fn changed_since(w &ecs.World, e ecs.Entity, id ecs.ComponentId, last u32, this u32) bool {
	t := w.ticks_by_id(e, id) or { return false }
	return t.is_changed(last, this)
}

fn install_sprite_instances(mut a app.App) {
	// update precedes transform propagation in PostUpdate.
	a.add_systems(app.post_update, ecs.system(SyncSpriteInstances{})
		.before(ecs.system_set[SyncSprites]())
		.before(ecs.set(transform.TransformSystems.propagate)))
}
