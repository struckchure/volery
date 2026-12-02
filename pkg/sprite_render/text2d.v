// Text2d: text in the 2D world (Bevy's `bevy_sprite::Text2d` and its
// layout systems, plus `bevy_sprite_render`'s `extract_text2d_sprite`).
// Bevy 0.20 still draws Text2d through the legacy batched sprite pipeline;
// here glyph quads become retained `InstanceSprites` batches (one per atlas
// texture and layer) under the text entity. Text2d lives in sprite_render,
// not sprite, so that the C text stack is linked only by apps that render.
module sprite_render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.sprite
import volery.pkg.text
import volery.pkg.transform
import volery.pkg.window
import volery.pkg.log as vlog

const text2d_log = vlog.target('volery.sprite_render')

// Text2d is a block of text drawn in the 2D world (Bevy's `Text2d`). Its
// `TextSpan` children continue it. It requires the text layout and style
// components, `TextBounds`, `Anchor`, visibility, `Transform` and
// `FontHinting.disabled` (Text2d is not always pixel aligned).
pub struct Text2d {
pub:
	text string
}

// required supplies Bevy's required components.
pub fn (t Text2d) required() []ecs.Required {
	return [ecs.require(text.TextLayout{}), ecs.require(text.TextFont{}),
		ecs.require(text.TextColor{}), ecs.require(text.LineHeight{}),
		ecs.require(text.LetterSpacing{}), ecs.require(text.TextBounds{}),
		ecs.require(sprite.anchor_center), ecs.require(camera.Visibility.inherited),
		ecs.require(camera.VisibilityClass{}), ecs.require(transform.Transform{}),
		ecs.require(text.FontHinting.disabled)]
}

// Text2dShadow draws the text again behind itself, offset and in one
// colour (Bevy's `Text2dShadow`).
pub struct Text2dShadow {
pub:
	offset math.Vec2   = math.Vec2{4, -4}
	color  color.Color = color.color_black
}

// Text2dPlugin lays out and draws `Text2d` (the Text2d part of Bevy's
// `SpritePlugin` and `SpriteRenderPlugin`). It adds `TextPlugin` and
// `SpriteRenderPlugin` when missing.
pub struct Text2dPlugin {}

// Text2dWhite is the 1×1 white image backgrounds and decorations draw
// with.
pub struct Text2dWhite {
pub:
	image asset.Handle[image.Image]
}

// build registers the systems.
pub fn (p Text2dPlugin) build(mut a app.App) {
	if !a.is_plugin_added[text.TextPlugin]() {
		a.add_plugins(text.TextPlugin{})
	}
	if !a.is_plugin_added[SpriteRenderPlugin]() {
		a.add_plugins(SpriteRenderPlugin{})
	}
	mut w := a.world_mut()
	mut images := asset.Assets[image.Image]{
		store: w.resource[asset.Assets[image.Image]]().store
	}
	white := images.add(image.Image.new_fill(1, 1, [u8(255), 255, 255, 255], .rgba8_unorm_srgb))
	images.pin(white.id) or {}
	a.insert_resource(Text2dWhite{white})
	mut hooks := w.register_component_hooks[Text2d]()
	previous := hooks.on_add
	hooks.on_add = fn [previous] (mut world ecs.DeferredWorld, context ecs.HookContext) {
		if callback := previous {
			callback(mut world, context)
		}
		camera.add_visibility_class[sprite.Sprite](mut world, context)
	}
	a.add_systems(app.post_update, ecs.system(UpdateText2dLayout{})
		.after(ecs.system_set[text.DetectTextNeedsRerender]())
		.before(ecs.set(transform.TransformSystems.propagate)))
	a.add_systems(app.post_update, ecs.system(CalculateBoundsText2d{})
		.after(ecs.system_set[UpdateText2dLayout]())
		.in_set(ecs.set(camera.VisibilitySystems.calculate_bounds)))
	a.add_systems(app.post_update, ecs.system(SyncText2dQuads{})
		.after(ecs.system_set[UpdateText2dLayout]())
		.before(ecs.system_set[SyncQuadInstances]())
		.before(ecs.set(transform.TransformSystems.propagate)))
}

// UpdateText2dLayout shapes changed `Text2d` blocks and lays out their
// glyphs at the largest camera scale factor (Bevy's
// `update_text2d_layout`). Blocks whose font has not loaded are retried
// next frame.
pub struct UpdateText2dLayout {
mut:
	world         ecs.WorldAccess
	last_run      u32
	last_viewport math.Vec2
	reprocess     map[u64]bool
}

