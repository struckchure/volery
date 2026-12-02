module text

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math

// A root text component for tests (Text2d and UI Text live elsewhere).
struct TestRoot {
	text string
}

fn (r TestRoot) required() []ecs.Required {
	return [ecs.require(TextLayout{}), ecs.require(TextFont{}), ecs.require(TextColor{}),
		ecs.require(LineHeight{}), ecs.require(LetterSpacing{})]
}

// Ported from bevy_sprite text2d.rs `inline_boxes_are_accessible_through_text_access`.
fn test_inline_boxes_are_accessible_through_text_access() {
	mut w := ecs.World.new()
	root := w.spawn(TestRoot{'root'})
	span := w.spawn(TextSpan{'span'})
	w.insert(span, ecs.ChildOf{ parent: root })!
	ib := w.spawn(InlineBox{
		kind: .in_flow
		size: math.Vec2{20, 10}
	})
	w.insert(ib, ecs.ChildOf{ parent: span })!
	hidden := w.spawn(TextSpan{'not accessible'})
	w.insert(hidden, ecs.ChildOf{ parent: ib })!
	tail := w.spawn(TextSpan{'tail'})
	w.insert(tail, ecs.ChildOf{ parent: root })!
	items := text_iter[TestRoot](w, root)
	assert items.map('${it.entity}:${it.depth}') == ['${root}:0', '${span}:1', '${ib}:2', '${tail}:1']
	assert items[2].kind == .inline_box
	assert items[2].inline_box.size == math.Vec2{20, 10}
	assert items[3].text == 'tail'
}

fn pipeline_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(TextPlugin{})
	return a
}

fn pipeline_fixture(mut a app.App) (asset.Assets[Font], &FontCx) {
	a.update()
	fonts := asset.Assets[Font]{
		store: a.world().resource[asset.Assets[Font]]().store
	}
	mut cx_ref := a.world_mut().resource_mut[FontCx]()
	return fonts, cx_ref.bypass()
}

fn test_pipeline_lays_out_spans_and_measures() {
	mut a := pipeline_app()
	fonts, mut cx := pipeline_fixture(mut a)
	mut w := a.world_mut()
	root := w.spawn(TestRoot{'hello '})
	w.insert(root, TextFont.from_font_size(FontSize.px(20)))!
	span := w.spawn(TextSpan{'world'})
	w.insert(span, ecs.ChildOf{ parent: root })!
	w.insert(span, TextFont.from_font_size(FontSize.rem(1)))!
	items := text_iter[TestRoot](w, root)
	mut tp := TextPipeline{}
	mut computed := ComputedTextBlock{}
	tp.update_buffer(&fonts, mut cx, items, mut computed)!
	assert !computed.needs_rerender
	assert computed.entities.map(it.entity) == [root, span]
	assert computed.uses_rem_sizes
	assert !computed.uses_viewport_sizes
	assert computed.needs_rerender_for(false, true)
	// Measure: shape once, break at 0 and unbounded.
	m := tp.create_text_measure(root, &fonts, mut cx, items, mut computed)!
	assert m.max == math.Vec2{132, 24}
	assert m.min == math.Vec2{72, 48}
	assert m.compute_size(TextBounds.new_horizontal(80), mut computed) == math.Vec2{72, 48}
	assert m.compute_size(TextBounds{}, mut computed) == math.Vec2{132, 24}
	// Glyphs.
	mut info := TextLayoutInfo{}
	mut atlases := FontAtlasSet{}
	mut textures := asset.Assets.new[image.Image]()
	tp.update_text_layout_info(mut info, mut atlases, mut textures, mut computed, cx,
		TextBounds{}, .left, .disabled)!
	assert info.glyphs.len == 11
	assert info.glyphs.map(it.section_index) == [u32(0), 0, 0, 0, 0, 0, 1, 1, 1, 1, 1]
	assert info.size == math.Vec2{132, 24}
	assert info.run_geometry.len == 2
	assert info.run_geometry[1].bounds.min.x == 72
	// The quad centre of `h`: half its size, plus the pen, plus its offset.
	g := info.glyphs[0]
	r := g.atlas_info.rect.size()
	assert g.position.x == r.x / 2 + g.atlas_info.offset.x
	assert g.position.y == r.y / 2 + computed.paragraph.lines[0].metrics.baseline +
		g.atlas_info.offset.y
	assert info.run_geometry[0].underline_y > computed.paragraph.lines[0].metrics.baseline
}

fn test_pipeline_errors() {
	mut a := pipeline_app()
	fonts, mut cx := pipeline_fixture(mut a)
	mut w := a.world_mut()
	mut store := asset.Assets[Font]{
		store: fonts.store
	}
	missing := store.reserve()
	root := w.spawn(TestRoot{'x'})
	w.insert(root, TextFont.from_source(font(missing)))!
	mut tp := TextPipeline{}
	mut computed := ComputedTextBlock{}
	tp.update_buffer(&fonts, mut cx, text_iter[TestRoot](w, root), mut computed) or {
		assert (err as TextError).kind == .no_such_font
		tp.update_buffer(&fonts, mut cx, text_iter[TestRoot](w, root), mut computed,
			scale_factor: 0
		) or {
			assert (err as TextError).kind == .degenerate_scale_factor
			return
		}
	}
	assert false
}

fn block_of(a &app.App, e ecs.Entity) &ComputedTextBlock {
	return a.world().get[ComputedTextBlock](e) or { panic('no block') }
}

fn clear_rerender(mut a app.App, e ecs.Entity) {
	mut w := a.world_mut()
	mut m := w.get_mut[ComputedTextBlock](e) or { panic('no block') }
	m.bypass().needs_rerender = false
}

fn test_detect_text_needs_rerender() {
	mut a := pipeline_app()
	mut w := a.world_mut()
	root := w.spawn(TestRoot{'a'})
	span := w.spawn(TextSpan{'b'})
	w.insert(span, ecs.ChildOf{ parent: root })!
	a.update()
	assert block_of(a, root).needs_rerender
	clear_rerender(mut a, root)
	a.update()
	assert !block_of(a, root).needs_rerender
	// A span edit marks the root.
	w = a.world_mut()
	w.insert(span, TextSpan{'c'})!
	a.update()
	assert block_of(a, root).needs_rerender
	clear_rerender(mut a, root)
	// A root font change marks it too.
	w = a.world_mut()
	w.insert(root, TextFont.from_font_size(FontSize.px(30)))!
	a.update()
	assert block_of(a, root).needs_rerender
	clear_rerender(mut a, root)
	a.update()
	assert !block_of(a, root).needs_rerender
}
