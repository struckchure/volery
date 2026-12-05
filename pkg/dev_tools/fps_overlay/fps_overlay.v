// Port of Bevy 0.20's `bevy_dev_tools/src/fps_overlay.rs`: the frame rate
// in a corner of the window, with a frame time graph below it.
//
// Volery: the graph is `frame_time_graph`'s material node with its values in
// an image (see there); its node keeps Bevy's sizes (6 × 2 font sizes).
// `customize_overlay` writes `TextFont` and `TextColor` on the text and its
// span instead of Bevy's `TextUiWriter`.
module fps_overlay

import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.diagnostic
import volery.pkg.dev_tools.frame_time_graph
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.log as vlog
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.ui

const logger = vlog.target('volery.dev_tools.fps_overlay')

// fps_overlay_zindex is the global z-index of the overlay (Bevy's
// `FPS_OVERLAY_ZINDEX`), above everything else.
pub const fps_overlay_zindex = int(max_i32) - 32

// min_safe_interval: a shorter refresh interval logs a warning.
const min_safe_interval = 50 * time.millisecond

// The graph's size in font sizes.
const frame_time_graph_width_scale = f32(6.0)
const frame_time_graph_height_scale = f32(2.0)

// FpsOverlayPlugin shows the frame rate and a frame time graph on top of
// the UI (Bevy's `FpsOverlayPlugin`). It adds
// `diagnostic.FrameTimeDiagnosticsPlugin` and the graph plugin when they are
// missing; the app needs the UI and its renderer.
pub struct FpsOverlayPlugin {
pub:
	config FpsOverlayConfig
}

// FpsOverlaySystems orders the overlay's systems (Bevy's set).
pub enum FpsOverlaySystems {
	// customize applies a changed `FpsOverlayConfig`.
	customize
	// update_text writes the frame rate.
	update_text
}

// FpsOverlayConfig configures the overlay (Bevy's resource); change it at
// run time to restyle or hide the overlay.
pub struct FpsOverlayConfig {
pub mut:
	// text_config is the text's font and size.
	text_config text.TextFont = text.TextFont.from_font_size(text.FontSize.px(32))
	// text_color is the text's colour.
	text_color color.Color = color.color_white
	// enabled shows the text.
	enabled bool = true
	// refresh_interval is how often the text is updated.
	refresh_interval time.Duration = 100 * time.millisecond
	// frame_time_graph_config configures the graph.
	frame_time_graph_config FrameTimeGraphConfig = FrameTimeGraphConfig.target_fps(60)
}

// FrameTimeGraphConfig configures the frame time graph (Bevy's struct).
pub struct FrameTimeGraphConfig {
pub mut:
	// enabled shows the graph.
	enabled bool = true
	// min_fps is the frame rate at the top of the graph (red).
	min_fps f32 = 30
	// target_fps is the frame rate at the bottom of the graph (green).
	target_fps f32 = 60
}

// FrameTimeGraphConfig.target_fps returns the default config for
// `target_fps`.
pub fn FrameTimeGraphConfig.target_fps(target_fps f32) FrameTimeGraphConfig {
	return FrameTimeGraphConfig{
		target_fps: target_fps
	}
}

// FpsText marks the overlay's text (Bevy's private component).
pub struct FpsText {}

// FrameTimeGraph marks the overlay's graph node.
pub struct FrameTimeGraph {}

// build adds the overlay.
pub fn (p FpsOverlayPlugin) build(mut a app.App) {
	if !a.is_plugin_added[diagnostic.FrameTimeDiagnosticsPlugin]() {
		a.add_plugins(diagnostic.FrameTimeDiagnosticsPlugin{})
	}
	if !a.is_plugin_added[frame_time_graph.FrameTimeGraphPlugin]() {
		a.add_plugins(frame_time_graph.FrameTimeGraphPlugin{})
	}
	if p.config.refresh_interval < min_safe_interval {
		logger.warn('Low refresh interval (${p.config.refresh_interval}) may degrade performance. Min recommended: ${min_safe_interval}.')
	}
	a.insert_resource(p.config)
	a.insert_resource(frame_time_graph.FrameTimeGraphEnabled{p.config.frame_time_graph_config.enabled})
	a.configure_sets(app.update, ecs.set(FpsOverlaySystems.customize).before(ecs.set(FpsOverlaySystems.update_text)))
	a.add_systems(app.startup, ecs.system(Setup{}))
	a.add_systems(app.update, ecs.system(ToggleDisplay{}).run_if(ecs.resource_changed[FpsOverlayConfig]()).in_set(ecs.set(FpsOverlaySystems.customize)))
	a.add_systems(app.update, ecs.system(CustomizeOverlay{}).run_if(ecs.resource_changed[FpsOverlayConfig]()).in_set(ecs.set(FpsOverlaySystems.customize)))
	a.add_systems(app.update, ecs.system(UpdateText{}).run_if(vtime.on_real_timer(p.config.refresh_interval)).in_set(ecs.set(FpsOverlaySystems.update_text)))
}

