module quads

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.text
import volery.pkg.ui

// An `EditableText` node extracts its glyphs, selection and caret quads
// (Bevy's `extract_text_sections` and `extract_text_cursor`).
fn test_editable_text_extracts_glyphs_selection_and_caret() ! {
	mut a := app.App.new()
	a.add_plugins(text.TextPlugin{})
	a.add_plugins(ui.UiPlugin{})
	a.add_plugins(UiExtractPlugin{})
	a.add_systems(app.post_update, ecs.system(camera.VisibilityPropagate{}).in_set(ecs.set(camera.VisibilitySystems.visibility_propagate)))
	a.init_resource[input_focus.InputFocus]()
	mut w := a.world_mut()
	w.spawn(camera.Camera{
		computed: camera.ComputedCameraValues{
			target_info: camera.RenderTargetInfo{
				physical_size: math.UVec2{200, 100}
				scale_factor:  1
			}
		}
	})
	mut et := text.EditableText.new('abc')
	et.queue_edit(text.TextEdit.new(.left, true))
	e := w.spawn(et)
	w.insert(e, ui.Node{
		width:  ui.px(100)
		height: ui.px(30)
	})!
	w.insert(e, ui.TextNodeFlags{})!
	w.insert(e, ui.ContentSize{})!
	w.insert(e, ui.EditableTextContentSizeState{})!
	w.insert(e, text.TextCursorStyle{})!
	mut f := w.resource_mut[input_focus.InputFocus]()
	f.get_mut().set(e, .navigated)
	a.update()
	a.update()
	nodes := w.get_resource[ExtractedUiNodes]() or { return error('no nodes') }.nodes
	glyphs := nodes.filter(it.flags == flag_textured && it.z_order == z_text)
	selection := nodes.filter(it.flags == 0 && it.z_order == z_text_selection)
	cursor := nodes.filter(it.flags == 0 && it.z_order == z_text_cursor)
	assert glyphs.len == 3
	assert selection.len == 1
	assert cursor.len == 1
	// The selection covers the last glyph; every quad is clipped to the content box.
	assert selection[0].size.x > 0
	c := selection[0].clip or { return error('no clip') }
	assert c.rects.len == 1
}
