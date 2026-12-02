module ui

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.text

fn setup_text_test_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(text.TextPlugin{})
	a.add_plugins(UiPlugin{})
	a.add_plugins(camera.VisibilityPlugin{})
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

fn test_text_node_is_measured_wrapped_and_laid_out() ! {
	mut a := setup_text_test_app()
	mut w := a.world_mut()
	root := w.spawn(Node{
		width:          px(120)
		flex_direction: .column
		align_items:    .start
	})
	long := w.spawn(Text{'the quick brown fox jumps over the lazy dog'})
	w.insert(long, ecs.ChildOf{root})!
	short := w.spawn(Text{'hi'})
	w.insert(short, ecs.ChildOf{root})!
	nowrap := w.spawn(Text{'no wrap here, too wide for the column'})
	w.insert(nowrap, text.TextLayout.no_wrap())!
	w.insert(nowrap, ecs.ChildOf{root})!
	a.update()
	a.update()
	l := w.get[ComputedNode](long) or { return error('no computed node') }
	s := w.get[ComputedNode](short) or { return error('no computed node') }
	n := w.get[ComputedNode](nowrap) or { return error('no computed node') }
	// Wrapped to the column width over several lines
	assert l.size.x <= 120
	assert l.size.y > 2 * s.size.y
	assert s.size.x > 0 && s.size.x < 40
	// NoWrap keeps one line wider than the column
	assert n.size.x > 120
	assert n.size.y == s.size.y
	info := w.get[text.TextLayoutInfo](long) or { return error('no layout info') }
	assert info.glyphs.len > 30
	assert info.size.y > 2 * s.size.y
	flags := w.get[TextNodeFlags](long) or { return error('no flags') }
	assert !flags.needs_measure_fn && !flags.needs_recompute
}

fn test_hit_test_picks_the_topmost_node_and_sets_hovered() ! {
	mut a := setup_text_test_app()
	mut w := a.world_mut()
	root := w.spawn(Node{
		width:  px(200)
		height: px(200)
	})
	w.insert(root, Hovered{})!
	child := w.spawn(Node{
		width:  px(50)
		height: px(50)
	})
	w.insert(child, Hovered{})!
	w.insert(child, ecs.ChildOf{root})!
	a.update()
	stack := w.get_resource[UiStack]() or { return error('no stack') }.uinodes.clone()
	assert ui_hit_test(w, stack, math.vec2(10, 10))? == child
	assert ui_hit_test(w, stack, math.vec2(100, 100))? == root
	assert ui_hit_test(w, stack, math.vec2(300, 10)) == none
}

fn test_changing_text_remeasures() ! {
	mut a := setup_text_test_app()
	mut w := a.world_mut()
	e := w.spawn(Text{'hi'})
	a.update()
	a.update()
	before := (w.get[ComputedNode](e) or { return error('no node') }).size.x
	mut m := w.get_mut[Text](e) or { return error('no text') }
	m.get_mut().text = 'a much longer label'
	a.update()
	after := (w.get[ComputedNode](e) or { return error('no node') }).size.x
	assert after > before * 3
}
