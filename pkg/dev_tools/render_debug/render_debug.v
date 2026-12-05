// Port of Bevy 0.20's `bevy_dev_tools/src/render_debug.rs`: a rendering
// debug overlay that shows the renderer's buffers (prepass depth, normals
// and motion vectors, the deferred G-buffer) over the finished image.
//
// Divergences: Bevy's `DepthPyramid` mode is not ported (no GPU occlusion
// culling, so no depth pyramid, D14). Bevy adds the plugin to
// `DefaultPlugins` with its `render_dev_tools` feature; Volery's
// `DefaultPlugins` holds no render plugins, so an app adds it after
// `pbr.PbrPlugin`. Bevy specialises the pass on the view's mesh-view layout
// (which prepasses it has); here the buffers come from
// `render.ViewPrepassTextures`, and a buffer the view has not drawn this
// frame is treated as missing (magenta, as Bevy's missing ones).
module render_debug

import encoding.binary
import log
import math as stdmath
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.extract
import volery.pkg.input
import volery.pkg.render
import volery.pkg.shader

// shader_module is the overlay's engine shader
// (shaders/dev_tools/debug_overlay.glsl).
pub const shader_module = 'dev_tools::debug_overlay'

// RenderDebugOverlayPlugin adds a rendering debug overlay to visualize
// various renderer buffers (Bevy's `RenderDebugOverlayPlugin`).
//
// The overlay is hidden by default. To control it from the keyboard, insert
// a `RenderDebugOverlayKeybindings` resource with `enable_keybindings` set to
// true. With the default keybindings, F1 enables the overlay and cycles
// through the supported modes, F2 cycles the overlay opacity. The overlay is
// drawn on every 3D camera. Add it after `render.RenderPlugin` and
// `pbr.PbrPlugin`.
pub struct RenderDebugOverlayPlugin {}

// RenderDebugOverlayKeybindings configures the plugin's keyboard shortcuts
// (Bevy's `RenderDebugOverlayKeybindings`). Keybindings are disabled by
// default; F1 cycles the debug modes and F2 the overlay opacity.
pub struct RenderDebugOverlayKeybindings {
pub mut:
	// enable_keybindings is whether to enable the automatic keybindings.
	enable_keybindings bool
	// cycle_mode is the key used to cycle to the next supported debug
	// overlay mode.
	cycle_mode input.KeyCode = .f1
	// cycle_opacity is the key used to cycle the overlay opacity.
	cycle_opacity input.KeyCode = .f2
}

// RenderDebugOverlayEvent configures the render debug overlay (Bevy's
// `RenderDebugOverlayEvent` message).
pub enum RenderDebugOverlayEvent {
	// cycle_mode cycles to the next debug mode.
	cycle_mode
	// cycle_opacity cycles to the next opacity level.
	cycle_opacity
}

// RenderDebugMode is the kind of renderer data to visualize (Bevy's
// `RenderDebugMode`, without `DepthPyramid`).
pub enum RenderDebugMode {
	depth
	normal
	motion_vectors
	deferred
	deferred_base_color
	deferred_emissive
	deferred_metallic_roughness
}

// RenderDebugOverlay configures the render debug overlay on a camera (Bevy's
// `RenderDebugOverlay` component); it overwrites the default
// `GlobalRenderDebugOverlay`.
pub struct RenderDebugOverlay {
pub mut:
	// enabled enables or disables drawing the overlay.
	enabled bool
	// mode is the kind of data to write to the overlay.
	mode RenderDebugMode
	// opacity is the opacity of the overlay, to allow seeing the rendered
	// image underneath.
	opacity f32 = 1.0
}

// GlobalRenderDebugOverlay configures the render debug overlay globally
// (Bevy's `GlobalRenderDebugOverlay` resource); a `RenderDebugOverlay`
// component can overwrite it.
pub struct GlobalRenderDebugOverlay {
pub mut:
	// enabled enables or disables drawing the overlay.
	enabled bool
	// mode is the kind of data to write to the overlay.
	mode RenderDebugMode
	// opacity is the opacity of the overlay.
	opacity f32 = 1.0
}

