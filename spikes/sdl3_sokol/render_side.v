// Render side: the only file that talks to sokol_gfx. It sees the window
// only through SurfaceHandles.
module main

import volery.sys.sokol_gfx as sg

// macOS stops at GL 4.1, so GL there uses the GLSL 4.10 header; every other
// target's shaders are in the main header (tools/shaders.vsh).
$if macos && volery_gl ? {
	#include "@DIR/../../shaders/gen/triangle.glsl410.h"
} $else {
	#include "@DIR/../../shaders/gen/triangle.h"
}

fn C.triangle_shader_desc(backend sg.Backend) &C.sg_shader_desc

struct Renderer {
mut:
	surface SurfaceHandles
	pip     sg.Pipeline
	bind    sg.Bindings
	width   int
	height  int
	backend sg.Backend
}

fn Renderer.new(surface SurfaceHandles, width int, height int) Renderer {
	mut desc := sg.default_desc()
	desc.environment.defaults.color_format = color_format(surface)
	desc.environment.defaults.depth_format = .depth_stencil
	desc.environment.defaults.sample_count = 1
	match surface {
		MetalSurface {
			desc.environment.metal.device = sg.metal_setup(surface.layer)
			sg.metal_resize(width, height)
		}
		GlSurface {
			// Nothing to build: the window side made the context current, and
			// sokol renders to framebuffer 0.
		}
		D3d11Surface {
			panic('render side: D3D11 is wired up in T13c')
		}
	}
	sg.setup(&desc)

	// Clip-space triangle, one colour per corner: x, y, r, g, b, a.
	verts := [
		f32(0.0),
		0.6,
		1,
		0,
		0,
		1,
		0.6,
		-0.6,
		0,
		1,
		0,
		1,
		-0.6,
		-0.6,
		0,
		0,
		1,
		1,
	]
	mut bind := sg.Bindings{}
	bind.vertex_buffers[0] = sg.make_buffer(&sg.BufferDesc{
		usage: C.sg_buffer_usage{
			vertex_buffer: true
		}
		data:  sg.array_range(verts)
		label: c'triangle-vertices'
	})
	backend := sg.query_backend()
	shd := sg.make_shader(C.triangle_shader_desc(backend))
	mut pd := sg.PipelineDesc{
		shader: shd
		label:  c'triangle'
	}
	pd.layout.attrs[C.ATTR_triangle_position].format = .float2
	pd.layout.attrs[C.ATTR_triangle_color0].format = .float4
	pip := sg.make_pipeline(&pd)
	if sg.query_pipeline_state(pip) != .valid {
		panic('render side: triangle pipeline is not valid')
	}
	return Renderer{
		surface: surface
		pip:     pip
		bind:    bind
		width:   width
		height:  height
		backend: backend
	}
}

// color_format is the swapchain's format: the CAMetalLayer is BGRA8; GL's
// default framebuffer is RGBA8.
fn color_format(surface SurfaceHandles) sg.PixelFormat {
	return match surface {
		MetalSurface { .bgra8 }
		else { .rgba8 }
	}
}

fn (mut r Renderer) resize(width int, height int) {
	if width == r.width && height == r.height {
		return
	}
	r.width = width
	r.height = height
	match r.surface {
		MetalSurface { sg.metal_resize(width, height) }
		else {}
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
			sc.metal.current_drawable = sg.metal_next_drawable()
			sc.metal.depth_stencil_texture = sg.metal_depth_texture()
		}
		else {}
	}
	mut pass := sg.Pass{
		swapchain: sc
	}
	pass.action.colors[0] = C.sg_color_attachment_action{
		load_action: .clear
		clear_value: sg.Color{0.1, 0.1, 0.12, 1}
	}
	sg.begin_pass(&pass)
	sg.apply_pipeline(r.pip)
	sg.apply_bindings(&r.bind)
	sg.draw(0, 3, 1)
	sg.end_pass()
	sg.commit()
	match r.surface {
		MetalSurface { sg.metal_pool_pop(pool) }
		GlSurface { r.surface.swap() }
		else {}
	}
}

fn (mut r Renderer) shutdown() {
	sg.shutdown()
	match r.surface {
		MetalSurface { sg.metal_shutdown() }
		else {}
	}
}
