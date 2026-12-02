module ui

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.text

// Editable text in a UI node (Bevy's `text_input_layout.rs`): the node is
// sized from `visible_width` / `visible_lines`, the viewport follows its
// content box, and the layout, caret and selection reach `TextLayoutInfo`.

fn editable_test_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(text.TextPlugin{})
	a.add_plugins(UiPlugin{})
	a.add_plugins(camera.VisibilityPlugin{})
	a.init_resource[input_focus.InputFocus]()
	mut w := a.world_mut()
	w.spawn(camera.Camera{
		computed: camera.ComputedCameraValues{
			target_info: camera.RenderTargetInfo{
				physical_size: math.UVec2{400, 300}
				scale_factor:  1
			}
		}
		viewport: camera.Viewport{
			physical_size: math.UVec2{400, 300}
		}
	})
	return a
}

fn spawn_editable(mut a app.App, initial string) ecs.Entity {
	mut w := a.world_mut()
	mut et := text.EditableText.new(initial)
	et.visible_width = 10
	e := w.spawn(et)
	w.insert(e, Node{}) or { panic(err) }
	w.insert(e, TextNodeFlags{}) or { panic(err) }
	w.insert(e, ContentSize{}) or { panic(err) }
	w.insert(e, EditableTextContentSizeState{}) or { panic(err) }
	w.insert(e, text.TextFont.from_font_size(text.FontSize.px(20))) or { panic(err) }
	return e
}

fn test_editable_text_node_layout_caret_and_selection() ! {
	mut a := editable_test_app()
	e := spawn_editable(mut a, 'hello')
	a.update()
	a.update()
	mut w := a.world_mut()
	node := w.get[ComputedNode](e) or { return error('no computed node') }
	// Ten advances of Fira Mono's `0` (12 px at 20 px) by one 24 px line.
	assert node.size.x == 120
	assert node.size.y == 24
	et := w.get[text.EditableText](e) or { return error('no editable text') }
	assert et.viewport.size.x == 120
	assert et.value() == 'hello'
	info := w.get[text.TextLayoutInfo](e) or { return error('no layout info') }
	assert info.glyphs.len == 5
	caret := info.cursor or { return error('no caret') }
	// Not focused: the caret is placed but hidden, at the end of the text.
	assert !caret.visible
	assert caret.rect.min.x == 60
	assert info.selection_rects.len == 0
	mut f := w.resource_mut[input_focus.InputFocus]()
	f.get_mut().set(e, .navigated)
	mut m := w.get_mut[text.EditableText](e) or { return error('gone') }
	m.get_mut().queue_edit(text.TextEdit.new(.left, true))
	a.update()
	w = a.world_mut()
	info2 := w.get[text.TextLayoutInfo](e) or { return error('no layout info') }
	focused_caret := info2.cursor or { return error('no caret') }
	assert focused_caret.visible
	assert focused_caret.rect.max.x - focused_caret.rect.min.x == 4
	assert info2.selection_rects.len == 1
	assert info2.selection_rects[0].min.x == 48
	assert info2.selection_rects[0].max.x == 60
}