fn logical_viewport_size(w &ecs.World) math.Vec2 {
	pid := w.component_id[window.PrimaryWindow]() or { return math.Vec2{1000, 1000} }
	wid := w.component_id[window.Window]() or { return math.Vec2{1000, 1000} }
	for e in w.entities_with_id(pid) {
		if p := w.get_by_id(e, wid) {
			return unsafe { &window.Window(p) }.resolution.size()
		}
	}
	return math.Vec2{1000, 1000}
}

// target_scale_factor is the largest scale factor of a camera with a
// known target; 1 without one (Bevy skips the text until a camera shows
// sprites; Volery lays it out at scale 1 so headless apps get sizes).
fn target_scale_factor(w &ecs.World) f32 {
	cid := w.component_id[camera.Camera]() or { return 1 }
	mut best := f32(0)
	for e in w.entities_with_id(cid) {
		if p := w.get_by_id(e, cid) {
			if f := unsafe { &camera.Camera(p) }.target_scaling_factor() {
				if f > best {
					best = f
				}
			}
		}
	}
	return if best > 0 { best } else { 1 }
}

fn changed(w &ecs.World, e ecs.Entity, id ecs.ComponentId, last u32, this u32) bool {
	t := w.ticks_by_id(e, id) or { return false }
	return t.is_changed(last, this)
}

// run lays out changed blocks.
pub fn (mut s UpdateText2dLayout) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last_run
	s.last_run = this
	viewport := logical_viewport_size(w)
	viewport_changed := viewport != s.last_viewport
	s.last_viewport = viewport
	rem_changed := if t := w.resource_ticks[text.RemSize]() {
		t.is_changed(last, this)
	} else {
		false
	}
	rem := *(w.get_resource[text.RemSize]() or { &text.RemSize{} })
	scale := target_scale_factor(w)
	t2_id := w.register_component[Text2d]()
	layout_id := w.register_component[text.TextLayout]()
	bounds_id := w.register_component[text.TextBounds]()
	hint_id := w.register_component[text.FontHinting]()
	mut fonts_ref := w.resource_mut[asset.Assets[text.Font]]()
	fonts := fonts_ref.bypass()
	mut cx_ref := w.resource_mut[text.FontCx]()
	mut cx := cx_ref.bypass()
	mut atlas_ref := w.resource_mut[text.FontAtlasSet]()
	mut atlases := atlas_ref.bypass()
	mut images_ref := w.resource_mut[asset.Assets[image.Image]]()
	mut images := images_ref.bypass()
	mut tp_ref := w.resource_mut[text.TextPipeline]()
	mut tp := tp_ref.bypass()
	for e in w.entities_with_id(t2_id) {
		block := w.get[text.TextLayout](e) or { continue }
		bounds := w.get[text.TextBounds](e) or { &text.TextBounds{} }
		hinting := *(w.get[text.FontHinting](e) or { &text.FontHinting(text.FontHinting.disabled) })
		info_now := w.get[text.TextLayoutInfo](e) or { continue }
		computed_now := w.get[text.ComputedTextBlock](e) or { continue }
		requeued := e.to_bits() in s.reprocess
		text_changed := scale != info_now.scale_factor || changed(w, e, t2_id, last, this)
			|| changed(w, e, layout_id, last, this)
			|| computed_now.needs_rerender_for(viewport_changed, rem_changed) || requeued
		if !(text_changed || changed(w, e, bounds_id, last, this)
			|| changed(w, e, hint_id, last, this)) {
			continue
		}
		s.reprocess.delete(e.to_bits())
		text_bounds := text.TextBounds{
			width:  if block.linebreak == .no_wrap {
				none
			} else if bw := bounds.width {
				bw * scale
			} else {
				none
			}
			height: if bh := bounds.height { bh * scale } else { none }
		}
		mut computed_mut := w.get_mut[text.ComputedTextBlock](e) or { continue }
		mut computed := computed_mut.get_mut()
		if text_changed {
			items := text.text_iter[Text2d](w, e)
			tp.update_buffer(fonts, mut cx, items, mut computed,
				linebreak:             block.linebreak
				justify:               block.justify
				bounds:                text_bounds
				scale_factor:          scale
				logical_viewport_size: viewport
				rem_size:              rem
			) or {
				if err is text.TextError && err.is_retryable() {
					s.reprocess[e.to_bits()] = true
					continue
				}
				if err is text.TextError && err.kind == .failed_to_get_glyph_image {
					text2d_log.warn('${err.msg()}.')
				} else {
					return err
				}
			}
		}
		mut info_mut := w.get_mut[text.TextLayoutInfo](e) or { continue }
		mut info := info_mut.get_mut()
		tp.update_text_layout_info(mut info, mut atlases, mut images, mut computed, cx,
			text_bounds, block.justify, hinting) or {
			if err is text.TextError && err.kind in [.no_such_font, .no_such_font_family] {
				s.reprocess[e.to_bits()] = true
				continue
			}
			return error('Fatal error when processing text: ${err.msg()}.')
		}
	}
}

