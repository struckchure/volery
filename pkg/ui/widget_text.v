module ui

import math as stdmath
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.text

// UI text, ported from Bevy 0.20 `bevy_ui/src/widget/text.rs`: a `Text` node is
// measured by the layout (min- and max-content sizes from one shaping, re-broken
// per measure call) and laid out at its final content size after layout.

// Text is a UI node showing text (Bevy's `Text`). Its `TextSpan` children continue
// it.
pub struct Text {
pub mut:
	text string
}

// required supplies Bevy's required components.
pub fn (t Text) required() []ecs.Required {
	return [ecs.require(Node{}), ecs.require(text.TextLayout{}), ecs.require(text.TextFont{}),
		ecs.require(text.TextColor{}), ecs.require(text.LineHeight{}),
		ecs.require(text.LetterSpacing{}), ecs.require(TextNodeFlags{}), ecs.require(ContentSize{}),
		ecs.require(text.FontHinting.enabled)]
}

// TextShadow draws a UI text again behind itself, offset (logical pixels, y down)
// and in one colour (Bevy's `TextShadow`).
pub struct TextShadow {
pub:
	offset math.Vec2   = math.Vec2{4, 4}
	color  color.Color = color.srgba(0, 0, 0, 0.75)
}

// TextNodeFlags tracks the measure and layout state of a text node (Bevy's
// `TextNodeFlags`).
pub struct TextNodeFlags {
pub mut:
	needs_measure_fn bool = true
	needs_recompute  bool = true
}

// text_measure is Bevy's `TextMeasure::measure`: width from the known width or
// the available space clamped to the min/max-content widths, height by
// re-breaking `buf` at that width. `buf` is the measure's own copy of the block.
fn text_measure(info text.TextMeasureInfo, buf &text.ComputedTextBlock) NodeMeasure {
	return NodeMeasure{
		kind:      .text
		text_info: info
		text_buf:  unsafe { buf }
	}
}

fn text_measure_size(info text.TextMeasureInfo, buf &text.ComputedTextBlock, args MeasureArgs) math.Vec2 {
	x := args.known_width or {
		match args.available_width.kind {
			.definite { min_f32(max_f32(args.available_width.value, info.min.x), info.max.x) }
			.min_content { info.min.x }
			.max_content { info.max.x }
		}
	}
	size := if y := args.known_height {
		math.vec2(x, y)
	} else {
		match args.available_width.kind {
			.definite {
				mut b := unsafe { &text.ComputedTextBlock(buf) }
				info.compute_size(text.TextBounds.new_horizontal(x), mut b)
			}
			.min_content {
				math.vec2(x, info.min.y)
			}
			.max_content {
				math.vec2(x, info.max.y)
			}
		}
	}
	return math.vec2(f32(stdmath.ceil(f64(size.x))), f32(stdmath.ceil(f64(size.y))))
}

fn max_f32(a f32, b f32) f32 {
	return if a > b { a } else { b }
}

// MeasureTextSystem shapes changed text nodes and sets their `ContentSize`
// (Bevy's `measure_text_system`). `NoWrap` text gets a fixed measure of its
// max-content size.
pub struct MeasureTextSystem {
mut:
	world ecs.WorldAccess
	last  u32
}

