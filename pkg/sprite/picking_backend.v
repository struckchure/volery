module sprite

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.log
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.transform

// The sprite picking backend, ported from Bevy 0.20
// `bevy_sprite/src/picking_backend.rs`. For each pointer ray of an orthographic
// camera it intersects the sprites front to back (by z) in their own plane and
// reports those under the pointer, testing the texel's alpha by default. Only
// sprites with `picking.Pickable` are picked, as in Bevy.

// SpritePickingCamera marks a camera whose sprites are pickable when
// `SpritePickingSettings.require_markers` is set (Bevy's `SpritePickingCamera`).
pub struct SpritePickingCamera {}

// SpritePickingModeKind is how a sprite is hit (Bevy's `SpritePickingMode`).
pub enum SpritePickingModeKind {
	bounding_box
	alpha_threshold
}

// SpritePickingSettings (Bevy's `SpritePickingSettings`): the default tests the
// texel's alpha against 0.1.
pub struct SpritePickingSettings {
pub mut:
	require_markers bool
	picking_mode    SpritePickingModeKind = .alpha_threshold
	alpha_cutoff    f32                   = 0.1
}

// SpritePickingPlugin adds the sprite backend (Bevy's `SpritePickingPlugin`).
pub struct SpritePickingPlugin {}

// build adds the settings and the backend system.
pub fn (p SpritePickingPlugin) build(mut a app.App) {
	a.init_resource[SpritePickingSettings]()
	a.add_systems(app.pre_update, ecs.system(SpritePickingSystem{}).in_set(ecs.set(picking.PickingSystems.backend)))
}

// SpritePickingSystem is Bevy's `sprite_picking`.
pub struct SpritePickingSystem {
mut:
	world ecs.WorldAccess
}

fn (mut s SpritePickingSystem) run() ! {
	mut w := s.world.get_mut()
	for h in sprite_picking(w) {
		w.write_message(h)
	}
}

struct PickSprite {
	entity   ecs.Entity
	sprite   &Sprite
	tf       &transform.GlobalTransform
	pickable picking.Pickable
	layers   camera.RenderLayers
}

