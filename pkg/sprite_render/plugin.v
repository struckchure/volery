module sprite_render

import encoding.hex
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sprite
import volery.pkg.transform

pub struct SpriteRenderPlugin {}

// Cache handles are weak. Components own their D11 references; deleting the
// last Sprite releases its mesh/material. Explicit Assets.remove is supported:
// a still-used missing cache entry is rebuilt on the next synchronization.
pub struct SpriteMaterialCache {
pub mut:
	materials map[string]asset.AssetId[SpriteMaterial]
	meshes    map[string]asset.AssetId[mesh.Mesh]
}

// Marker separates adapter-owned components from user-authored Mesh2d entities.
struct SpriteDraw {
	child ecs.Entity
}

// build registers cached sprite materials and retained quad synchronization
// through canonical mesh assets, material preparation and 2D render phases.
pub fn (p SpriteRenderPlugin) build(mut a app.App) {
	if !a.is_plugin_added[sprite.SpritePlugin]() {
		a.add_plugins(sprite.SpritePlugin{})
	}
	if !a.is_plugin_added[mesh.MeshPlugin]() {
		a.add_plugins(mesh.MeshPlugin{})
	}
	mut w := a.world_mut()
	component := w.register_component[SpriteMaterial2d]()
	a.add_plugins(pbr.MaterialPlugin[SpriteMaterial]{
		shader_module:   'sprite_render::sprite_material'
		prepare:         prepare_sprite_material
		register_mesh3d: false
		mesh2d:          pbr.MaterialComponentReader{
			component: component
			asset_key: sprite_material_asset_key
		}
	})
	a.init_resource[SpriteMaterialCache]()
	install_sprite_instances(mut a)
	install_quad_instances(mut a)
	// Before the SpriteMaterial asset events: a material added here is then
	// announced, extracted and drawn the same frame. A sprite whose material
	// changes every frame (a tiled sprite being resized) was otherwise never
	// drawn, its new material always one frame behind.
	a.add_systems(app.post_update, ecs.system(SyncSprites{})
		.before(ecs.system_set[sprite.CalculateSpriteBounds]())
		.before(ecs.set(transform.TransformSystems.propagate))
		.before(ecs.system_set[asset.AssetEvents[SpriteMaterial]]())
		.before(ecs.system_set[asset.AssetEvents[mesh.Mesh]]()))
}

fn sprite_material_asset_key(component voidptr) string {
	c := unsafe { &SpriteMaterial2d(component) }
	return render.asset_key(c.handle.id)
}

// Quad positions include anchor/fit, keeping entity transforms and AABBs in
// one coordinate space. Identical geometry shares one canonical GPU mesh.
fn sprite_quad(bounds math.Rect) mesh.Mesh {
	return mesh.Mesh.new(.triangle_list, image.RenderAssetUsages{})
		.with_inserted_attribute(mesh.attribute_position, mesh.float32x3([
			[bounds.min.x, bounds.max.y, f32(0)]!,
			[bounds.max.x, bounds.max.y, f32(0)]!,
			[bounds.max.x, bounds.min.y, f32(0)]!,
			[bounds.min.x, bounds.min.y, f32(0)]!,
		]))
		.with_inserted_attribute(mesh.attribute_uv_0, mesh.float32x2([
			[f32(0), 0]!,
			[f32(1), 0]!,
			[f32(1), 1]!,
			[f32(0), 1]!,
		]))
		.with_inserted_indices(mesh.indices_u32([u32(0), 2, 1, 0, 3, 2]))
}

// SyncSprites gives every resolvable Sprite a Mesh2d child with a cached
// material. Like Bevy's change-detection-driven sprite extraction, a sprite
// is only re-synced when its Sprite or draw settings changed, its image or
// atlas assets changed, or its cached material is gone; the others keep
// their child untouched (same change ticks, no new asset handles).
pub struct SyncSprites {
mut:
	world ecs.WorldAccess
	last  u32
	ran   bool
	// synced holds what each synced sprite entity last got.
	synced map[u64]SyncedSprite
}

// SyncedSprite also holds the revisions of the sprite's image and atlas
// layout: the server inserts loaded and reloaded assets without marking
// their `Assets` resource changed, so only the revisions show a hot reload.
struct SyncedSprite {
	key             string
	material        asset.AssetId[SpriteMaterial]
	image_revision  u64
	layout_revision u64
}

