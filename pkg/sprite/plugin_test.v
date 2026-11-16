// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module sprite

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.transform

fn test_app_resolves_refreshes_and_clears_sprite_bounds() {
	mut a := app.App.new()
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(camera.CameraPlugin{})
	a.add_plugins(SpritePlugin{})
	mut w := a.world_mut()
	mut images := asset.Assets[image.Image]{ store: w.resource[asset.Assets[image.Image]]().store }
	h := images.add(image.Image.new(20, 10, .r8_unorm))
	e := w.spawn(Sprite.from_image(h))
	assert w.get[transform.Transform](e) != none
	assert w.get[transform.GlobalTransform](e) != none
	assert w.get[camera.InheritedVisibility](e) != none
	assert w.get[camera.ViewVisibility](e) != none
	a.update()
	w = a.world_mut()
	assert w.get[camera.VisibilityClass](e)?.ids == [camera.visibility_class_id[Sprite]()]
	assert w.get[camera.InheritedVisibility](e)?.get()
	assert w.get[camera.Aabb](e)?.half_extents == math.vec3a(10, 5, 0)
	mut ims := asset.Assets[image.Image]{ store: w.resource[asset.Assets[image.Image]]().store }
	ims.insert(h.id, image.Image.new(40, 30, .r8_unorm))
	a.update()
	w = a.world_mut()
	assert w.get[camera.Aabb](e)?.half_extents == math.vec3a(20, 15, 0)
	mut removed := asset.Assets[image.Image]{ store: w.resource[asset.Assets[image.Image]]().store }
	removed.remove(h.id)?
	a.update()
	w = a.world_mut()
	assert w.get[camera.Aabb](e) == none
	w.insert(e, Sprite{ custom_size: math.Vec2{8, 4}, anchor: anchor_bottom_left })!
	a.update()
	assert a.world().get[camera.Aabb](e)?.center == math.vec3a(4, 2, 0)
}

fn test_app_atlas_late_load_edit_invalid_index_and_explicit_rect() {
	mut a := app.App.new()
	a.add_plugins(SpritePlugin{})
	mut w := a.world_mut()
	mut layouts := asset.Assets[image.TextureAtlasLayout]{ store: w.resource[asset.Assets[image.TextureAtlasLayout]]().store }
	h := layouts.add(image.TextureAtlasLayout{})
	e := w.spawn(Sprite{ texture_atlas: TextureAtlas{ layout: h, index: 1 } })
	a.update()
	assert a.world().get[camera.Aabb](e) == none
	w = a.world_mut()
	mut ls := asset.Assets[image.TextureAtlasLayout]{ store: w.resource[asset.Assets[image.TextureAtlasLayout]]().store }
	ls.insert(h.id, image.TextureAtlasLayout.from_grid([u32(6), 4]!, 2, 1, none, none))
	a.update()
	assert a.world().get[camera.Aabb](e)?.half_extents == math.vec3a(3, 2, 0)
	w = a.world_mut()
	mut edits := asset.Assets[image.TextureAtlasLayout]{ store: w.resource[asset.Assets[image.TextureAtlasLayout]]().store }
	mut l := edits.get_mut(h.id)?
	l.textures[1] = [u32(6), 0, 16, 8]!
	a.update()
	assert a.world().get[camera.Aabb](e)?.half_extents == math.vec3a(5, 4, 0)
	w = a.world_mut()
	w.insert(e, Sprite{ texture_atlas: TextureAtlas{ layout: h, index: -1 } })!
	a.update()
	assert a.world().get[camera.Aabb](e) == none
	w = a.world_mut()
	w.insert(e, Sprite{ rect: math.rect(1, 2, 7, 10) })!
	a.update()
	assert a.world().get[camera.Aabb](e)?.half_extents == math.vec3a(3, 4, 0)
}

fn test_app_camera_culls_sprites_after_bounds_and_transforms() {
	mut a := app.App.new()
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(camera.CameraPlugin{})
	a.add_plugins(SpritePlugin{})
	mut w := a.world_mut()
	mut images := asset.Assets[image.Image]{ store: w.resource[asset.Assets[image.Image]]().store }
	target := images.add(image.Image.new(20, 20, .rgba8_unorm))
	view := w.spawn(camera.Camera2d{})
	w.insert(view, camera.render_target_image(target))!
	e := w.spawn(Sprite{ custom_size: math.Vec2{2, 2} })
	a.update()
	assert a.world().get[camera.ViewVisibility](e)?.get()
	assert a.world().get[camera.VisibleEntities](view)?.get(camera.visibility_class_id[Sprite]()) == [e]
	w = a.world_mut()
	w.insert(e, transform.from_xyz(100, 0, 0))!
	a.update()
	assert !a.world().get[camera.ViewVisibility](e)?.get()
	w = a.world_mut()
	w.insert(e, camera.NoFrustumCulling{})!
	a.update()
	assert a.world().get[camera.ViewVisibility](e)?.get()
	w = a.world_mut()
	w.insert(e, camera.Visibility.hidden)!
	a.update()
	assert !a.world().get[camera.ViewVisibility](e)?.get()
}

fn test_no_frustum_culling_preserves_manual_box_and_required_values() {
	mut a := app.App.new()
	a.add_plugins(SpritePlugin{})
	mut w := a.world_mut()
	e := w.spawn(transform.from_xyz(3, 4, 5))
	w.insert(e, camera.Visibility.hidden)!
	w.insert(e, camera.NoFrustumCulling{})!
	box := camera.Aabb{ center: math.vec3a(1, 2, 3), half_extents: math.vec3a(4, 5, 6) }
	w.insert(e, box)!
	w.insert(e, Sprite{ custom_size: math.Vec2{100, 100} })!
	a.update()
	assert a.world().get[camera.Aabb](e)? == box
	assert a.world().get[transform.Transform](e)?.translation == math.Vec3{3, 4, 5}
	// Visibility declares u8 storage; read at that width on pinned V.
	visibility_id := w.register_component[camera.Visibility]()
	visibility := w.get_by_id(e, visibility_id)?
	assert unsafe { *&u8(visibility) } == u8(camera.Visibility.hidden)
}

struct SpriteHookCount {
mut:
	calls int
}

fn test_sprite_plugin_preserves_hooks_and_classes_for_existing_entities() {
	mut application := app.App.new()
	application.insert_resource(SpriteHookCount{})
	mut world := application.world_mut()
	mut hooks := world.register_component_hooks[Sprite]()
	hooks.on_add = fn (mut deferred ecs.DeferredWorld, context ecs.HookContext) {
		_ = context
		mut access := deferred.resource_mut[SpriteHookCount]()
		access.get_mut().calls++
	}
	existing := world.spawn(Sprite{ custom_size: math.Vec2{2, 2} })
	application.add_plugins(SpritePlugin{})
	world.spawn(Sprite{ custom_size: math.Vec2{2, 2} })
	application.update()
	assert world.resource[SpriteHookCount]().calls == 2
	assert camera.visibility_class_id[Sprite]() in world.get[camera.VisibilityClass](existing)?.ids
}
