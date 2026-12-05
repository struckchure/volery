module fps_overlay

import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.dev_tools.frame_time_graph
import volery.pkg.diagnostic
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.ui
import volery.pkg.ui_render.quads

fn overlay_app(cfg FpsOverlayConfig) &app.App {
	mut a := app.App.new()
	a.add_plugins(app.FrameCountPlugin{})
	a.add_plugins(vtime.TimePlugin{})
	a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 50}))
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(image.ImagePlugin{})
	a.add_plugins(ui.UiPlugin{})
	a.add_plugins(FpsOverlayPlugin{
		config: cfg
	})
	return a
}

struct LabelRow {
	e    ecs.Entity
	node &ui.Node
	font &text.TextFont
	col  &text.TextColor
	_    ecs.With[FpsText]
}

struct SpanRow {
	span   &text.TextSpan
	font   &text.TextFont
	col    &text.TextColor
	parent &ecs.ChildOf
}

struct GraphRow {
	node &ui.Node
	mat  &quads.MaterialNode
	_    ecs.With[FrameTimeGraph]
}

fn test_overlay_shows_the_smoothed_fps() {
	mut a := overlay_app(FpsOverlayConfig{
		text_color:       color.color_white
		refresh_interval: 50 * time.millisecond
	})
	// The frame time diagnostics and the graph plugin are added for us.
	assert a.is_plugin_added[diagnostic.FrameTimeDiagnosticsPlugin]()
	assert a.is_plugin_added[frame_time_graph.FrameTimeGraphPlugin]()
	for _ in 0 .. 10 {
		a.update()
	}
	mut w := a.world_mut()
	mut labels := w.query[LabelRow]()
	label := labels.single(w) or { panic(err) }
	mut spans := w.query[SpanRow]()
	mut shown := ''
	for s in spans.iter(w) {
		if s.parent.parent == label.e {
			shown = s.span.text
		}
	}
	// 1 / 0.02 s, as Bevy formats it (two decimals).
	assert shown == '50.00'
	mut graphs := w.query[GraphRow]()
	g := graphs.single(w) or { panic(err) }
	assert g.mat.material == frame_time_graph.material_key
	// Sized from the 32 px font on the first frame, when the new config
	// counts as changed (6 × 2 font sizes), as in Bevy.
	assert g.node.width == ui.px(192) && g.node.height == ui.px(64)
	// The graph's values image holds the frame times in seconds.
	h := g.mat.image or { panic('graph without values') }
	img := w.resource[asset.Assets[image.Image]]().get(h.id) or { panic('no image') }
	assert img.width == u32(diagnostic.default_max_history_length)
}

fn test_config_changes_restyle_and_hide() {
	mut a := overlay_app(FpsOverlayConfig{})
	a.update()
	mut w := a.world_mut()
	{
		mut res := w.resource_mut[FpsOverlayConfig]()
		mut cfg := res.get_mut()
		cfg.text_color = color.srgb(1, 0, 0)
		cfg.text_config.font_size = text.FontSize.px(10)
		cfg.enabled = false
		cfg.frame_time_graph_config.enabled = false
	}
	a.update()
	mut labels := w.query[LabelRow]()
	label := labels.single(w) or { panic(err) }
	assert label.node.display == .none
	assert label.col.color == color.srgb(1, 0, 0)
	assert label.font.font_size == text.FontSize.px(10)
	mut spans := w.query[SpanRow]()
	for s in spans.iter(w) {
		if s.parent.parent == label.e {
			assert s.col.color == color.srgb(1, 0, 0)
		}
	}
	mut graphs := w.query[GraphRow]()
	g := graphs.single(w) or { panic(err) }
	assert g.node.display == .none
	assert !w.resource[frame_time_graph.FrameTimeGraphEnabled]().enabled
	// Shown again: the graph follows the font size (6 × 2 of 10 px).
	{
		mut res := w.resource_mut[FpsOverlayConfig]()
		mut cfg := res.get_mut()
		cfg.enabled = true
		cfg.frame_time_graph_config.enabled = true
	}
	a.update()
	g2 := graphs.single(w) or { panic(err) }
	assert g2.node.display == .flex
	assert g2.node.width == ui.px(60) && g2.node.height == ui.px(20)
}
