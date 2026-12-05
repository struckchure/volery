// Port of Bevy 0.20's `bevy_dev_tools/src/frame_time_graph`: a UI material
// that draws the recent frame times as bars, used by the FPS overlay.
//
// Divergences: Bevy's `FrametimeGraphMaterial` is an asset holding a storage
// buffer of frame times and a config uniform. Volery's UI materials carry
// four floats per node and one optional image (`quads.MaterialNode`), so the
// config is the node's params (`proportional_width` picks one of two
// registered materials) and the frame times live in a `capacity × 1`
// rgba32_float image, which also works on GL 4.1 (no storage buffers there;
// Bevy has no graph on WebGL2).
module frame_time_graph

import encoding.binary
import math as stdmath
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.diagnostic
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.ui_render.quads

// shader_module is the graph's shader (shaders/dev_tools/frame_time_graph.glsl).
pub const shader_module = 'dev_tools::frame_time_graph'

// material_key is the graph with bars as wide as their frame time.
pub const material_key = 'dev_tools::frame_time_graph'

// material_key_fixed is the graph with bars of one width.
pub const material_key_fixed = 'dev_tools::frame_time_graph_fixed'

// FrameTimeGraphPlugin registers the graph material and keeps every graph's
// values up to date (Bevy's `FrameTimeGraphPlugin`). It needs
// `diagnostic.FrameTimeDiagnosticsPlugin`.
pub struct FrameTimeGraphPlugin {}

// build registers the materials and the update system.
pub fn (p FrameTimeGraphPlugin) build(mut a app.App) {
	if !a.is_plugin_added[diagnostic.FrameTimeDiagnosticsPlugin]() {
		panic('Requires FrameTimeDiagnosticsPlugin')
	}
	a.add_plugins(quads.UiMaterialPlugin{
		key:           material_key
		shader_module: shader_module
		defs:          ['PROPORTIONAL_WIDTH']
	})
	a.add_plugins(quads.UiMaterialPlugin{
		key:           material_key_fixed
		shader_module: shader_module
	})
	a.init_resource[FrameTimeGraphs]()
	a.add_systems(app.update, ecs.system(UpdateFrameTimeValues{}))
}

// FrameTimeGraphConfigUniform is the graph's configuration (Bevy's struct
// of the same name).
pub struct FrameTimeGraphConfigUniform {
pub:
	// dt_min is the minimum expected delta time.
	dt_min f32
	// dt_max is the maximum expected delta time.
	dt_max      f32
	dt_min_log2 f32
	dt_max_log2 f32
	// proportional_width makes the bars as wide as their delta time.
	proportional_width bool
}

// FrameTimeGraphConfigUniform.new returns the configuration for a target
// and a minimum frame rate.
pub fn FrameTimeGraphConfigUniform.new(target_fps f32, min_fps f32, proportional_width bool) FrameTimeGraphConfigUniform {
	// We want an upper limit that is above the target, otherwise the bars
	// disappear.
	dt_min := f32(1.0) / (target_fps * 1.2)
	dt_max := f32(1.0) / min_fps
	return FrameTimeGraphConfigUniform{
		dt_min:             dt_min
		dt_max:             dt_max
		dt_min_log2:        f32(stdmath.log2(dt_min))
		dt_max_log2:        f32(stdmath.log2(dt_max))
		proportional_width: proportional_width
	}
}

// material_node returns the UI material node that draws a graph with this
// configuration and the values in `values`.
pub fn (c FrameTimeGraphConfigUniform) material_node(values asset.Handle[image.Image]) quads.MaterialNode {
	return quads.MaterialNode{
		material: if c.proportional_width { material_key } else { material_key_fixed }
		params:   [c.dt_min, c.dt_max, c.dt_min_log2, c.dt_max_log2]!
		image:    values
	}
}

// FrameTimeGraphs holds the value images of every graph; the update system
// writes them all (Bevy iterates `Assets<FrametimeGraphMaterial>`). Holding
// the handles here also keeps the images alive.
pub struct FrameTimeGraphs {
pub mut:
	values []asset.Handle[image.Image]
}

// values_image returns an empty value image for up to `capacity` frame
// times, with the nearest sampler the shader's `texelFetch` needs.
pub fn values_image(capacity int) image.Image {
	mut img := image.Image.new(u32(stdmath.max(capacity, 1)), 1, .rgba32_float)
	img.sampler = image.ImageSampler{
		is_default: false
	}
	return img
}

// add_graph creates a value image in `images`, records it and returns it.
pub fn add_graph(mut graphs FrameTimeGraphs, mut images asset.Assets[image.Image], capacity int) asset.Handle[image.Image] {
	h := images.add(values_image(capacity))
	graphs.values << h
	return h
}

// write_values stores frame times in seconds, oldest first, as `.r`, and
// their count as `.g` of the first texel; values past the image's width
// keep only the newest.
pub fn write_values(mut img image.Image, values []f32) {
	width := int(img.width)
	start := if values.len > width { values.len - width } else { 0 }
	n := values.len - start
	for i in 0 .. width {
		v := if i < n { values[start + i] } else { f32(0) }
		off := i * 16
		binary.little_endian_put_u32(mut img.data[off..off + 4], stdmath.f32_bits(v))
		g := if i == 0 { f32(n) } else { f32(0) }
		binary.little_endian_put_u32(mut img.data[off + 4..off + 8], stdmath.f32_bits(g))
	}
}

struct UpdateFrameTimeValues {
mut:
	graphs ecs.Res[FrameTimeGraphs]
	images ecs.ResMut[asset.Assets[image.Image]] @[optional]
	store  ecs.Res[diagnostic.DiagnosticsStore]
	// enabled is the FPS overlay's graph switch, set through
	// `set_frame_time_graph_enabled` (Bevy reads `FpsOverlayConfig` here).
	enabled ecs.Res[FrameTimeGraphEnabled] @[optional]
}

// FrameTimeGraphEnabled turns updating the graphs off when the overlay hides
// them (Bevy reads `FpsOverlayConfig.frame_time_graph_config.enabled`).
pub struct FrameTimeGraphEnabled {
pub mut:
	enabled bool = true
}

fn (mut s UpdateFrameTimeValues) run() ! {
	if e := s.enabled.opt() {
		if !e.enabled {
			return
		}
	}
	graphs := s.graphs.get()
	if graphs.values.len == 0 {
		return
	}
	frame_time := s.store.get().get(diagnostic.frame_time) or { return }
	// Convert from milliseconds.
	values := frame_time.values().map(f32(it / 1000.0))
	mut images := s.images.opt() or { return }
	for h in graphs.values {
		mut img := images.get_mut(h.id) or { continue }
		write_values(mut img, values)
	}
}
