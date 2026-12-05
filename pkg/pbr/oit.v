@[has_globals]
module pbr

import log
import math as stdmath
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.material
import volery.pkg.render
import volery.pkg.shader

// Order-independent transparency (Bevy's `OrderIndependentTransparencySettings`
// and `OrderIndependentTransparencyPlugin`, bevy_core_pipeline/src/oit, Bevy
// 0.20.1). On a camera with the settings, transparent materials (alpha modes
// `blend`, `premultiplied` and `add`, when the material's `enable_oit` allows
// it) do not blend into the target: each fragment goes into a per-pixel
// linked list in a storage buffer, written from the fragment stage with
// atomics. After the transparent phase a fullscreen resolve sorts each
// pixel's fragments by depth, blends them and composites the result over the
// main texture, then clears the lists for the next frame.
//
// Needs storage buffers written from fragment shaders (Metal, D3D11, GL
// 4.3+); off with one warning elsewhere (GL 4.1), as Bevy's plugin is not
// loaded without `FRAGMENT_WRITABLE_STORAGE`. MSAA is not supported: a
// camera with MSAA logs one error and renders without OIT (D8; Bevy panics).
//
// Volery differences: the heads, nodes, counter and settings share one
// storage buffer per view at view 7 (spec §3.3: the forward shader's only
// free view; sokol storage buffers hold one flexible array of a struct), its
// header written when the buffer is made; Bevy shares one buffer between
// cameras. Fragments behind opaque surfaces are rejected by early fragment
// tests instead of Bevy's depth test by hand. The resolve runs in its own
// pass, the main pass resumed after the transparent phase
// (`render.restart_view_main_pass`), as Bevy's resolve node is its own pass.

// oit_buffer_view_slot is the OIT buffer's view slot in the forward shader
// and the resolve (spec §3.3).
pub const oit_buffer_view_slot = 7

// oit_header_words are the buffer's header words: node counter, node
// capacity, alpha threshold (f32 bits), target width and height, padding.
pub const oit_header_words = 8

// oit_node_words are the words of one node (Bevy's `OitFragmentNode`:
// rgb9e5 colour, packed depth and alpha, next).
pub const oit_node_words = 3

const oit_resolve_module = 'core_pipeline::oit::resolve'

// OrderIndependentTransparencySettings turns on order-independent
// transparency for a 3D camera and configures it (Bevy's component).
pub struct OrderIndependentTransparencySettings {
pub:
	// sorted_fragment_max_count is how many fragments per pixel are sorted
	// exactly; more are merged approximately. More is more accurate but
	// slower.
	sorted_fragment_max_count u32 = 8
	// fragments_per_pixel_average sizes the fragment buffer: fragments
	// beyond width × height × this average are dropped. Higher values use
	// more memory.
	fragments_per_pixel_average f32 = 4
	// alpha_threshold drops fragments whose premultiplied colour and alpha
	// are all below it, trading quality for fewer layers.
	alpha_threshold f32
}

// OrderIndependentTransparencyPlugin draws transparent materials of cameras
// with `OrderIndependentTransparencySettings` through per-pixel linked lists
// (Bevy's plugin; `PbrPlugin` adds it, as Bevy's `CorePipelinePlugin` does).
pub struct OrderIndependentTransparencyPlugin {}

// OitBufferLayout is the size of a view's OIT buffer.
pub struct OitBufferLayout {
pub:
	width           int
	height          int
	capacity        int // nodes
	alpha_threshold f32
}

// oit_buffer_layout returns the buffer layout for a `width` × `height`
// target (Bevy's `prepare_oit_buffers`: width × height heads and
// width × height × `fragments_per_pixel_average` nodes).
pub fn oit_buffer_layout(width int, height int, settings OrderIndependentTransparencySettings) OitBufferLayout {
	pixels := width * height
	average := if settings.fragments_per_pixel_average > 0 {
		settings.fragments_per_pixel_average
	} else {
		f32(0)
	}
	return OitBufferLayout{
		width:           width
		height:          height
		capacity:        int(f32(pixels) * average)
		alpha_threshold: settings.alpha_threshold
	}
}

// words returns the buffer's size in 32-bit words.
pub fn (l OitBufferLayout) words() int {
	return oit_header_words + l.width * l.height + l.capacity * oit_node_words
}

