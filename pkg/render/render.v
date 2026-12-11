// Module render is Bevy's `bevy_render` on sokol_gfx: a render sub-app fed
// by `volery.extract`, the render sets in Bevy 0.20's order, the GPU
// device set up from a window's native handles (D2's split: this module
// never imports SDL), and the frame loop that clears and presents each
// window. Phase items, pipelines and batching build on it (T12–T14).
// Only this module imports `volery.internal.sokol_gfx` (D3).
@[has_globals]
module render

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.image
import volery.shaders.gen
import volery.pkg.extract
import volery.internal.sokol_gfx as sg
import volery.pkg.time as vtime
import volery.pkg.window
import volery.pkg.log as vlog
import log

// render_app labels the render sub-app (Bevy's `RenderApp`).
pub const render_app = app.app_label('RenderApp')

// render_schedule labels the render world's main schedule (Bevy's
// `Render`).
pub const render_schedule = ecs.schedule_label('Render')

// RenderSystems are the render sets, chained in Bevy 0.20's order.
pub enum RenderSystems {
	extract_commands
	prepare_assets
	prepare_meshes
	create_views
	specialize
	prepare_views
	queue
	phase_sort
	prepare
	render
	cleanup
	post_cleanup
}

// ExtractedWindow is a window as the render world sees it.
pub struct ExtractedWindow {
pub:
	entity       ecs.Entity
	handles      window.SurfaceHandles
	width        int
	height       int
	clear_color  [4]f32 = [f32(0.1), 0.1, 0.12, 1.0]!
	primary      bool
	present_mode window.PresentMode
}

// RenderContext is the render world's own state: the extracted windows
// (Bevy's `ExtractedWindows`), the clear colour of windows without a
// camera, and the device. It is one heap object shared by the extract
// function and the render systems instead of type-keyed resources: on the
// pinned V, resources inserted from this module were not found again by
// type in the extract closure (cross-module generic identity bug).
@[heap]
pub struct RenderContext {
pub mut:
	windows []ExtractedWindow
	// clear_color is `ClearColor` sRGB-encoded (for swapchains),
	// clear_linear the same in linear RGBA (for main textures).
	clear_color  [4]f32 = [f32(0.1), 0.1, 0.12, 1.0]!
	clear_linear [4]f32 = [f32(0.01), 0.01, 0.013, 1.0]!
	device       RenderDevice
	// capabilities is what the device supports (set when it is ready).
	capabilities RenderCapabilities
	// refused_effects names the effects already logged as unsupported.
	refused_effects map[string]bool
	globals         GlobalsUniform
	texture_cache   TextureCache
	// fallback is Bevy's `FallbackImage` (opaque white), `fallback_zero`
	// its transparent black variant; both exist once the device is ready.
	fallback      ?FallbackImage
	fallback_zero ?FallbackImage
	// views are the extracted cameras, in camera order (T13).
	views []ExtractedView
	// linear_3d requests scene-linear float intermediates for complete PBR.
	// Plugins opt in before extraction; generic-only Phase 5 apps keep their
	// original LDR/in-shader-tonemapping policy.
	linear_3d             bool
	before_view_hooks     []BeforeViewHook
	background_view_hooks []ViewDrawHook
	view_hooks            []ViewDrawHook
	overlay_view_hooks    []ViewDrawHook
	view_batch_hooks      []ViewBatchHook
	depth_texture_queries []ViewDepthTextureQuery
	split_queries         []ViewMainPassSplitQuery
	// open_view_pass is the view main pass the draw hooks run in.
	open_view_pass   ?OpenViewPass
	prepass_textures ?ViewPrepassTexturesFn
	auto_exposure    ?ViewAutoExposureFn
	// shaders are the engine's generated shader variants for the device's
	// dialect; none on backends without one (the dummy backend).
	shaders ?ShaderVariants
	blit    BlitPipelines
	// ids are the main-world component ids of render's own components,
	// registered in `build`: from the extract closure, the pinned V
	// resolves generic calls on this module's types to the wrong type.
	ids RenderComponentIds
	// image_targets are the render-attachment textures of images that
	// cameras draw to, by asset key.
	image_targets map[string]Texture
	// pending_screenshots are the paths of screenshots to take this frame.
	pending_screenshots []string
	// pending_window_screenshots are the paths requested for a specific
	// window, by window entity bits.
	pending_window_screenshots  map[u64][]string
	pending_texture_screenshots []TextureScreenshot
	// diagnostics records CPU time per render stage when
	// `RenderDiagnosticsPlugin` is added (Bevy's `DiagnosticsRecorder`).
	diagnostics &RenderDiagnosticsRecorder = unsafe { nil }
mut:
	sampler              ?Sampler
	device_cleanup_hooks []DeviceCleanupHook
}

