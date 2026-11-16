module sprite_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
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

struct SyncSpriteInstances {
mut:
	world ecs.WorldAccess
}

fn (mut s SyncSpriteInstances) run() ! {
	mut w := s.world.get_mut()
	batch_id := w.register_component[SpriteInstances]()
	tile_id := w.register_component[TilemapChunk]()
	draws_id := w.register_component[InstanceDraws]()
	mut owners := w.entities_with_id(batch_id)
	for e in w.entities_with_id(tile_id) {
		if e !in owners {
			owners << e
		}
	}
	for e in owners {
		mut values := []SpriteInstance{}
		if p := w.get_by_id(e, batch_id) {
			values = unsafe { &SpriteInstances(p) }.instances.clone()
		} else if p := w.get_by_id(e, tile_id) {
			chunk := unsafe { *(&TilemapChunk(p)) }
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
		for children.len > values.len {
			w.despawn(children.pop())
		}
		for i, value in values {
			if i >= children.len {
				child := w.spawn(value.sprite)
				w.insert(child, ecs.ChildOf{ parent: e })!
				children << child
			}
			w.insert(children[i], value.sprite)!
			w.insert(children[i], value.transform)!
			sync_draw_settings(mut w, e, children[i])!
		}
		w.insert(e, InstanceDraws{children})!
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

fn install_sprite_instances(mut a app.App) {
	// update precedes transform propagation in PostUpdate.
	a.add_systems(app.post_update, ecs.system(SyncSpriteInstances{})
		.before(ecs.system_set[SyncSprites]())
		.before(ecs.set(transform.TransformSystems.propagate)))
}
