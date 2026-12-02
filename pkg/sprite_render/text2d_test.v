module sprite_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.text
import volery.pkg.transform

// Ported from bevy_sprite text2d.rs tests, plus drawing checks.

const first_text = 'Sample text.'
const second_text = 'Another, longer sample text.'

fn text2d_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(image.ImagePlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(camera.CameraPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(Text2dPlugin{})
	return a
}

fn test_calculate_bounds_text2d_create_aabb() {
	mut a := text2d_app()
	mut w := a.world_mut()
	e := w.spawn(Text2d{first_text})
	assert w.get[camera.Aabb](e) == none
	a.update()
	w = a.world_mut()
	aabb := w.get[camera.Aabb](e) or { panic('Text should have an AABB') }
	assert aabb.center.z == 0
	assert aabb.half_extents.z == 0
	assert aabb.half_extents.x > 0 && aabb.half_extents.y > 0
	info := w.get[text.TextLayoutInfo](e)?
	assert info.glyphs.len == first_text.len
	// Fira Mono at the default Rem(1) = 20 px: 12 px advances, 24 px lines.
	assert info.size == math.Vec2{144, 24}
	assert w.get[text.FontHinting](e)? == .disabled
}

fn test_calculate_bounds_text2d_update_aabb() {
	mut a := text2d_app()
	mut w := a.world_mut()
	e := w.spawn(Text2d{first_text})
	a.update()
	w = a.world_mut()
	first := *w.get[camera.Aabb](e)?
	w.insert(e, Text2d{second_text})!
	a.update()
	w = a.world_mut()
	second := *w.get[camera.Aabb](e)?
	assert first.half_extents.y == second.half_extents.y
	assert first.half_extents.x < second.half_extents.x
}

fn test_calculate_bounds_text2d_uses_logical_size() {
	mut a := text2d_app()
	mut w := a.world_mut()
	mut images := asset.Assets[image.Image]{
		store: w.resource[asset.Assets[image.Image]]().store
	}
	target := images.add(image.Image.new(64, 64, .rgba8_unorm_srgb))
	cam := w.spawn(camera.Camera2d{})
	w.insert(cam, camera.RenderTarget{
		...camera.render_target_image(target)
		scale_factor: 2
	})!
	e := w.spawn(Text2d{first_text})
	a.update()
	a.update()
	w = a.world_mut()
	info := w.get[text.TextLayoutInfo](e)?
	aabb := w.get[camera.Aabb](e)?
	assert info.scale_factor == 2
	assert aabb.half_extents.x * 2 == info.size.x / info.scale_factor
	assert aabb.half_extents.y * 2 == info.size.y / info.scale_factor
}

fn draws_of(w &ecs.World, e ecs.Entity) []InstanceSprites {
	d := w.get[Text2dDraws](e) or { return [] }
	mut out := []InstanceSprites{}
	for c in d.children {
		if q := w.get[InstanceSprites](c) {
			out << *q
		}
	}
	return out
}

fn test_text2d_draws_backgrounds_shadow_glyphs_and_decorations() {
	mut a := text2d_app()
	mut w := a.world_mut()
	e := w.spawn(Text2d{'ab'})
	w.insert(e, text.TextBackgroundColor{color.color_black})!
	w.insert(e, Text2dShadow{})!
	w.insert(e, text.Underline{})!
	span := w.spawn(text.TextSpan{'cd'})
	w.insert(span, ecs.ChildOf{ parent: e })!
	w.insert(span, text.TextColor{color.srgb(1, 0, 0)})!
	a.update()
	w = a.world_mut()
	draws := draws_of(w, e)
	white := (w.get_resource[Text2dWhite]()?).image
	// Background (root only), shadow glyphs, shadow underline, glyphs,
	// underline: a batch per layer and texture, back to front.
	assert draws.len == 5
	assert draws[0].image.id == white.id
	assert draws[0].instances().len == 1
	assert draws[1].instances().len == 4
	assert draws[2].image.id == white.id
	assert draws[2].instances().len == 1
	assert draws[3].instances().len == 4
	assert draws[4].instances().len == 1
	assert draws[1].image.id == draws[3].image.id
	glyphs := draws[3].instances()
	assert glyphs[0].tint == color.LinearRgba{1, 1, 1, 1}
	assert glyphs[2].tint == color.srgb(1, 0, 0).to_linear()
	// Glyph quads sit inside the centred block: x within ±24, y within ±12.
	for q in glyphs {
		p := q.local_from_instance.transform_point3(math.Vec3{})
		assert p.x >= -24 && p.x <= 24
		assert p.y >= -12 && p.y <= 12
	}
	// Removing Text2d removes its draws.
	w.remove[Text2d](e)!
	a.update()
	assert a.world().get[Text2dDraws](e) == none
}

fn test_unloaded_font_is_retried() {
	mut a := text2d_app()
	mut w := a.world_mut()
	mut fonts := asset.Assets[text.Font]{
		store: w.resource[asset.Assets[text.Font]]().store
	}
	h := fonts.reserve()
	e := w.spawn(Text2d{'hi'})
	w.insert(e, text.TextFont.from_source(text.font(h)))!
	a.update()
	assert a.world().get[text.TextLayoutInfo](e)?.glyphs.len == 0
	fonts.insert(h.id, text.Font.from_bytes(text.default_font_data))
	a.update()
	assert a.world().get[text.TextLayoutInfo](e)?.glyphs.len == 2
}
