// Module render is Bevy's `bevy_render` on sokol_gfx: a render sub-app fed
// by `volery.extract`, the render sets in Bevy 0.20's order, the GPU
// device set up from a window's native handles (D2's split: this module
// never imports SDL), and the frame loop that clears and presents each
// window. Phase items, pipelines and batching build on it (T12–T14).
// Only this module imports `volery.sys.sokol_gfx` (D3).
@[has_globals]
module render

import volery.app
import volery.ecs
import volery.extract
import volery.sys.sokol_gfx as sg
import volery.window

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
	entity      ecs.Entity
	handles     window.SurfaceHandles
	width       int
	height      int
	clear_color [4]f32 = [f32(0.1), 0.1, 0.12, 1.0]!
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
	windows     []ExtractedWindow
	clear_color [4]f32 = [f32(0.1), 0.1, 0.12, 1.0]!
	device      RenderDevice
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
	ctx := &RenderContext{}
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
		}
	})
	mut sub := a.sub_app_mut(render_app)
	sub.set_update_schedule(render_schedule)
	sub.add_systems(render_schedule, ecs.system(PresentWindows{
		ctx: ctx_ptr
	}).in_set(ecs.set(RenderSystems.render)))
	contexts[render_app.name] = ctx_ptr
}

// contexts maps sub-app names to their render context (one render app per
// process in practice).
__global contexts = map[string]voidptr{}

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
	clear := ctx.clear_color
	mut out := []ExtractedWindow{}
	for e in main.entities_with_id(surf_id) {
		sp := main.get_by_id(e, surf_id) or { continue }
		wp := main.get_by_id(e, win_id) or { continue }
		s := unsafe { &window.WindowSurface(sp) }
		w := unsafe { &window.Window(wp) }
		out << ExtractedWindow{
			entity:      e
			handles:     s.handles
			width:       int(w.resolution.physical_width())
			height:      int(w.resolution.physical_height())
			clear_color: clear
		}
	}
	ctx.windows = out
}

// RenderDevice is the GPU device (Bevy's `RenderDevice`): sokol set up on
// the first window's surface. One surface per process for now (D2).
pub struct RenderDevice {
pub mut:
	ready   bool
	backend sg.Backend
	surface ?window.SurfaceHandles
	width   int
	height  int
}

fn color_format(surface window.SurfaceHandles) sg.PixelFormat {
	return match surface {
		window.MetalSurface, window.D3d11Surface { .bgra8 }
		window.GlSurface { .rgba8 }
	}
}

// init sets sokol up on `w`'s surface.
fn (mut d RenderDevice) init(w ExtractedWindow) ! {
	mut desc := sg.default_desc()
	desc.environment.defaults.color_format = color_format(w.handles)
	desc.environment.defaults.depth_format = .depth_stencil
	desc.environment.defaults.sample_count = 1
	match w.handles {
		window.MetalSurface {
			desc.environment.metal.device = sg.metal_setup(w.handles.layer)
			sg.metal_resize(w.width, w.height)
		}
		window.GlSurface {}
		window.D3d11Surface {
			if !sg.d3d11_setup(w.handles.hwnd, w.width, w.height) {
				return error('render: D3D11 device or swapchain creation failed')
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
	d.ready = true
}

fn (mut d RenderDevice) resize(width int, height int) {
	if width == d.width && height == d.height {
		return
	}
	d.width = width
	d.height = height
	if s := d.surface {
		match s {
			window.MetalSurface { sg.metal_resize(width, height) }
			window.D3d11Surface { sg.d3d11_resize(width, height) }
			window.GlSurface {}
		}
	}
}

// swapchain returns the current swapchain; on Metal it also returns the
// autorelease pool to pop after presenting.
fn (d &RenderDevice) swapchain() (sg.Swapchain, voidptr) {
	s := d.surface or { return sg.Swapchain{}, unsafe { nil } }
	mut sc := sg.Swapchain{
		width:        d.width
		height:       d.height
		sample_count: 1
		color_format: color_format(s)
		depth_format: .depth_stencil
	}
	mut pool := unsafe { nil }
	match s {
		window.MetalSurface {
			pool = sg.metal_pool_push()
			sc.metal.current_drawable = sg.metal_next_drawable()
			sc.metal.depth_stencil_texture = sg.metal_depth_texture()
		}
		window.D3d11Surface {
			sc.d3d11.render_view = sg.d3d11_render_view()
			sc.d3d11.depth_stencil_view = sg.d3d11_depth_stencil_view()
		}
		window.GlSurface {}
	}
	return sc, pool
}

fn (d &RenderDevice) present(pool voidptr) {
	s := d.surface or { return }
	match s {
		window.MetalSurface { sg.metal_pool_pop(pool) }
		window.D3d11Surface { sg.d3d11_present() }
		window.GlSurface { s.swap() }
	}
}

// PresentWindows clears and presents each window (the part of Bevy's
// `render_system` that submits and presents; camera passes run before it
// from T13).
pub struct PresentWindows {
	ctx voidptr
mut:
	main ecs.MainThread
}

// run draws the frame.
pub fn (mut s PresentWindows) run() ! {
	mut ctx := unsafe { &RenderContext(s.ctx) }
	windows := ctx.windows
	if windows.len == 0 {
		return
	}
	mut dev := &ctx.device
	first := windows[0]
	if !dev.ready {
		dev.init(first)!
	}
	dev.resize(first.width, first.height)
	sc, pool := dev.swapchain()
	mut pass := sg.Pass{
		swapchain: sc
	}
	c := first.clear_color
	pass.action.colors[0] = C.sg_color_attachment_action{
		load_action: .clear
		clear_value: sg.Color{c[0], c[1], c[2], c[3]}
	}
	sg.begin_pass(&pass)
	sg.end_pass()
	sg.commit()
	dev.present(pool)
}