// default_sampler returns the sampler of images that use the default
// (Bevy's `DefaultImageSampler`, linear).
pub fn (mut c RenderContext) default_sampler() !Sampler {
	if s := c.sampler {
		return s
	}
	s := create_sampler(SamplerDescriptor{})!
	c.sampler = s
	return s
}

// on_device_ready creates the resources that need a device.
fn (mut c RenderContext) on_device_ready() ! {
	c.capabilities = RenderCapabilities{
		...RenderCapabilities.from(c.device.backend, sg.query_features(), sg.query_limits())
		compressed_image_formats: compressed_image_formats()
	}
	if sg.query_pixelformat(.r32f).blend {
		c.capabilities = c.capabilities.with(.float32_blend)
	}
	image.set_supported_compressed_formats(c.capabilities.compressed_image_formats)
	log.info('device ${c.device.backend}: ${c.capabilities.features}, ${c.capabilities.max_fragment_images} fragment images')
	if d := dialect_for(c.device.backend) {
		c.shaders = ShaderVariants{
			table:   gen.table()
			dialect: d
		}
	}
	c.fallback = FallbackImage.new([u8(255), 255, 255, 255])!
	c.fallback_zero = FallbackImage.new([u8(0), 0, 0, 0])!
}

// init_headless sets the device up without a window (sokol's dummy
// backend in tests, or offscreen rendering), for render-world tests.
pub fn (mut c RenderContext) init_headless() ! {
	if c.device.ready {
		return
	}
	mut desc := sg.default_desc()
	$if macos || ios {
		$if !test && !volery_sokol_dummy ?&& !volery_gl ? {
			// sokol's Metal backend needs the device even without a window.
			desc.environment.metal.device = sg.metal_device()
		}
	}
	sg.setup(&desc)
	c.device.backend = sg.query_backend()
	c.device.ready = true
	c.on_device_ready()!
}

// RenderComponentIds holds main-world component ids (see
// `RenderContext.ids`).
pub struct RenderComponentIds {
pub mut:
	screenshot  ecs.ComponentId
	msaa        ecs.ComponentId
	hdr         ecs.ComponentId
	tonemapping ecs.ComponentId
	deband      ecs.ComponentId
	grading     ecs.ComponentId
}

// RenderPlugin creates the render sub-app (Bevy's `RenderPlugin`).
pub struct RenderPlugin {}

fn render_base_schedule() &ecs.Schedule {
	mut s := ecs.Schedule.new(render_schedule)
	s.configure_sets(ecs.chain_sets([
		ecs.IntoSetConfigs(ecs.set(RenderSystems.extract_commands)),
		ecs.set(RenderSystems.prepare_assets),
		ecs.set(RenderSystems.prepare_meshes),
		ecs.set(RenderSystems.create_views),
		ecs.set(RenderSystems.specialize),
		ecs.set(RenderSystems.prepare_views),
		ecs.set(RenderSystems.queue),
		ecs.set(RenderSystems.phase_sort),
		ecs.set(RenderSystems.prepare),
		ecs.set(RenderSystems.render),
		ecs.set(RenderSystems.cleanup),
		ecs.set(RenderSystems.post_cleanup),
	]))
	// Render systems run on the main thread: sokol is single-threaded.
	s.executor = .single_threaded
	return s
}

