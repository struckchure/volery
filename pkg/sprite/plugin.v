// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module sprite

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math

// CPU bounds integration only; add TransformPlugin and CameraPlugin for culling.
pub struct SpritePlugin {}

// build initializes asset stores and schedules local bounds before camera culling.
pub fn (p SpritePlugin) build(mut a app.App) {
	if !a.world().contains_resource[asset.AssetServer]() {
		a.add_plugins(asset.AssetPlugin{})
	}
	asset.init_asset[image.Image](mut a)
	asset.init_asset[image.TextureAtlasLayout](mut a)
	a.add_systems(app.post_update, ecs.system(CalculateSpriteBounds{}).in_set(ecs.set(camera.VisibilitySystems.calculate_bounds)))
	a.configure_sets(app.post_update, ecs.set(camera.VisibilitySystems.calculate_bounds).before(ecs.set(camera.VisibilitySystems.check_visibility)))
	mut w := a.world_mut()
	mut hooks := w.register_component_hooks[sprite.Sprite]()
	previous := hooks.on_add
	hooks.on_add = fn [previous] (mut world ecs.DeferredWorld, context ecs.HookContext) {
		if callback := previous {
			callback(mut world, context)
		}
		camera.add_visibility_class[sprite.Sprite](mut world, context)
	}
}

// Re-resolve assets each frame for late loads, edits and removal. Unresolved
// sizes remove stale bounds. NoFrustumCulling opts out of this Aabb ownership.
pub struct CalculateSpriteBounds {
mut:
	world ecs.WorldAccess
}

fn (mut s CalculateSpriteBounds) run() ! {
	mut w := s.world.get_mut()
	s_id := w.register_component[sprite.Sprite]()
	a_id := w.register_component[camera.Aabb]()
	nfc_id := w.register_component[camera.NoFrustumCulling]()
	class_id := w.register_component[camera.VisibilityClass]()
	sprite_class := camera.visibility_class_id[sprite.Sprite]()
	images := w.get_resource[asset.Assets[image.Image]]()
	layouts := w.get_resource[asset.Assets[image.TextureAtlasLayout]]()
	for e in w.entities_with_id(s_id) {
		if value := w.get_by_id(e, class_id) {
			existing := unsafe { &camera.VisibilityClass(value) }
			if sprite_class !in existing.ids {
				mut ids := existing.ids.clone()
				ids << sprite_class
				w.insert(e, camera.VisibilityClass{ ids: ids })!
			}
		} else {
			w.insert(e, camera.VisibilityClass{ ids: [sprite_class] })!
		}
		if _ := w.get_by_id(e, nfc_id) {
			continue
		}
		sp := w.get_by_id(e, s_id) or { continue }
		sprite := unsafe { *(&Sprite(sp)) }
		mut size := ?math.Vec2(none)
		mut layout := ?image.TextureAtlasLayout(none)
		if ims := images {
			if im := ims.get(sprite.image.id) {
				size = im.size()
			}
		}
		if atlas := sprite.texture_atlas {
			if ls := layouts {
				if l := ls.get(atlas.layout.id) {
					layout = *l
				}
			}
		}
		r := calculate_bounds_2d(sprite, size, layout) or {
			if _ := w.get_by_id(e, a_id) {
				w.remove[camera.Aabb](e)!
			}
			continue
		}
		// Half-before-add avoids overflow for large finite rectangles.
		box := camera.Aabb{
			center:       math.vec3a(r.min.x * 0.5 + r.max.x * 0.5, r.min.y * 0.5 + r.max.y * 0.5, 0)
			half_extents: math.vec3a(r.max.x * 0.5 - r.min.x * 0.5, r.max.y * 0.5 - r.min.y * 0.5, 0)
		}
		if old := w.get_by_id(e, a_id) {
			if unsafe { *(&camera.Aabb(old)) } == box {
				continue
			}
		}
		w.insert(e, box)!
	}
}