// sprite_picking returns the sprites' `PointerHits` for this frame.
pub fn sprite_picking(w &ecs.World) []picking.PointerHits {
	settings := w.get_resource[SpritePickingSettings]() or { return [] }
	ray_map := w.get_resource[picking.RayMap]() or { return [] }
	if ray_map.map.len == 0 {
		return []
	}
	sprite_cid := w.component_id[Sprite]() or { return [] }
	pick_cid := w.component_id[picking.Pickable]() or { return [] }
	images := w.get_resource[asset.Assets[image.Image]]()
	layouts := w.get_resource[asset.Assets[image.TextureAtlasLayout]]()
	mut sprites := []PickSprite{}
	for e in w.entities_with_id(sprite_cid) {
		if w.get_by_id(e, pick_cid) == none {
			continue
		}
		tf := w.get[transform.GlobalTransform](e) or { continue }
		if tf.affine.is_nan() {
			continue
		}
		vis := w.get[camera.ViewVisibility](e) or { continue }
		if !vis.get() {
			continue
		}
		sprites << PickSprite{
			entity:   e
			sprite:   w.get[Sprite](e) or { continue }
			tf:       tf
			pickable: *(w.get[picking.Pickable](e) or { continue })
			layers:   if l := w.get[camera.RenderLayers](e) { *l } else { camera.RenderLayers{} }
		}
	}
	// Front to back: highest z first (stable, as Bevy's radsort).
	sprites.sort_with_compare(fn (a &PickSprite, b &PickSprite) int {
		az := a.tf.translation().z
		bz := b.tf.translation().z
		return if az > bz {
			-1
		} else if az < bz {
			1
		} else {
			0
		}
	})
	primary := picking.primary_window(w)
	pointer_map := w.get_resource[picking.PointerMap]() or { return [] }
	mut out := []picking.PointerHits{}
	for entry in ray_map.map {
		cam_e := entry.id.camera
		cam := w.get[camera.Camera](cam_e) or { continue }
		proj := w.get[camera.Projection](cam_e) or { continue }
		if proj.kind != .orthographic {
			continue
		}
		if settings.require_markers && w.get[SpritePickingCamera](cam_e) == none {
			continue
		}
		if !cam.is_active {
			continue
		}
		pe := pointer_map.get_entity(entry.id.pointer) or { continue }
		pl := w.get[picking.PointerLocation](pe) or { continue }
		loc := pl.location or { continue }
		rt := w.get[camera.RenderTarget](cam_e) or { continue }
		t := picking.normalize_render_target(rt, primary) or { continue }
		if t != loc.target {
			continue
		}
		if vr := cam.logical_viewport_rect() {
			if !vr.contains(loc.position) {
				continue
			}
		}
		cam_tf := w.get[transform.GlobalTransform](cam_e) or { continue }
		cam_layers := if l := w.get[camera.RenderLayers](cam_e) {
			*l
		} else {
			camera.RenderLayers{}
		}
		ortho := proj.orthographic
		ray := entry.ray
		ray_end := ray.origin + ray.direction.as_vec3().mul_scalar(ortho.far - ortho.near)
		cam_inverse := cam_tf.affine.inverse()
		mut picks := []picking.EntityHit{}
		for sp in sprites {
			if !cam_layers.intersects(&sp.layers) {
				continue
			}
			to_sprite := sp.tf.affine.inverse()
			start := to_sprite.transform_point3(ray.origin)
			end := to_sprite.transform_point3(ray_end)
			if start.z == end.z {
				continue
			}
			f := (0 - start.z) / (end.z - start.z)
			if f < 0 || f > 1 {
				continue
			}
			p := start + (end - start).mul_scalar(f)
			local := math.vec2(p.x, p.y)
			image_ref := if imgs := images { imgs.get_handle(sp.sprite.image) } else { none }
			layout_ref := if l := layouts {
				if atlas := sp.sprite.texture_atlas { l.get_handle(atlas.layout) } else { none }
			} else {
				none
			}
			pixel, inside := sp.sprite.compute_pixel_space_point(local, image_ref, layout_ref)
			if !inside {
				continue
			}
			mut valid := true
			if settings.picking_mode == .alpha_threshold {
				if img := image_ref {
					alpha := img.pixel_alpha(u32(pixel.x), u32(pixel.y)) or {
						log.target('volery_sprite').warn('sprite picking: no texel at ${pixel} on entity ${sp.entity}')
						-1
					}
					valid = alpha > settings.alpha_cutoff
				}
			}
			if !valid {
				continue
			}
			hit_world := sp.tf.transform_point(math.vec3(local.x, local.y, 0))
			hit_cam := cam_inverse.transform_point3(hit_world)
			back := sp.tf.forward().mul_scalar(-1)
			picks << picking.EntityHit{sp.entity, picking.hit_data(cam_e, -ortho.near - hit_cam.z,
				hit_world, back)}
			if sp.pickable.should_block_lower {
				break
			}
		}
		out << picking.PointerHits{
			pointer: entry.id.pointer
			picks:   picks
			order:   f32(cam.order)
		}
	}
	return out
}

// compute_pixel_space_point maps a point in the sprite's local plane to texel
// coordinates of its texture (Bevy's `Sprite::compute_pixel_space_point`). The
// bool is Bevy's `Ok`: false when the point falls outside the texture rect (the
// point is still returned) or the sprite has no size.
pub fn (s &Sprite) compute_pixel_space_point(point math.Vec2, img ?&image.Image, layout ?&image.TextureAtlasLayout) (math.Vec2, bool) {
	image_size := if i := img { i.size() } else { math.vec2(1, 1) }
	mut atlas_rect := ?math.Rect(none)
	if atlas := s.texture_atlas {
		if l := layout {
			if atlas.index >= 0 && atlas.index < l.textures.len {
				r := l.textures[atlas.index]
				atlas_rect = math.Rect{math.vec2(f32(r[0]), f32(r[1])), math.vec2(f32(r[2]), f32(r[3]))}
			}
		}
	}
	mut texture_rect := math.Rect{math.vec2(0, 0), image_size}
	if ar := atlas_rect {
		texture_rect = ar
		if sr := s.rect {
			texture_rect = math.Rect{sr.min + ar.min, sr.max + ar.min}
		}
	} else if sr := s.rect {
		texture_rect = sr
	}
	sprite_size := s.custom_size or { texture_rect.size() }
	center := math.vec2(-s.anchor.value.x * sprite_size.x, -s.anchor.value.y * sprite_size.y)
	mut rel := point - center
	if s.flip_x {
		rel.x = -rel.x
	}
	if !s.flip_y {
		rel.y = -rel.y
	}
	if sprite_size.x == 0 || sprite_size.y == 0 {
		return rel, false
	}
	ts := texture_rect.size()
	in_texture := math.vec2(rel.x * ts.x / sprite_size.x, rel.y * ts.y / sprite_size.y) +
		texture_rect.center()
	return in_texture, texture_rect.contains(in_texture)
}