// cycle_modes are the modes F1 cycles through, in Bevy's order.
const cycle_modes = [RenderDebugMode.depth, .normal, .motion_vectors, .deferred, .deferred_base_color,
	.deferred_emissive, .deferred_metallic_roughness]!

// CameraPrepasses are the prepass markers of one camera, the input of
// Bevy's `is_supported`.
struct CameraPrepasses {
	depth          bool
	normal         bool
	motion_vectors bool
	deferred       bool
}

// supported is Bevy's `is_supported`: a mode is supported when some camera
// has the buffer it shows.
fn supported(mode RenderDebugMode, cameras []CameraPrepasses) bool {
	for c in cameras {
		ok := match mode {
			.depth { c.depth || c.deferred }
			.normal { c.normal || c.deferred }
			.motion_vectors { c.motion_vectors }
			.deferred, .deferred_base_color, .deferred_emissive, .deferred_metallic_roughness {
				c.deferred
			}
		}
		if ok {
			return true
		}
	}
	return false
}

// apply_event updates `config` for one event (the body of Bevy's
// `update_overlay` loop): CycleMode enables the overlay on the first
// supported mode, steps to the next supported one, and disables it after
// the last; CycleOpacity steps 0.5, 0.8, 1.0.
fn apply_event(mut config GlobalRenderDebugOverlay, event RenderDebugOverlayEvent, cameras []CameraPrepasses) {
	match event {
		.cycle_mode {
			if !config.enabled {
				for mode in cycle_modes {
					if supported(mode, cameras) {
						config.enabled = true
						config.mode = mode
						break
					}
				}
			} else {
				current := cycle_modes.index(config.mode)
				mut next := -1
				for i in 1 .. cycle_modes.len {
					idx := (current + i) % cycle_modes.len
					if supported(cycle_modes[idx], cameras) {
						next = idx
						break
					}
				}
				if next < 0 || next <= current {
					config.enabled = false
				} else {
					config.mode = cycle_modes[next]
				}
			}
			if config.enabled {
				log.info('Debug Overlay: ${config.mode}')
			} else {
				log.info('Debug Overlay Disabled')
			}
		}
		.cycle_opacity {
			config.opacity = if config.opacity < 0.5 {
				f32(0.5)
			} else if config.opacity < 0.8 {
				f32(0.8)
			} else if config.opacity < 1.0 {
				f32(1.0)
			} else {
				f32(0.5)
			}
			log.info('Debug Overlay Opacity: ${config.opacity}')
		}
	}
}

// build registers the resources, the message and the two systems, and the
// render side: per-camera extraction and the overlay pass in the
// `debug_overlay` stage.
pub fn (p RenderDebugOverlayPlugin) build(mut a app.App) {
	a.init_resource[GlobalRenderDebugOverlay]()
	a.add_message[RenderDebugOverlayEvent]()
	a.init_resource[RenderDebugOverlayKeybindings]()
	a.add_systems(app.update, ecs.chain([ecs.system(HandleInput{}), ecs.system(UpdateOverlay{})]))
	mut main := a.world_mut()
	ptr := voidptr(&OverlayState{
		component: main.register_component[RenderDebugOverlay]()
	})
	mut ctx := render.context()
	ctx.add_view_batch_hook(fn [ptr] (view &render.ExtractedView, _ &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		mut state := unsafe { &OverlayState(ptr) }
		if stage != .debug_overlay || view.core != .core_3d {
			return source
		}
		config := state.configs[view.entity.to_bits()] or { return source }
		return draw_overlay(config, view, source, mut state, mut ctx)
	})
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &OverlayState(ptr) }
		if s := state.sampler {
			s.destroy()
			state.sampler = none
		}
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractOverlay{ state: ptr }))
}

// HandleInput turns the keybindings into events (Bevy's `handle_input`).
struct HandleInput {
mut:
	keyboard    ecs.Res[input.ButtonInput[input.KeyCode]]
	keybindings ecs.Res[RenderDebugOverlayKeybindings]
	events      ecs.MessageWriter[RenderDebugOverlayEvent]
}

fn (mut s HandleInput) run() ! {
	k := s.keybindings.get()
	if !k.enable_keybindings {
		return
	}
	keyboard := s.keyboard.get()
	if keyboard.just_pressed(k.cycle_mode) {
		s.events.write(.cycle_mode)
	}
	if keyboard.just_pressed(k.cycle_opacity) {
		s.events.write(.cycle_opacity)
	}
}