// sprite_asset_revisions returns the revisions of a sprite's image and atlas
// layout, 0 for one that is absent.
fn sprite_asset_revisions(sp &sprite.Sprite, images &asset.Assets[image.Image], layouts &asset.Assets[image.TextureAtlasLayout]) (u64, u64) {
	image_revision := images.revision(sp.image.id) or { u64(0) }
	mut layout_revision := u64(0)
	if atlas := sp.texture_atlas {
		layout_revision = layouts.revision(atlas.layout.id) or { u64(0) }
	}
	return image_revision, layout_revision
}

fn (mut s SyncSprites) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	first := !s.ran
	s.ran = true
	s.last = this
	id := w.register_component[sprite.Sprite]()
	marker := w.register_component[SpriteDraw]()
	wireframe_id := w.register_component[Wireframe2d]()
	optout_id := w.register_component[NoWireframe2d]()
	wire_color_id := w.register_component[Wireframe2dColor]()
	layers_id := w.register_component[camera.RenderLayers]()
	nfc_id := w.register_component[camera.NoFrustumCulling]()
	mut assets_changed := first
	if t := w.resource_ticks[asset.Assets[image.Image]]() {
		assets_changed = assets_changed || t.is_changed(last, this)
	}
	if t := w.resource_ticks[asset.Assets[image.TextureAtlasLayout]]() {
		assets_changed = assets_changed || t.is_changed(last, this)
	}
	// Sprites whose draw settings were added, changed or removed: few, so
	// they are found from the settings' side, not checked per sprite.
	mut settings_dirty := map[u64]bool{}
	for e in w.removed[Wireframe2d]() {
		settings_dirty[e.to_bits()] = true
	}
	for e in w.removed[NoWireframe2d]() {
		settings_dirty[e.to_bits()] = true
	}
	for e in w.removed[Wireframe2dColor]() {
		settings_dirty[e.to_bits()] = true
	}
	for e in w.removed[camera.RenderLayers]() {
		settings_dirty[e.to_bits()] = true
	}
	for e in w.removed[camera.NoFrustumCulling]() {
		settings_dirty[e.to_bits()] = true
	}
	for sid in [wireframe_id, optout_id, wire_color_id, layers_id, nfc_id] {
		for e in w.entities_with_id(sid) {
			if changed_since(w, e, sid, last, this) {
				settings_dirty[e.to_bits()] = true
			}
		}
	}
	mut cache_ref := w.resource_mut[SpriteMaterialCache]()
	// Read through get() and write through get_mut() only when something
	// changes: a write marks the resource changed and re-walks every
	// component that references its assets.
	cache := cache_ref.get()
	mut mesh_ref := w.resource_mut[asset.Assets[mesh.Mesh]]()
	meshes := mesh_ref.get()
	mut material_ref := w.resource_mut[asset.Assets[SpriteMaterial]]()
	materials := material_ref.get()
	images := w.get_resource[asset.Assets[image.Image]]() or { return }
	layouts := w.get_resource[asset.Assets[image.TextureAtlasLayout]]() or { return }
	// Remove adapter components when Sprite was removed or its source became
	// unresolved; never leave a stale image drawing after an asset unload.
	mut ready := map[u64]bool{}
	mut synced := map[u64]SyncedSprite{}
	mut any_dirty := false
	gk := 'unit_quad'
	for e in w.entities_with_id(id) {
		bits := e.to_bits()
		ptr := w.get_by_id(e, id) or { continue }
		image_revision, layout_revision := sprite_asset_revisions(unsafe { &sprite.Sprite(ptr) },
			images, layouts)
		if !assets_changed && bits !in settings_dirty && !changed_since(w, e, id, last, this) {
			if prev := s.synced[bits] {
				if prev.image_revision == image_revision && prev.layout_revision == layout_revision
					&& materials.contains(prev.material) {
					if _ := w.get_by_id(e, marker) {
						ready[bits] = true
						synced[bits] = prev
						continue
					}
				}
			}
		}
		any_dirty = true
		sp := unsafe { *(&sprite.Sprite(ptr)) }
		im := images.get(sp.image.id) or { continue }
		if im.width == 0 || im.height == 0 {
			continue
		}
		mut layout := ?image.TextureAtlasLayout(none)
		if atlas := sp.texture_atlas {
			l := layouts.get(atlas.layout.id) or { continue }
			layout = *l
		}
		geometry := sp.geometry(im.size(), layout) or { continue }
		if geometry.bounds.size().x <= 0 || geometry.bounds.size().y <= 0 {
			continue
		}
		material := SpriteMaterial{
			image:      sp.image
			color:      sp.color
			source:     math.rect(geometry.source.min.x, geometry.source.min.y,
				geometry.source.max.x, geometry.source.max.y)
			flip_x:     sp.flip_x
			flip_y:     sp.flip_y
			image_size: im.size()
			target:     geometry.bounds.size()
			mode:       sp.image_mode
		}
		// Cache by the actual packed sampling parameters, not rounded float
		// formatting or unused data fields. No hash collision can alias styles.
		u := sprite_material_uniform(&material) or { continue }
		bytes := unsafe { (&u8(&u)).vbytes(int(sizeof(SpriteMaterialUniform))) }
		mk := render.asset_key(sp.image.id) + ':' + hex.encode(bytes)
		mut mh := asset.Handle[SpriteMaterial]{cache.materials[mk] or { asset.AssetId[SpriteMaterial]{} }}
		if !materials.contains(mh.id) {
			mh = material_ref.get_mut().add(material)
			cache_ref.get_mut().materials[mk] = mh.id
		}
		mut gh := asset.Handle[mesh.Mesh]{cache.meshes[gk] or { asset.AssetId[mesh.Mesh]{} }}
		if !meshes.contains(gh.id) {
			gh = mesh_ref.get_mut().add(sprite_quad(math.rect(-0.5, -0.5, 0.5, 0.5)))
			cache_ref.get_mut().meshes[gk] = gh.id
		}
		ready[bits] = true
		synced[bits] = SyncedSprite{mk, mh.id, image_revision, layout_revision}
		mut child := ecs.Entity{}
		if previous := w.get_by_id(e, marker) {
			child = unsafe { &SpriteDraw(previous) }.child
		} else {
			child = w.spawn(mesh.Mesh2d{gh})
			w.insert(child, ecs.ChildOf{ parent: e })!
			w.insert(e, SpriteDraw{child})!
		}
		size := geometry.bounds.size()
		center := math.Vec2{geometry.bounds.min.x * 0.5 + geometry.bounds.max.x * 0.5, geometry.bounds.min.y * 0.5 + geometry.bounds.max.y * 0.5}
		w.insert(child, transform.Transform{
			translation: math.Vec3{center.x, center.y, 0}
			scale:       math.Vec3{size.x, size.y, 1}
		})!
		w.insert(child, mesh.Mesh2d{gh})!
		w.insert(child, SpriteMaterial2d{mh})!
		sync_draw_settings(mut w, e, child)!
		if wp := w.get_by_id(e, wireframe_id) {
			w.insert(child, unsafe { *(&Wireframe2d(wp)) })!
		} else if _ := w.get_by_id(child, wireframe_id) {
			w.remove[Wireframe2d](child)!
		}
		if _ := w.get_by_id(e, optout_id) {
			w.insert(child, NoWireframe2d{})!
		} else if _ := w.get_by_id(child, optout_id) {
			w.remove[NoWireframe2d](child)!
		}
		if cp := w.get_by_id(e, wire_color_id) {
			w.insert(child, unsafe { *(&Wireframe2dColor(cp)) })!
		} else if _ := w.get_by_id(child, wire_color_id) {
			w.remove[Wireframe2dColor](child)!
		}
	}
	for e in w.entities_with_id(marker) {
		if e.to_bits() !in ready {
			previous := w.get_by_id(e, marker) or { continue }
			w.despawn(unsafe { &SpriteDraw(previous) }.child)
			w.remove[SpriteDraw](e)!
		}
	}
	// The cache only needs pruning when some sprite changed or went away.
	if any_dirty || synced.len != s.synced.len {
		mut live_materials := map[string]bool{}
		for _, v in synced {
			live_materials[v.key] = true
		}
		for key, _ in cache.materials.clone() {
			if key !in live_materials {
				cache_ref.get_mut().materials.delete(key)
			}
		}
		if synced.len == 0 && cache.meshes.len > 0 {
			cache_ref.get_mut().meshes.clear()
		}
	}
	s.synced = synced.move()
}

// Adapter children are implementation details, not hierarchy-based layer
// inheritance. Mirror only the owning renderable's draw-selection settings.
fn sync_draw_settings(mut w ecs.World, source ecs.Entity, child ecs.Entity) ! {
	layers_id := w.register_component[camera.RenderLayers]()
	if p := w.get_by_id(source, layers_id) {
		blocks := unsafe { &camera.RenderLayers(p) }.blocks.clone()
		w.insert(child, camera.RenderLayers{ blocks: blocks })!
	} else if _ := w.get_by_id(child, layers_id) {
		w.remove[camera.RenderLayers](child)!
	}
	nfc_id := w.register_component[camera.NoFrustumCulling]()
	if _ := w.get_by_id(source, nfc_id) {
		w.insert(child, camera.NoFrustumCulling{})!
	} else if _ := w.get_by_id(child, nfc_id) {
		w.remove[camera.NoFrustumCulling](child)!
	}
}