struct Setup {
mut:
	commands ecs.Commands
	config   ecs.Res[FpsOverlayConfig]
	graphs   ecs.ResMut[frame_time_graph.FrameTimeGraphs]
	images   ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut s Setup) run() ! {
	cfg := s.config.get()
	root := s.commands.spawn(ui.Node{
		// The overlay must not move other UI nodes.
		position_type:  .absolute
		flex_direction: .column
	})
		.insert(ui.GlobalZIndex{fps_overlay_zindex})
		.insert(picking.pickable_ignore)
		.id()
	label := s.commands.spawn(ui.Text{'FPS: '})
		.insert(cfg.text_config)
		.insert(text.TextColor{cfg.text_color})
		.insert(FpsText{})
		.insert(picking.pickable_ignore)
		.insert(ecs.ChildOf{root})
		.id()
	s.commands.spawn(text.TextSpan{''})
		.insert(cfg.text_config)
		.insert(text.TextColor{cfg.text_color})
		.insert(ecs.ChildOf{label})
	// Bevy's TODO: needs a better design that works with responsive sizing.
	font_size := f32(20)
	gc := cfg.frame_time_graph_config
	mut graphs := s.graphs.get_mut()
	mut images := s.images.get_mut()
	values := frame_time_graph.add_graph(mut graphs, mut images, diagnostic.default_max_history_length)
	uniform := frame_time_graph.FrameTimeGraphConfigUniform.new(gc.target_fps, gc.min_fps,
		true)
	s.commands.spawn(ui.Node{
		width:   ui.px(font_size * frame_time_graph_width_scale)
		height:  ui.px(font_size * frame_time_graph_height_scale)
		display: if gc.enabled { ui.Display.flex } else { ui.Display.none }
	})
		.insert(picking.pickable_ignore)
		.insert(uniform.material_node(values))
		.insert(FrameTimeGraph{})
		.insert(ecs.ChildOf{root})
}

struct UpdateText {
mut:
	store       ecs.Res[diagnostic.DiagnosticsStore]
	label_query ecs.Query[FpsLabel]
	spans       ecs.Query[SpanOf]
}

struct FpsLabel {
	e ecs.Entity
	_ ecs.With[FpsText]
}

struct SpanOf {
	span   ecs.Mut[text.TextSpan]
	parent &ecs.ChildOf
}

fn (mut s UpdateText) run() ! {
	label := s.label_query.single() or { return }
	fps := s.store.get().get(diagnostic.fps) or { return }
	value := fps.smoothed() or { return }
	formatted := '${value:.2f}'
	for mut item in s.spans.iter_mut() {
		if item.parent.parent == label.e && item.span.get().text != formatted {
			mut span := item.span.get_mut()
			span.text = formatted
		}
	}
}

struct StyledLabel {
	e     ecs.Entity
	font  ecs.Mut[text.TextFont]
	color ecs.Mut[text.TextColor]
	_     ecs.With[FpsText]
}

struct StyledSpan {
	font      ecs.Mut[text.TextFont]
	color     ecs.Mut[text.TextColor]
	parent    &ecs.ChildOf
	_         ecs.With[text.TextSpan]
	not_label ecs.Without[FpsText]
}

struct CustomizeOverlay {
mut:
	config      ecs.Res[FpsOverlayConfig]
	label_query ecs.Query[StyledLabel]
	spans       ecs.Query[StyledSpan]
}

// run restyles the overlay's text and its span (Bevy's `for_each_font` and
// `for_each_color` over the text's sections).
fn (mut s CustomizeOverlay) run() ! {
	cfg := s.config.get()
	mut labels := map[u64]bool{}
	for mut l in s.label_query.iter_mut() {
		labels[l.e.to_bits()] = true
		mut f := l.font.get_mut()
		unsafe {
			*f = cfg.text_config
		}
		mut c := l.color.get_mut()
		c.color = cfg.text_color
	}
	for mut sp in s.spans.iter_mut() {
		if sp.parent.parent.to_bits() !in labels {
			continue
		}
		mut f := sp.font.get_mut()
		unsafe {
			*f = cfg.text_config
		}
		mut c := sp.color.get_mut()
		c.color = cfg.text_color
	}
}

struct TextNode {
	node      ecs.Mut[ui.Node]
	info      &ui.ComputedUiRenderTargetInfo
	_         ecs.With[FpsText]
	not_graph ecs.Without[FrameTimeGraph]
}

struct GraphNode {
	node     ecs.Mut[ui.Node]
	_        ecs.With[FrameTimeGraph]
	not_text ecs.Without[FpsText]
}

struct ToggleDisplay {
mut:
	config  ecs.Res[FpsOverlayConfig]
	text    ecs.Query[TextNode]
	graph   ecs.Query[GraphNode]
	rem     ecs.Res[text.RemSize] @[optional]
	enabled ecs.ResMut[frame_time_graph.FrameTimeGraphEnabled]
}

fn (mut s ToggleDisplay) run() ! {
	cfg := s.config.get()
	mut t := s.text.single_mut() or { return }
	mut g := s.graph.single_mut() or { return }
	mut tn := t.node.get_mut()
	tn.display = if cfg.enabled { ui.Display.flex } else { ui.Display.none }
	mut gn := g.node.get_mut()
	s.enabled.get_mut().enabled = cfg.frame_time_graph_config.enabled
	if cfg.frame_time_graph_config.enabled {
		// Scale the graph with the overlay's font size.
		rem := if r := s.rem.opt() { *r } else { text.RemSize{} }
		info := t.info
		logical := math.vec2(f32(info.physical_size.x) / info.scale_factor, f32(info.physical_size.y) / info.scale_factor)
		font_size := cfg.text_config.font_size.eval(logical, rem)
		gn.width = ui.px(font_size * frame_time_graph_width_scale)
		gn.height = ui.px(font_size * frame_time_graph_height_scale)
		gn.display = ui.Display.flex
	} else {
		gn.display = ui.Display.none
	}
}