struct OverlayCamera {
	entity   ecs.Entity
	config   ?&RenderDebugOverlay
	depth    ecs.Has[environment.DepthPrepass]
	normal   ecs.Has[environment.NormalPrepass]
	motion   ecs.Has[environment.MotionVectorPrepass]
	deferred ecs.Has[environment.DeferredPrepass]
	cam      ecs.With[camera.Camera]
}

// UpdateOverlay applies the events to the global configuration and copies
// it onto every camera (Bevy's `update_overlay`).
struct UpdateOverlay {
mut:
	commands ecs.Commands
	events   ecs.MessageReader[RenderDebugOverlayEvent]
	config   ecs.ResMut[GlobalRenderDebugOverlay]
	cameras  ecs.Query[OverlayCamera]
}

fn (mut s UpdateOverlay) run() ! {
	events := s.events.read()
	items := s.cameras.iter().collect()
	if events.len > 0 {
		cameras := items.map(CameraPrepasses{
			depth:          it.depth.value
			normal:         it.normal.value
			motion_vectors: it.motion.value
			deferred:       it.deferred.value
		})
		mut config := s.config.get_mut()
		for event in events {
			apply_event(mut config, event, cameras)
		}
	}
	changed := events.len > 0
	g := s.config.get()
	want := RenderDebugOverlay{
		enabled: g.enabled
		mode:    g.mode
		opacity: g.opacity
	}
	for it in items {
		if existing := it.config {
			if !changed || *existing == want {
				continue
			}
		}
		s.commands.entity(it.entity).insert(want)
	}
}

@[heap]
struct OverlayState {
	component ecs.ComponentId
mut:
	configs map[u64]RenderDebugOverlay
	sampler ?render.Sampler
}

struct ExtractOverlay {
	state voidptr
mut:
	extract ecs.Res[extract.ExtractContext]
}

fn (mut system ExtractOverlay) run() ! {
	mut state := unsafe { &OverlayState(system.state) }
	extract_overlays(system.extract.get().main_world(), mut state)
}

// extract_overlays keeps the enabled cameras' configurations (Bevy's
// `ExtractComponentPlugin::<RenderDebugOverlay>` and the `enabled` checks
// of its prepare and render systems).
fn extract_overlays(main &ecs.World, mut state OverlayState) {
	state.configs.clear()
	for entity in main.entities_with_id(state.component) {
		p := main.get_by_id(entity, state.component) or { continue }
		c := *unsafe { &RenderDebugOverlay(p) }
		if c.enabled {
			state.configs[entity.to_bits()] = c
		}
	}
}

// ViewBuffers are the buffers a view drew this frame (Bevy's
// `MeshPipelineViewLayoutKey` prepass bits).
struct ViewBuffers {
	depth          ?render.Texture
	normal         ?render.Texture
	motion_vectors ?render.Texture
	deferred       ?render.Texture
}

// mode_def is the mode's shader def (Bevy's `specialize`).
fn mode_def(mode RenderDebugMode) string {
	return match mode {
		.depth { 'DEBUG_DEPTH' }
		.normal { 'DEBUG_NORMAL' }
		.motion_vectors { 'DEBUG_MOTION_VECTORS' }
		.deferred { 'DEBUG_DEFERRED' }
		.deferred_base_color { 'DEBUG_DEFERRED_BASE_COLOR' }
		.deferred_emissive { 'DEBUG_DEFERRED_EMISSIVE' }
		.deferred_metallic_roughness { 'DEBUG_DEFERRED_METALLIC_ROUGHNESS' }
	}
}