// build adds the render sub-app, window extraction and the frame loop.
pub fn (p RenderPlugin) build(mut a app.App) {
	// A sequential app must not inherit live resources or prepared stores.
	shutdown()
	render_asset_stores.clear()
	window.set_surface_cleanup_hooks(window.SurfaceCleanupHooks{
		before_destroy:  release_window
		before_shutdown: shutdown
	})
	mut ctx := &RenderContext{}
	{
		mut w := a.world_mut()
		ctx.ids = RenderComponentIds{
			screenshot:  w.register_component[Screenshot]()
			msaa:        w.register_component[Msaa]()
			hdr:         w.register_component[Hdr]()
			tonemapping: w.register_component[Tonemapping]()
			deband:      w.register_component[DebandDither]()
			grading:     w.register_component[ColorGrading]()
		}
	}
	ctx_ptr := voidptr(ctx)
	_ = ecs.system(PresentWindows{})
	a.add_plugins(extract.ExtractPlugin{
		label:          render_app
		schedule_label: render_schedule
		extract_set:    ecs.set(RenderSystems.extract_commands)
		despawn_set:    ecs.set(RenderSystems.post_cleanup)
		base_schedule:  render_base_schedule
		pre_extract:    fn [ctx_ptr] (mut main ecs.World, mut sub ecs.World) {
			mut c := unsafe { &RenderContext(ctx_ptr) }
			extract_windows(mut main, mut c)
			c.reconcile_device_window()
			extract_views(mut main, mut c)
			extract_screenshots(mut main, mut c)
		}
	})
	mut sub := a.sub_app_mut(render_app)
	sub.set_update_schedule(render_schedule)
	sub.add_systems(render_schedule, ecs.system(PresentWindows{
		ctx: ctx_ptr
	}).in_set(ecs.set(RenderSystems.render)))
	sub.add_systems(render_schedule, ecs.system(UpdateTextureCache{
		ctx: ctx_ptr
	}).in_set(ecs.set(RenderSystems.cleanup)))
	if window.bench_enabled() {
		sub.add_systems(render_schedule, ecs.system(BenchFrameWait{
			ctx: ctx_ptr
		}).in_set(ecs.set(RenderSystems.extract_commands)))
	}
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractGlobals{
		ctx: ctx_ptr
	}))
	contexts[render_app.name] = ctx_ptr
	// Phases and the pipeline cache come with the render core, as in Bevy.
	a.add_plugins(PhasePlugin{})
}

// UpdateTextureCache ages the texture cache (Bevy's
// `update_texture_cache_system`).
struct UpdateTextureCache {
	ctx voidptr
mut:
	main ecs.MainThread
}

fn (mut s UpdateTextureCache) run() ! {
	mut ctx := unsafe { &RenderContext(s.ctx) }
	ctx.texture_cache.update()
}

struct GlobalsParams {
	time  ecs.Res[vtime.Time[vtime.Empty]] @[optional]
	count ecs.Res[app.FrameCount]          @[optional]
}

// ExtractGlobals copies time and the frame count into the globals
// uniform (Bevy's `extract_frame_count` and `extract_time` into
// `prepare_globals_buffer`).
struct ExtractGlobals {
	ctx voidptr
mut:
	main extract.Extract[GlobalsParams]
}

fn (mut s ExtractGlobals) run() ! {
	mut ctx := unsafe { &RenderContext(s.ctx) }
	p := s.main.get()
	if t := p.time.opt() {
		ctx.globals.time = t.elapsed_secs_wrapped()
		ctx.globals.delta_time = t.delta_secs()
	}
	if c := p.count.opt() {
		ctx.globals.frame_count = c.count
	}
}

// contexts maps sub-app names to their render context (one render app per
// process in practice).
__global contexts = map[string]voidptr{}

// render_asset_stores maps `G`'s type name to its `RenderAssets[G]`, so
// draw code finds prepared assets without a type-keyed resource lookup
// (pinned-V cross-module generic identity bug, see `RenderContext`).
__global render_asset_stores = map[string]voidptr{}

// context returns the render context of the app's render sub-app.
pub fn context() &RenderContext {
	p := contexts[render_app.name] or { panic('render: RenderPlugin was not added') }
	return unsafe { &RenderContext(p) }
}

// extract_windows copies every window with a surface into
// the render context (Bevy's `extract_windows`). It works through
// component ids: generic world calls from this closure are avoided (pinned
// V cross-module generic bugs).
fn extract_windows(mut main ecs.World, mut ctx RenderContext) {
	surf_id := main.register_component[window.WindowSurface]()
	win_id := main.register_component[window.Window]()
	primary_id := main.register_component[window.PrimaryWindow]()
	clear := ctx.clear_color
	mut out := []ExtractedWindow{}
	for e in main.entities_with_id(surf_id) {
		sp := main.get_by_id(e, surf_id) or { continue }
		wp := main.get_by_id(e, win_id) or { continue }
		s := unsafe { &window.WindowSurface(sp) }
		w := unsafe { &window.Window(wp) }
		out << ExtractedWindow{
			entity:       e
			handles:      s.handles
			width:        int(w.resolution.physical_width())
			height:       int(w.resolution.physical_height())
			clear_color:  clear
			primary:      main.get_by_id(e, primary_id) != none
			present_mode: w.present_mode
		}
	}
	ctx.windows = out
}