fn (mut s MeasureTextSystem) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	s.last = this
	text_id := w.register_component[Text]()
	info_id := w.register_component[ComputedUiRenderTargetInfo]()
	content_id := w.register_component[ContentSize]()
	hint_id := w.register_component[text.FontHinting]()
	computed_id := w.register_component[ComputedNode]()
	rem_changed := if t := w.resource_ticks[text.RemSize]() {
		t.is_changed(last, this)
	} else {
		false
	}
	rem_size := *(w.get_resource[text.RemSize]() or { &text.RemSize{} })
	if !w.contains_resource[text.TextPipeline]() {
		return
	}
	mut fonts_ref := w.resource_mut[asset.Assets[text.Font]]()
	fonts := fonts_ref.bypass()
	mut cx_ref := w.resource_mut[text.FontCx]()
	mut cx := cx_ref.bypass()
	mut tp_ref := w.resource_mut[text.TextPipeline]()
	mut tp := tp_ref.bypass()
	for e in w.entities_with_id(text_id) {
		if !has(w, e, computed_id) {
			continue
		}
		target := if p := w.get_by_id(e, info_id) {
			*unsafe { &ComputedUiRenderTargetInfo(p) }
		} else {
			ComputedUiRenderTargetInfo{}
		}
		node := unsafe { &ComputedNode(w.get_by_id(e, computed_id) or { continue }) }
		flags := w.get[TextNodeFlags](e) or { continue }
		computed_now := w.get[text.ComputedTextBlock](e) or { continue }
		target_changed := if t := w.ticks_by_id(e, info_id) {
			t.is_changed(last, this)
		} else {
			false
		}
		content_added := if t := w.ticks_by_id(e, content_id) {
			t.is_added(last, this)
		} else {
			false
		}
		hint_changed := if t := w.ticks_by_id(e, hint_id) {
			t.is_changed(last, this)
		} else {
			false
		}
		// Bevy's `detect_text_needs_rerender::<Text>` marks a changed root
		root_changed := if t := w.ticks_by_id(e, text_id) {
			t.is_changed(last, this)
		} else {
			false
		}
		scale_off := stdmath.abs(target.scale_factor - 1 / node.inverse_scale_factor) > 1e-5
		if !(scale_off || computed_now.needs_rerender_for(target_changed, rem_changed)
			|| flags.needs_measure_fn || content_added || hint_changed || root_changed) {
			continue
		}
		block := *(w.get[text.TextLayout](e) or { continue })
		items := text.text_iter[Text](w, e)
		mut computed_mut := w.get_mut[text.ComputedTextBlock](e) or { continue }
		mut computed := computed_mut.get_mut()
		measure := tp.create_text_measure(e, fonts, mut cx, items, mut computed,
			linebreak:             block.linebreak
			justify:               block.justify
			scale_factor:          target.scale_factor
			logical_viewport_size: target.logical_size()
			rem_size:              rem_size
		) or {
			if err is text.TextError && err.is_retryable() {
				mut f := w.get_mut[TextNodeFlags](e) or { continue }
				f.get_mut().needs_measure_fn = true
				continue
			}
			return err
		}
		nm := if block.linebreak == .no_wrap {
			fixed_measure(measure.max)
		} else {
			text_measure(measure, &text.ComputedTextBlock{
				...computed.clone()
			})
		}
		mut cs := w.get_mut[ContentSize](e) or { continue }
		cs.get_mut().set(nm)
		mut f := w.get_mut[TextNodeFlags](e) or { continue }
		mut fm := f.get_mut()
		fm.needs_measure_fn = false
		fm.needs_recompute = true
	}
}

// TextSystem lays out text nodes at their content-box size after layout and
// rasterises their glyphs (Bevy's `text_system`).
pub struct TextSystem {
mut:
	world ecs.WorldAccess
	last  u32
}

fn (mut s TextSystem) run() ! {
	mut w := s.world.get_mut()
	this := w.change_tick()
	last := s.last
	s.last = this
	text_id := w.register_component[Text]()
	computed_id := w.register_component[ComputedNode]()
	if !w.contains_resource[text.TextPipeline]() {
		return
	}
	mut cx_ref := w.resource_mut[text.FontCx]()
	cx := cx_ref.bypass()
	mut atlas_ref := w.resource_mut[text.FontAtlasSet]()
	mut atlases := atlas_ref.bypass()
	mut images_ref := w.resource_mut[asset.Assets[image.Image]]()
	mut images := images_ref.bypass()
	mut tp_ref := w.resource_mut[text.TextPipeline]()
	mut tp := tp_ref.bypass()
	for e in w.entities_with_id(text_id) {
		node := unsafe { &ComputedNode(w.get_by_id(e, computed_id) or { continue }) }
		node_changed := if t := w.ticks_by_id(e, computed_id) {
			t.is_changed(last, this)
		} else {
			false
		}
		flags := w.get[TextNodeFlags](e) or { continue }
		if !(node_changed || flags.needs_recompute) || flags.needs_measure_fn {
			continue
		}
		block := *(w.get[text.TextLayout](e) or { continue })
		hinting := *(w.get[text.FontHinting](e) or {
			&text.FontHinting(text.FontHinting.enabled)
		})
		inset := node.content_inset()
		content := math.vec2(max_f32(0, node.unrounded_size.x - inset.min_inset.x - inset.max_inset.x),
			max_f32(0, node.unrounded_size.y - inset.min_inset.y - inset.max_inset.y))
		bounds := if block.linebreak == .no_wrap {
			text.TextBounds{}
		} else {
			text.TextBounds.new(content.x, content.y)
		}
		mut computed_mut := w.get_mut[text.ComputedTextBlock](e) or { continue }
		mut computed := computed_mut.get_mut()
		mut info_mut := w.get_mut[text.TextLayoutInfo](e) or { continue }
		mut info := info_mut.get_mut()
		mut ok := true
		tp.update_text_layout_info(mut info, mut atlases, mut images, mut computed, cx,
			bounds, block.justify, hinting) or {
			if err is text.TextError && err.kind in [.no_such_font, .no_such_font_family] {
				ok = false
			} else {
				return error('Fatal error when processing text: ${err.msg()}.')
			}
		}
		mut f := w.get_mut[TextNodeFlags](e) or { continue }
		mut fm := f.get_mut()
		if ok {
			info.scale_factor = 1 / node.inverse_scale_factor
			fm.needs_recompute = false
		} else {
			fm.needs_recompute = true
		}
	}
}