// initial_data returns the buffer's initial contents: the header, then
// empty heads and nodes (zero).
pub fn (l OitBufferLayout) initial_data() []u8 {
	mut data := []u8{len: l.words() * 4}
	header := [u32(0), u32(l.capacity), stdmath.f32_bits(l.alpha_threshold), u32(l.width),
		u32(l.height)]
	for i, word in header {
		data[i * 4] = u8(word)
		data[i * 4 + 1] = u8(word >> 8)
		data[i * 4 + 2] = u8(word >> 16)
		data[i * 4 + 3] = u8(word >> 24)
	}
	return data
}

struct OitViewBuffer {
	layout OitBufferLayout
	buffer render.StorageBuffer
}

@[heap]
struct OitState {
	context     voidptr
	settings_id ecs.ComponentId
mut:
	// requests are the views drawing with OIT this frame.
	requests  map[u64]OrderIndependentTransparencySettings
	buffers   map[u64]OitViewBuffer
	pipelines map[string]render.CachedRenderPipelineId
	warned    map[u64]bool
}

__global oit_state_ptr = unsafe { nil }

fn oit_state() ?&OitState {
	if oit_state_ptr == unsafe { nil } {
		return none
	}
	st := unsafe { &OitState(oit_state_ptr) }
	if st.context != voidptr(render.context()) {
		return none
	}
	return st
}

// oit_active reports whether a view draws its transparent materials with
// OIT this frame (the camera has the settings, MSAA is off and the device
// writes storage buffers from fragment shaders).
fn oit_active(view_key u64) bool {
	st := oit_state() or { return false }
	return view_key in st.requests
}

// oit_view_key returns the key bit of a view's OIT items (Bevy's
// `OIT_ENABLED`, set here on the transparent items that take part only, so
// other materials keep their variants).
fn oit_view_key(view_key u64) MeshPipelineKey {
	return if oit_active(view_key) { mesh_key_oit_enabled } else { mesh_key_none }
}

// oit_alpha_mode reports whether OIT draws an alpha mode (Bevy's
// `Blend | Premultiplied | Add`).
fn oit_alpha_mode(mode material.AlphaMode) bool {
	return mode in [.blend, .premultiplied, .add]
}

// build registers the settings, their extraction, the buffers before each
// view and the main-pass split for the resolve.
pub fn (p OrderIndependentTransparencyPlugin) build(mut a app.App) {
	mut world := a.world_mut()
	st := &OitState{
		context:     voidptr(render.context())
		settings_id: world.register_component[OrderIndependentTransparencySettings]()
	}
	ptr := voidptr(st)
	oit_state_ptr = ptr
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &OitState(ptr) }
		state.destroy()
	})
	ctx.add_view_main_pass_split_query(fn [ptr] (view &render.ExtractedView) bool {
		return view.entity.to_bits() in unsafe { &OitState(ptr) }.requests
	})
	ctx.add_before_view_hook(fn [ptr] (view &render.ExtractedView, target &render.ViewTargetInfo, mut ctx render.RenderContext) ! {
		mut state := unsafe { &OitState(ptr) }
		state.prepare_buffer(view, target)!
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractOit{ state: ptr }))
}