// RenderDevice is the GPU device (Bevy's `RenderDevice`): sokol set up on
// the first window's surface, then one `WindowSurfaceState` per window
// (Bevy's `WindowSurfaces`). Metal shares one MTLDevice and gives each
// window its own layer state; D3D11 shares one device and gives each
// window its own swapchain; GL shares the window backend's one context and
// makes it current on each window before its pass.
pub struct RenderDevice {
pub mut:
	ready   bool
	backend sg.Backend
	// surface, width, height and window_entity are the owner window's:
	// the surface the device was set up on, handed to another window when
	// the owner closes while others stay open.
	surface       ?window.SurfaceHandles
	width         int
	height        int
	window_entity ecs.Entity
	// surfaces are every window's, by window entity bits.
	surfaces map[u64]WindowSurfaceState
}

// WindowSurfaceState is one window's surface on the device: the handles
// from the window backend and the glue's per-window state (a Metal layer
// surface or a D3D11 swapchain; nil on GL).
pub struct WindowSurfaceState {
pub:
	handles window.SurfaceHandles
pub mut:
	native voidptr
	width  int
	height int
}

fn color_format(surface window.SurfaceHandles) sg.PixelFormat {
	return match surface {
		window.MetalSurface, window.D3d11Surface { .bgra8 }
		window.GlSurface { .rgba8 }
	}
}

// init sets sokol up on `w`'s surface, which becomes the owner.
fn (mut d RenderDevice) init(w ExtractedWindow) ! {
	mut desc := sg.default_desc()
	desc.environment.defaults.color_format = color_format(w.handles)
	desc.environment.defaults.depth_format = .depth_stencil
	desc.environment.defaults.sample_count = 1
	match w.handles {
		window.MetalSurface {
			desc.environment.metal.device = sg.metal_device()
		}
		window.GlSurface {
			if make_current := w.handles.make_current {
				make_current()
			}
		}
		window.D3d11Surface {
			if !sg.d3d11_device_create() {
				return error('render: D3D11 device creation failed')
			}
			desc.environment.d3d11.device = sg.d3d11_glue_device()
			desc.environment.d3d11.device_context = sg.d3d11_glue_device_context()
		}
	}
	sg.setup(&desc)
	d.backend = sg.query_backend()
	d.surface = w.handles
	d.width = w.width
	d.height = w.height
	d.window_entity = w.entity
	d.ready = true
	d.ensure_surface(w)!
}

// ensure_surface creates `w`'s surface state on first sight and resizes it
// to the window's physical size.
fn (mut d RenderDevice) ensure_surface(w ExtractedWindow) ! {
	key := w.entity.to_bits()
	if key !in d.surfaces {
		mut native := unsafe { nil }
		match w.handles {
			window.MetalSurface {
				native = sg.metal_surface_create(w.handles.layer)
				sg.metal_surface_resize(native, w.width, w.height)
			}
			window.D3d11Surface {
				native = sg.d3d11_surface_create(w.handles.hwnd, w.width, w.height)
				if native == unsafe { nil } {
					return error('render: D3D11 swapchain creation failed')
				}
			}
			window.GlSurface {}
		}
		d.surfaces[key] = WindowSurfaceState{
			handles: w.handles
			native:  native
			width:   w.width
			height:  w.height
		}
		return
	}
	mut st := d.surfaces[key] or { return }
	if st.width == w.width && st.height == w.height {
		return
	}
	st.width = w.width
	st.height = w.height
	match st.handles {
		window.MetalSurface { sg.metal_surface_resize(st.native, w.width, w.height) }
		window.D3d11Surface { sg.d3d11_surface_resize(st.native, w.width, w.height) }
		window.GlSurface {}
	}
	d.surfaces[key] = st
	if w.entity == d.window_entity {
		d.width = w.width
		d.height = w.height
	}
}

// remove_surface releases a window's surface state. When the owner goes
// while other windows stay, another window becomes the owner. It returns
// whether surfaces remain.
fn (mut d RenderDevice) remove_surface(entity ecs.Entity) bool {
	key := entity.to_bits()
	if st := d.surfaces[key] {
		destroy_native_surface(st)
		d.surfaces.delete(key)
	}
	if entity == d.window_entity {
		for bits, st in d.surfaces {
			d.window_entity = ecs.Entity.from_bits(bits)
			d.surface = st.handles
			d.width = st.width
			d.height = st.height
			break
		}
	}
	return d.surfaces.len > 0
}

