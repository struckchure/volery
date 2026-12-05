// Render side: the only file that talks to sokol_gfx. It sees the window
// only through SurfaceHandles.
module main

import volery.internal.sokol_gfx as sg

// macOS stops at GL 4.1, so GL there uses the GLSL 4.10 header; every other
// target's shaders are in the main header (tools/shaders.vsh).
$if macos && volery_gl ? {
	#include "@DIR/../../shaders/gen/triangle.glsl410.h"
} $else {
	#include "@DIR/../../shaders/gen/triangle.h"
}

$if macos && volery_gl ? {
	#include "@DIR/../../shaders/gen/blit.glsl410.h"
} $else {
	#include "@DIR/../../shaders/gen/blit.h"
}

fn C.triangle_shader_desc(backend sg.Backend) &C.sg_shader_desc
fn C.blit_shader_desc(backend sg.Backend) &C.sg_shader_desc

// BlitParams matches blit_params_t from shaders/gen/blit.h (16 bytes).
struct BlitParams {
	bottom_left f32
	pad         [3]f32
}

// Offscreen holds the readback path: the pattern is drawn into `image`,
// blitted to the window, and read back on request.
struct Offscreen {
mut:
	size       int
	image      sg.Image
	color_view sg.View // render target
	tex_view   sg.View // sampled by the blit
	smp        sg.Sampler
	pip        sg.Pipeline
	bind       sg.Bindings
	blit_pip   sg.Pipeline
	blit_bind  sg.Bindings
	params     BlitParams
}

struct Renderer {
mut:
	surface   SurfaceHandles
	native    voidptr // the glue's per-window surface (Metal, D3D11)
	pip       sg.Pipeline
	bind      sg.Bindings
	width     int
	height    int
	backend   sg.Backend
	offscreen ?Offscreen
}

// Renderer.new sets sokol up on the surface. With `quadrants` (four RGBA8
// colours: top-left, top-right, bottom-left, bottom-right) it draws that
// pattern offscreen at `size`² and blits it, instead of the triangle.
fn Renderer.new(surface SurfaceHandles, width int, height int, quadrants [][]u8, size int) Renderer {
	mut desc := sg.default_desc()
	desc.environment.defaults.color_format = color_format(surface)
	desc.environment.defaults.depth_format = .depth_stencil
	desc.environment.defaults.sample_count = 1
	mut native := unsafe { nil }
	match surface {
		MetalSurface {
			desc.environment.metal.device = sg.metal_device()
			native = sg.metal_surface_create(surface.layer)
			sg.metal_surface_resize(native, width, height)
		}
		GlSurface {
			// Nothing to build: the window side made the context current, and
			// sokol renders to framebuffer 0.
		}
		D3d11Surface {
			if !sg.d3d11_device_create() {
				panic('render side: D3D11 device creation failed')
			}
			native = sg.d3d11_surface_create(surface.hwnd, width, height)
			if native == unsafe { nil } {
				panic('render side: D3D11 swapchain creation failed')
			}
			if sg.d3d11_used_warp() {
				println('render side: no hardware D3D11 device, using WARP')
			}
			desc.environment.d3d11.device = sg.d3d11_glue_device()
			desc.environment.d3d11.device_context = sg.d3d11_glue_device_context()
		}
	}
	sg.setup(&desc)
	backend := sg.query_backend()
	shd := sg.make_shader(C.triangle_shader_desc(backend))

	// Clip-space triangle, one colour per corner: x, y, r, g, b, a.
	verts := [f32(0.0), 0.6, 1, 0, 0, 1, 0.6, -0.6, 0, 1, 0, 1, -0.6, -0.6, 0, 0, 1, 1]
	mut bind := sg.Bindings{}
	bind.vertex_buffers[0] = vertex_buffer(verts, c'triangle-vertices')
	pip := colour_pipeline(shd, ._default, c'triangle')
	mut r := Renderer{
		surface: surface
		native:  native
		pip:     pip
		bind:    bind
		width:   width
		height:  height
		backend: backend
	}
	if quadrants.len == 4 {
		r.offscreen = make_offscreen(shd, backend, quadrants, size)
	}
	return r
}

fn vertex_buffer(verts []f32, label &char) sg.Buffer {
	return sg.make_buffer(&sg.BufferDesc{
		usage: C.sg_buffer_usage{
			vertex_buffer: true
		}
		data:  sg.array_range(verts)
		label: label
	})
}

// colour_pipeline draws vertex-coloured triangles. `._default` targets the
// swapchain formats; `.rgba8` the offscreen image (no depth).
fn colour_pipeline(shd sg.Shader, format sg.PixelFormat, label &char) sg.Pipeline {
	mut pd := sg.PipelineDesc{
		shader: shd
		label:  label
	}
	pd.layout.attrs[C.ATTR_triangle_position].format = .float2
	pd.layout.attrs[C.ATTR_triangle_color0].format = .float4
	if format != ._default {
		pd.colors[0].pixel_format = format
		pd.depth.pixel_format = .none
		pd.sample_count = 1
	}
	pip := sg.make_pipeline(&pd)
	if sg.query_pipeline_state(pip) != .valid {
		panic('render side: pipeline ${unsafe { cstring_to_vstring(label) }} is not valid')
	}
	return pip
}