struct ExtractOit {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

// run extracts the settings of 3D cameras (Bevy's `ExtractComponentPlugin`
// and `check_msaa`).
fn (mut s ExtractOit) run() ! {
	mut st := unsafe { &OitState(s.state) }
	main := s.extract.get().main_world()
	st.requests.clear()
	mut ctx := render.context()
	if !ctx.device.ready {
		return // capabilities are known once the device exists
	}
	mut live := map[u64]bool{}
	for view in ctx.views {
		if view.core != .core_3d {
			continue
		}
		ptr := main.get_by_id(view.entity, st.settings_id) or { continue }
		settings := unsafe { *&OrderIndependentTransparencySettings(ptr) }
		key := view.entity.to_bits()
		if view.format.sample_count > 1 || view.msaa > 1 {
			if !st.warned[key] {
				st.warned[key] = true
				log.error('order-independent transparency: camera ${view.entity} has MSAA on; OIT needs Msaa.off (as in Bevy); drawing without OIT')
			}
			continue
		}
		if !ctx.supports('OrderIndependentTransparency', .fragment_storage_write) {
			continue
		}
		st.requests[key] = settings
		live[key] = true
	}
	// Views without OIT release their buffers.
	mut dead := []u64{}
	for key, _ in st.buffers {
		if key !in live {
			dead << key
		}
	}
	for key in dead {
		st.buffers[key].buffer.destroy()
		st.buffers.delete(key)
	}
}

// prepare_buffer creates or resizes the view's buffer before its main pass
// (Bevy's `prepare_oit_buffers`), for the full target.
fn (mut st OitState) prepare_buffer(view &render.ExtractedView, target &render.ViewTargetInfo) ! {
	key := view.entity.to_bits()
	settings := st.requests[key] or { return }
	layout := oit_buffer_layout(target.width, target.height, settings)
	if old := st.buffers[key] {
		if old.layout == layout {
			return
		}
		old.buffer.destroy()
		st.buffers.delete(key)
	}
	buffer := render.create_storage_buffer(layout.initial_data(), 'oit_buffer')!
	st.buffers[key] = OitViewBuffer{
		layout: layout
		buffer: buffer
	}
}

// bind_oit_buffer binds a view's OIT buffer at view 7 for its OIT items.
fn bind_oit_buffer(view render.ViewKey, mut pass render.TrackedRenderPass) bool {
	st := oit_state() or { return false }
	b := st.buffers[u64(view)] or { return false }
	pass.set_view(oit_buffer_view_slot, b.buffer.view)
	return true
}

// oit_resolve_pipeline_descriptor is Bevy's `specialize_oit_resolve_pipeline`:
// the fullscreen resolve over the view's main pass, blended premultiplied
// OVER, depth untouched.
pub fn oit_resolve_pipeline_descriptor(format render.ViewTargetFormat, sorted_fragment_max_count u32) render.RenderPipelineDescriptor {
	return render.RenderPipelineDescriptor{
		label:         'oit_resolve_pipeline'
		shader_module: oit_resolve_module
		shader_defs:   [
			shader.def_uint('SORTED_FRAGMENT_MAX_COUNT', sorted_fragment_max_count),
		]
		depth_stencil: render.DepthStencilState{
			format:              format.depth
			depth_write_enabled: false
			depth_compare:       .always
		}
		multisample:   render.MultisampleState{
			count: format.sample_count
		}
		fragment:      render.FragmentState{
			targets: [
				render.ColorTargetState{
					format: format.color
					blend:  render.BlendState.premultiplied_alpha_blending()
				},
			]
		}
	}
}

// resolve_oit draws the view's resolve after its transparent phase (Bevy's
// `oit_resolve` node, after `main_transparent_pass_3d`): the main pass ends
// and resumes, so the resolve sees the lists the transparent draws wrote.
fn resolve_oit(view &render.ExtractedView, mut ctx render.RenderContext) {
	mut st := oit_state() or { return }
	key := view.entity.to_bits()
	settings := st.requests[key] or { return }
	b := st.buffers[key] or { return }
	count := if settings.sorted_fragment_max_count > 0 {
		settings.sorted_fragment_max_count
	} else {
		u32(1)
	}
	cache_key := '${view.format.color}|${view.format.depth}|${view.format.sample_count}|${count}'
	pipeline := st.pipelines[cache_key] or {
		id := render.pipeline_cache().queue_render_pipeline(oit_resolve_pipeline_descriptor(view.format,
			count))
		st.pipelines[cache_key] = id
		id
	}
	ctx.restart_view_main_pass() or {
		log.error('order-independent transparency: ${err.msg()}')
		return
	}
	mut pass := render.TrackedRenderPass{}
	if !pass.set_cached_pipeline(render.pipeline_cache(), pipeline) {
		return // compiling
	}
	pass.set_view(oit_buffer_view_slot, b.buffer.view)
	pass.draw(0, 3, 1)
}

fn (mut st OitState) destroy() {
	for _, b in st.buffers {
		b.buffer.destroy()
	}
	st.buffers.clear()
	st.requests.clear()
	st.pipelines.clear()
}

// material_enable_oit returns a material's or extension's `enable_oit()`
// (Bevy's `Material` / `MaterialExtension` method, true when the type does
// not have it), called on its zero value.
fn material_enable_oit[E]() bool {
	mut oit := true
	$for meth in E.methods {
		$if meth.name == 'enable_oit' {
			e := E{}
			oit = e.$method()
		}
	}
	return oit
}