// CalculateBoundsText2d gives laid-out `Text2d` an `Aabb` from its size
// and anchor (Bevy's `calculate_bounds_text2d`).
pub struct CalculateBoundsText2d {
mut:
	world    ecs.WorldAccess
	last_run u32
}

// text2d_size is the block's logical size: its bounds where set, else its
// laid-out size.
fn text2d_size(info &text.TextLayoutInfo, bounds &text.TextBounds) math.Vec2 {
	inv := if info.scale_factor > 0 { 1 / info.scale_factor } else { f32(1) }
	return math.Vec2{bounds.width or { info.size.x * inv }, bounds.height or {
		info.size.y * inv
	}}
}

// run updates the bounds.
pub fn (mut s CalculateBoundsText2d) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last_run
	s.last_run = this
	t2_id := w.register_component[Text2d]()
	info_id := w.register_component[text.TextLayoutInfo]()
	nfc_id := w.register_component[camera.NoFrustumCulling]()
	for e in w.entities_with_id(t2_id) {
		if !changed(w, e, info_id, last, this) || w.get_by_id(e, nfc_id) != none {
			continue
		}
		info := w.get[text.TextLayoutInfo](e) or { continue }
		bounds := w.get[text.TextBounds](e) or { &text.TextBounds{} }
		anchor := w.get[sprite.Anchor](e) or { &sprite.anchor_center }
		size := text2d_size(info, bounds)
		x1 := (-0.5 - anchor.value.x) * size.x
		x2 := (-0.5 - anchor.value.x + 1) * size.x
		y1 := (0.5 - anchor.value.y - 1) * size.y
		y2 := (0.5 - anchor.value.y) * size.y
		w.insert(e, camera.Aabb.from_min_max(math.Vec3{x1, y1, 0}, math.Vec3{x2, y2, 0}))!
	}
}

// Text2dDraws lists the retained quad batches drawing a `Text2d`.
struct Text2dDraws {
	children []ecs.Entity
}

// Batch layers, drawn back to front (Bevy's extraction order).
const layer_depth = f32(0.0001)

struct QuadBatch {
	layer   int
	texture asset.Handle[image.Image]
mut:
	items []QuadInstance
}

struct Text2dQuadBuilder {
	top_left math.Vec2
	inv      f32
mut:
	batches []QuadBatch
}

fn (mut b Text2dQuadBuilder) batch(layer int, texture asset.Handle[image.Image]) int {
	if b.batches.len > 0 {
		last := b.batches.last()
		if last.layer == layer && last.texture.id == texture.id {
			return b.batches.len - 1
		}
	}
	b.batches << QuadBatch{
		layer:   layer
		texture: texture
	}
	return b.batches.len - 1
}

// add pushes a quad centred at `centre` (layout pixels, y down) of `size`
// (layout pixels), offset by `shift` (logical, y up).
fn (mut b Text2dQuadBuilder) add(layer int, texture asset.Handle[image.Image], centre math.Vec2, size math.Vec2, shift math.Vec2, uv math.Vec4, tint color.LinearRgba) {
	if size.x <= 0 || size.y <= 0 {
		return
	}
	c := math.Vec2{b.top_left.x + shift.x + centre.x * b.inv, b.top_left.y + shift.y - centre.y * b.inv}
	s := math.Vec2{size.x * b.inv, size.y * b.inv}
	i := b.batch(layer, texture)
	b.batches[i].items << QuadInstance{
		local_from_instance: math.mat4_from_scale_rotation_translation(math.Vec3{s.x, s.y, 1},
			math.quat_identity, math.Vec3{c.x - s.x / 2, c.y - s.y / 2, f32(layer) * layer_depth})
		uv_rect:             uv
		tint:                tint
	}
}

// SyncText2dQuads turns each laid-out `Text2d` into quad batches:
// backgrounds, shadow, glyphs and decorations (Bevy's
// `extract_text2d_sprite`).
pub struct SyncText2dQuads {
mut:
	world ecs.WorldAccess
}

fn glyph_uv(images &asset.Assets[image.Image], info text.GlyphAtlasInfo) ?math.Vec4 {
	img := images.get(info.texture)?
	w := f32(img.width)
	h := f32(img.height)
	return math.Vec4{info.rect.min.x / w, info.rect.min.y / h, info.rect.max.x / w, info.rect.max.y / h}
}

fn section_color[C](w &ecs.World, block &text.ComputedTextBlock, section u32) ?C {
	if int(section) >= block.entities.len {
		return none
	}
	c := w.get[C](block.entities[section].entity)?
	return *c
}