fn destroy_native_surface(st WindowSurfaceState) {
	match st.handles {
		window.MetalSurface { sg.metal_surface_destroy(st.native) }
		window.D3d11Surface { sg.d3d11_surface_destroy(st.native) }
		window.GlSurface {}
	}
}

// destroy_surfaces releases every window's surface state.
fn (mut d RenderDevice) destroy_surfaces() {
	for _, st in d.surfaces {
		destroy_native_surface(st)
	}
	d.surfaces.clear()
}

// swapchain returns `w`'s swapchain for its pass. On GL it first makes the
// shared context current on the window.
// frame_end_dependency is the native texture the frame's last pass wrote
// (the last window's depth texture on Metal; nil elsewhere), which orders
// the GPU timer's end mark after the frame.
fn (d &RenderDevice) frame_end_dependency(windows []ExtractedWindow) voidptr {
	if windows.len == 0 {
		return unsafe { nil }
	}
	st := d.surfaces[windows.last().entity.to_bits()] or { return unsafe { nil } }
	return match st.handles {
		window.MetalSurface { sg.metal_surface_depth_texture(st.native) }
		else { unsafe { nil } }
	}
}

fn (d &RenderDevice) swapchain(w ExtractedWindow) sg.Swapchain {
	st := d.surfaces[w.entity.to_bits()] or { return sg.Swapchain{} }
	mut sc := sg.Swapchain{
		width:        st.width
		height:       st.height
		sample_count: 1
		color_format: color_format(st.handles)
		depth_format: .depth_stencil
	}
	match st.handles {
		window.MetalSurface {
			// The call blocks until the layer has a free drawable: the
			// bench mode counts that as waiting for the display.
			if window.bench_enabled() {
				t := window.bench_now()
				sc.metal.current_drawable = sg.metal_surface_next_drawable(st.native)
				window.bench_add_display_wait(t)
				vlog.bench_add('drawable_wait', window.bench_now() - t)
			} else {
				sc.metal.current_drawable = sg.metal_surface_next_drawable(st.native)
			}
			sc.metal.depth_stencil_texture = sg.metal_surface_depth_texture(st.native)
		}
		window.D3d11Surface {
			sc.d3d11.render_view = sg.d3d11_surface_render_view(st.native)
			sc.d3d11.depth_stencil_view = sg.d3d11_surface_depth_stencil_view(st.native)
		}
		window.GlSurface {
			if make_current := st.handles.make_current {
				make_current()
			}
		}
	}
	return sc
}

// present shows `w`'s frame after the commit; sokol already presented
// Metal drawables at the end of their passes. `vsync` waits for the
// display: with several windows only the last one presented waits, so
// they do not wait in turn.
fn (d &RenderDevice) present(w ExtractedWindow, vsync bool) {
	st := d.surfaces[w.entity.to_bits()] or { return }
	bench := window.bench_enabled()
	t := if bench { window.bench_now() } else { u64(0) }
	defer {
		if bench {
			window.bench_add_display_wait(t)
		}
	}
	match st.handles {
		window.MetalSurface {}
		window.D3d11Surface {
			sg.d3d11_surface_present(st.native, vsync)
		}
		window.GlSurface {
			if make_current := st.handles.make_current {
				make_current()
			}
			if set_interval := st.handles.set_swap_interval {
				set_interval(if vsync { 1 } else { 0 })
			}
			st.handles.swap()
		}
	}
}

// wants_vsync reports whether a present mode waits for the display.
fn wants_vsync(mode window.PresentMode) bool {
	return mode !in [.auto_no_vsync, .immediate]
}

// PresentWindows clears and presents each window (the part of Bevy's
// `render_system` that submits and presents; camera passes run before it
// from T13).
pub struct PresentWindows {
	ctx voidptr
mut:
	main ecs.MainThread
}

// run draws the frame: every window's views and composite, one commit,
// then each window's present.
pub fn (mut s PresentWindows) run() ! {
	mut ctx := unsafe { &RenderContext(s.ctx) }
	windows := ctx.windows
	if windows.len == 0 {
		return
	}
	mut dev := &ctx.device
	if !dev.ready {
		// The device is set up on the first extracted window; extraction
		// order is not ownership afterwards (see `remove_surface`).
		dev.init(windows[0])!
		ctx.on_device_ready()!
	}
	for w in windows {
		dev.ensure_surface(w)!
	}
	ctx.draw_windows(windows)!
}