fn make_offscreen(shd sg.Shader, backend sg.Backend, quadrants [][]u8, size int) Offscreen {
	image := sg.make_image(&sg.ImageDesc{
		usage:        C.sg_image_usage{
			color_attachment: true
		}
		width:        size
		height:       size
		pixel_format: .rgba8
		sample_count: 1
		label:        c'readback-target'
	})
	// Two triangles per quadrant; clip space, so +y is the top on every backend.
	mut verts := []f32{}
	corners := [[f32(-1), 0, 0, 1], [f32(0), 0, 1, 1], [f32(-1), -1, 0, 0], [f32(0), -1, 1, 0]] // x0, y0, x1, y1 per quadrant
	for i, c in corners {
		col := quadrants[i].map(f32(it) / 255)
		x0, y0, x1, y1 := c[0], c[1], c[2], c[3]
		for p in [[x0, y0], [x1, y0], [x1, y1], [x0, y0], [x1, y1], [x0, y1]] {
			verts << p
			verts << col
		}
	}
	mut bind := sg.Bindings{}
	bind.vertex_buffers[0] = vertex_buffer(verts, c'pattern-vertices')
	mut blit_bind := sg.Bindings{}
	tex_view := sg.make_view(&sg.ViewDesc{
		texture: C.sg_texture_view_desc{
			image: image
		}
	})
	smp := sg.make_sampler(&sg.SamplerDesc{
		min_filter: .nearest
		mag_filter: .nearest
		wrap_u:     .clamp_to_edge
		wrap_v:     .clamp_to_edge
	})
	blit_bind.views[C.VIEW_tex] = tex_view
	blit_bind.samplers[C.SMP_smp] = smp
	blit_pip := sg.make_pipeline(&sg.PipelineDesc{
		shader: sg.make_shader(C.blit_shader_desc(backend))
		label:  c'blit'
	})
	return Offscreen{
		size:       size
		image:      image
		color_view: sg.make_view(&sg.ViewDesc{
			color_attachment: C.sg_image_view_desc{
				image: image
			}
		})
		tex_view:   tex_view
		smp:        smp
		pip:        colour_pipeline(shd, .rgba8, c'pattern')
		bind:       bind
		blit_pip:   blit_pip
		blit_bind:  blit_bind
		params:     BlitParams{
			bottom_left: if sg.query_features().origin_top_left { 0 } else { 1 }
		}
	}
}

// read_back returns the offscreen image's pixels, top row first.
fn (r &Renderer) read_back() ![]u8 {
	off := r.offscreen or { return error('no offscreen image (run with --readback)') }
	return sg.read_image(off.image, off.size, off.size)
}

// color_format is the swapchain's format: the CAMetalLayer and the DXGI
// swapchain are BGRA8; GL's default framebuffer is RGBA8.
fn color_format(surface SurfaceHandles) sg.PixelFormat {
	return match surface {
		MetalSurface, D3d11Surface { .bgra8 }
		GlSurface { .rgba8 }
	}
}

fn (mut r Renderer) resize(width int, height int) {
	if width == r.width && height == r.height {
		return
	}
	r.width = width
	r.height = height
	match r.surface {
		MetalSurface { sg.metal_surface_resize(r.native, width, height) }
		D3d11Surface { sg.d3d11_surface_resize(r.native, width, height) }
		GlSurface {}
	}
}

fn (mut r Renderer) frame() {
	mut sc := sg.Swapchain{
		width:        r.width
		height:       r.height
		sample_count: 1
		color_format: color_format(r.surface)
		depth_format: .depth_stencil
	}
	mut pool := unsafe { nil }
	match r.surface {
		MetalSurface {
			pool = sg.metal_pool_push()
			sc.metal.current_drawable = sg.metal_surface_next_drawable(r.native)
			sc.metal.depth_stencil_texture = sg.metal_surface_depth_texture(r.native)
		}
		D3d11Surface {
			sc.d3d11.render_view = sg.d3d11_surface_render_view(r.native)
			sc.d3d11.depth_stencil_view = sg.d3d11_surface_depth_stencil_view(r.native)
		}
		GlSurface {}
	}
	if off := r.offscreen {
		mut opass := sg.Pass{
			label: c'pattern'
		}
		opass.action.colors[0] = C.sg_color_attachment_action{
			load_action: .clear
			clear_value: sg.Color{0, 0, 0, 1}
		}
		opass.attachments.colors[0] = off.color_view
		sg.begin_pass(&opass)
		sg.apply_pipeline(off.pip)
		sg.apply_bindings(&off.bind)
		sg.draw(0, 24, 1)
		sg.end_pass()
	}
	mut pass := sg.Pass{
		swapchain: sc
	}
	pass.action.colors[0] = C.sg_color_attachment_action{
		load_action: .clear
		clear_value: sg.Color{0.1, 0.1, 0.12, 1}
	}
	sg.begin_pass(&pass)
	if off := r.offscreen {
		sg.apply_pipeline(off.blit_pip)
		sg.apply_bindings(&off.blit_bind)
		sg.apply_uniforms(C.UB_blit_params, &sg.Range{
			ptr:  &off.params
			size: sizeof(BlitParams)
		})
		sg.draw(0, 3, 1)
	} else {
		sg.apply_pipeline(r.pip)
		sg.apply_bindings(&r.bind)
		sg.draw(0, 3, 1)
	}
	sg.end_pass()
	sg.commit()
	match r.surface {
		MetalSurface { sg.metal_pool_pop(pool) }
		D3d11Surface { sg.d3d11_surface_present(r.native, true) }
		GlSurface { r.surface.swap() }
	}
}

fn (mut r Renderer) shutdown() {
	sg.shutdown()
	match r.surface {
		MetalSurface {
			sg.metal_surface_destroy(r.native)
			sg.metal_shutdown()
		}
		D3d11Surface {
			sg.d3d11_surface_destroy(r.native)
			sg.d3d11_shutdown()
		}
		GlSurface {}
	}
}