// run rebuilds the batches.
pub fn (mut s SyncText2dQuads) run() ! {
	mut w := s.world.get_mut()
	t2_id := w.register_component[Text2d]()
	draws_id := w.register_component[Text2dDraws]()
	white := (w.get_resource[Text2dWhite]() or { return }).image
	images := w.get_resource[asset.Assets[image.Image]]() or { return }
	mut live := map[u64]bool{}
	for e in w.entities_with_id(t2_id) {
		info := w.get[text.TextLayoutInfo](e) or { continue }
		block := w.get[text.ComputedTextBlock](e) or { continue }
		bounds := w.get[text.TextBounds](e) or { &text.TextBounds{} }
		anchor := w.get[sprite.Anchor](e) or { &sprite.anchor_center }
		size := text2d_size(info, bounds)
		top_left := math.Vec2{(-0.5 - anchor.value.x) * size.x, (0.5 - anchor.value.y) * size.y}
		inv := if info.scale_factor > 0 { 1 / info.scale_factor } else { f32(1) }
		mut b := Text2dQuadBuilder{
			top_left: top_left
			inv:      inv
		}
		full := math.Vec4{0, 0, 1, 1}
		for run in info.run_geometry {
			bg := section_color[text.TextBackgroundColor](w, block, run.section_index) or {
				continue
			}
			b.add(0, white, run.bounds.center(), run.bounds.size(), math.Vec2{}, full,
				bg.color.to_linear())
		}
		if shadow := w.get[Text2dShadow](e) {
			tint := shadow.color.to_linear()
			for g in info.glyphs {
				uv := glyph_uv(images, g.atlas_info) or { continue }
				b.add(1, asset.Handle[image.Image]{g.atlas_info.texture}, g.position,
					g.atlas_info.rect.size(), shadow.offset, uv, tint)
			}
			for run in info.run_geometry {
				if int(run.section_index) >= block.entities.len {
					continue
				}
				se := block.entities[run.section_index].entity
				if w.get[text.Strikethrough](se) != none {
					b.add(1, white, run.strikethrough_position(), run.strikethrough_size(),
						shadow.offset, full, tint)
				}
				if w.get[text.Underline](se) != none {
					b.add(1, white, run.underline_position(), run.underline_size(), shadow.offset,
						full, tint)
				}
			}
		}
		mut current := u32(0xffffffff)
		mut tint := color.LinearRgba{1, 1, 1, 1}
		for g in info.glyphs {
			if g.section_index != current {
				current = g.section_index
				tint = if c := section_color[text.TextColor](w, block, current) {
					c.color.to_linear()
				} else {
					color.LinearRgba{}
				}
			}
			uv := glyph_uv(images, g.atlas_info) or { continue }
			b.add(2, asset.Handle[image.Image]{g.atlas_info.texture}, g.position, g.atlas_info.rect.size(),
				math.Vec2{}, uv, tint)
		}
		for run in info.run_geometry {
			if int(run.section_index) >= block.entities.len {
				continue
			}
			se := block.entities[run.section_index].entity
			text_color := (section_color[text.TextColor](w, block, run.section_index) or {
				text.TextColor{}
			}).color
			if w.get[text.Strikethrough](se) != none {
				c := (section_color[text.StrikethroughColor](w, block, run.section_index) or {
					text.StrikethroughColor{text_color}
				}).color
				b.add(3, white, run.strikethrough_position(), run.strikethrough_size(),
					math.Vec2{}, full, c.to_linear())
			}
			if w.get[text.Underline](se) != none {
				c := (section_color[text.UnderlineColor](w, block, run.section_index) or {
					text.UnderlineColor{text_color}
				}).color
				b.add(3, white, run.underline_position(), run.underline_size(), math.Vec2{},
					full, c.to_linear())
			}
		}
		mut children := []ecs.Entity{}
		if p := w.get_by_id(e, draws_id) {
			children = unsafe { &Text2dDraws(p) }.children.clone()
		}
		for children.len > b.batches.len {
			w.despawn(children.pop())
		}
		for i, batch in b.batches {
			if i >= children.len {
				child := w.spawn(transform.Transform{})
				w.insert(child, ecs.ChildOf{ parent: e })!
				children << child
			}
			mut quads := InstanceSprites.new(batch.texture)
			quads.replace(batch.items)!
			if old := w.get[InstanceSprites](children[i]) {
				if old.image.id == quads.image.id && old.items == quads.items {
					continue
				}
			}
			w.insert(children[i], quads)!
			sync_draw_settings(mut w, e, children[i])!
		}
		w.insert(e, Text2dDraws{children})!
		live[e.to_bits()] = true
	}
	for e in w.entities_with_id(draws_id) {
		if e.to_bits() in live {
			continue
		}
		p := w.get_by_id(e, draws_id) or { continue }
		for child in unsafe { &Text2dDraws(p) }.children {
			w.despawn(child)
		}
		w.remove[Text2dDraws](e)!
	}
}