// overlay_defs returns the program's defs and the buffer it binds in
// view 1 (Bevy's `specialize`: the mode, then the prepass defs that mode
// reads when the view has them).
pub fn overlay_defs(mode RenderDebugMode, has_depth bool, has_normal bool, has_motion bool, has_deferred bool) []shader.ShaderDefVal {
	mut defs := [shader.def_bool(mode_def(mode), true)]
	match mode {
		.depth {
			if has_depth {
				defs << shader.def_bool('DEPTH_PREPASS', true)
			}
			if has_deferred {
				defs << shader.def_bool('DEFERRED_PREPASS', true)
			}
		}
		.normal {
			if has_normal {
				defs << shader.def_bool('NORMAL_PREPASS', true)
			}
			if has_deferred {
				defs << shader.def_bool('DEFERRED_PREPASS', true)
			}
		}
		.motion_vectors {
			if has_motion {
				defs << shader.def_bool('MOTION_VECTOR_PREPASS', true)
			}
		}
		.deferred, .deferred_base_color, .deferred_emissive, .deferred_metallic_roughness {
			if has_deferred {
				defs << shader.def_bool('DEFERRED_PREPASS', true)
			}
		}
	}
	return defs
}

// bound_buffer is the texture the program for `mode` reads in view 1, none
// when it draws magenta.
fn bound_buffer(mode RenderDebugMode, b ViewBuffers) ?render.Texture {
	return match mode {
		.depth {
			b.depth
		}
		.normal {
			if n := b.normal { ?render.Texture(n) } else { b.deferred }
		}
		.motion_vectors {
			b.motion_vectors
		}
		.deferred, .deferred_base_color, .deferred_emissive, .deferred_metallic_roughness {
			b.deferred
		}
	}
}

// overlay_uniform packs Bevy's `RenderDebugOverlayUniform` (opacity,
// mip_level; the block is padded to 16 bytes).
fn overlay_uniform(config RenderDebugOverlay) []u8 {
	mut buf := []u8{len: 16}
	binary.little_endian_put_u32_at(mut buf, stdmath.f32_bits(config.opacity), 0)
	return buf
}

// nearest_sampler is Bevy's `SamplerDescriptor::default()` (nearest).
fn (mut state OverlayState) nearest_sampler() !render.Sampler {
	if s := state.sampler {
		return s
	}
	s := render.create_sampler(render.SamplerDescriptor{
		mag_filter:    .nearest
		min_filter:    .nearest
		mipmap_filter: .nearest
	})!
	state.sampler = s
	return s
}

// draw_overlay is Bevy's `render_debug_overlay`: one fullscreen pass from
// the finished image to a new one of the same format.
fn draw_overlay(config RenderDebugOverlay, view &render.ExtractedView, source render.Texture, mut state OverlayState, mut ctx render.RenderContext) !render.Texture {
	prepass := ctx.view_prepass_textures(render.ViewKey(view.entity.to_bits())) or {
		render.ViewPrepassTextures{}
	}
	buffers := ViewBuffers{
		depth:          prepass.depth
		normal:         prepass.normal
		motion_vectors: prepass.motion_vectors
		deferred:       prepass.deferred
	}
	buffer := bound_buffer(config.mode, buffers)
	defs := overlay_defs(config.mode, buffers.depth != none, buffers.normal != none, buffers.motion_vectors != none,
		buffers.deferred != none)
	d := source.descriptor
	output := ctx.texture_cache.get(render.TextureDescriptor{
		label:  'debug_overlay'
		width:  d.width
		height: d.height
		format: d.format
		usage:  render.TextureUsages{
			render_attachment: true
		}
	})!
	mut cache := render.pipeline_cache()
	id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         'debug_overlay_pipeline'
		shader_module: shader_module
		shader_defs:   defs
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{
				format: d.format
			}]
		}
	})
	cache.block_on_render_pipeline(id)
	if cache.get_render_pipeline(id) == none {
		return error('render_debug: overlay pipeline: ${cache.get_render_pipeline_error(id)}')
	}
	sampler := state.nearest_sampler()!
	mut views := [render.BindGroupView{
		slot: 0
		view: source.view
	}]
	if b := buffer {
		views << render.BindGroupView{
			slot: 1
			view: b.view
		}
	}
	group := render.BindGroup.new(views, [render.BindGroupSampler{
		slot:    0
		sampler: sampler.handle
	}])
	mut pass := render.begin_color_pass(output)!
	pass.set_cached_pipeline(cache, id)
	pass.set_bind_group(0, &group)
	pass.set_uniforms(0, overlay_uniform(config))
	pass.draw(0, 3, 1)
	pass.end()
	return output
}
