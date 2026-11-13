module render

import volery.camera
import volery.color
import volery.ecs
import volery.math
import volery.transform
import volery.window

// Views (Bevy's `view` module): every active camera is extracted into an
// `ExtractedView`, drawn by the camera driver in `view_target.v`.

// CorePipeline is the camera's core pipeline (Bevy's `Core2d` / `Core3d`
// render graphs).
pub enum CorePipeline {
	core_2d
	core_3d
}

// ExtractedView is a camera as the render world sees it (Bevy's
// `ExtractedCamera` + `ExtractedView`).
pub struct ExtractedView {
pub:
	entity          ecs.Entity // the camera in the main world
	target          ecs.Entity // the window it draws to
	order           int
	core            CorePipeline
	clip_from_view  math.Mat4
	world_from_view math.Mat4
	world_position  math.Vec3
	// viewport is x, y, width, height in physical pixels.
	viewport [4]int
	// clear is the clear colour in linear RGBA (main textures are sRGB
	// formats); none loads what earlier cameras drew.
	clear ?[4]f32
	hdr   bool
	msaa  int = 4
	// output is how the view's main texture is composited onto its target
	// (Bevy's `CameraOutputMode`).
	output camera.CameraOutputMode
pub mut:
	// format describes the pass the view's hooks draw into; pipelines must
	// match its formats and sample count.
	format ViewTargetFormat
}

// ViewTargetFormat describes the pass a view draws into: its main texture
// (Bevy's `ViewTarget` formats and `Msaa`).
pub struct ViewTargetFormat {
pub mut:
	color        TextureFormat = .rgba8_unorm_srgb
	depth        TextureFormat = .depth24_plus_stencil8
	sample_count int           = 1
	hdr          bool
}

// ViewUniform is the per-view data shaders read (Bevy's `ViewUniform`,
// the fields the Phase 5 shaders use), std140.
pub struct ViewUniform {
pub mut:
	clip_from_world math.Mat4
	clip_from_view  math.Mat4
	view_from_world math.Mat4
	world_from_view math.Mat4
	world_position  [4]f32
	viewport        [4]f32
}

// uniform returns the view's uniform data.
pub fn (v &ExtractedView) uniform() ViewUniform {
	view_from_world := v.world_from_view.inverse()
	p := v.world_position
	return ViewUniform{
		clip_from_world: v.clip_from_view.mul_mat4(view_from_world)
		clip_from_view:  v.clip_from_view
		view_from_world: view_from_world
		world_from_view: v.world_from_view
		world_position:  [p.x, p.y, p.z, 1]!
		viewport:        [f32(v.viewport[0]), v.viewport[1], v.viewport[2], v.viewport[3]]!
	}
}

// ViewDrawHook draws one view's phases inside its window's pass. T12/T14
// register hooks (opaque, then transparent) with `RenderContext.add_view_hook`.
pub type ViewDrawHook = fn (view &ExtractedView, mut ctx RenderContext)

// add_view_hook adds a draw hook run for every view, in insertion order.
pub fn (mut c RenderContext) add_view_hook(h ViewDrawHook) {
	c.view_hooks << h
}

fn srgba_array(c color.Color) [4]f32 {
	s := c.to_srgba()
	return [s.red, s.green, s.blue, s.alpha]!
}

fn linear_array(c color.Color) [4]f32 {
	l := c.to_linear()
	return [l.red, l.green, l.blue, l.alpha]!
}

// extract_views copies active cameras into the context (Bevy's
// `extract_cameras`), through component ids like `extract_windows`.
fn extract_views(mut main ecs.World, mut ctx RenderContext) {
	cam_id := main.register_component[camera.Camera]()
	gt_id := main.register_component[transform.GlobalTransform]()
	rt_id := main.register_component[camera.RenderTarget]()
	c2_id := main.register_component[camera.Camera2d]()
	pw_id := main.register_component[window.PrimaryWindow]()
	cc_id := main.register_component[camera.ClearColor]()
	mut default_clear := camera.ClearColor{}.color
	if p := main.resource_ptr_by_id(cc_id) {
		default_clear = unsafe { &camera.ClearColor(p) }.color
	}
	ctx.clear_color = srgba_array(default_clear)
	ctx.clear_linear = linear_array(default_clear)
	msaa_id := ctx.ids.msaa
	hdr_id := ctx.ids.hdr
	mut primary := ?ecs.Entity(none)
	for e in main.entities_with_id(pw_id) {
		primary = e
		break
	}
	mut views := []ExtractedView{}
	for e in main.entities_with_id(cam_id) {
		cp := main.get_by_id(e, cam_id) or { continue }
		cam := unsafe { &camera.Camera(cp) }
		if !cam.is_active {
			continue
		}
		info := cam.computed.target_info or { continue }
		mut target := primary
		if rp := main.get_by_id(e, rt_id) {
			rt := unsafe { &camera.RenderTarget(rp) }
			match rt.kind {
				.window {
					if w := rt.window {
						target = w
					}
				}
				.image, .none {
					continue // image targets come with view targets (T13b)
				}
			}
		}
		te := target or { continue }
		mut gt := transform.GlobalTransform{}
		if gp := main.get_by_id(e, gt_id) {
			gt = *unsafe { &transform.GlobalTransform(gp) }
		}
		mut vp := [0, 0, int(info.physical_size.x), int(info.physical_size.y)]!
		if v := cam.viewport {
			vp = [int(v.physical_position.x), int(v.physical_position.y), int(v.physical_size.x),
				int(v.physical_size.y)]!
		}
		clear := match cam.clear_color.kind {
			.default_color { ?[4]f32(linear_array(default_clear)) }
			.custom { ?[4]f32(linear_array(cam.clear_color.color)) }
			.none { ?[4]f32(none) }
		}
		mut msaa := 4
		if mp := main.get_by_id(e, msaa_id) {
			msaa = unsafe { &Msaa(mp) }.samples()
		}
		views << ExtractedView{
			hdr:             main.get_by_id(e, hdr_id) != none
			output:          cam.output_mode
			msaa:            msaa
			entity:          e
			target:          te
			order:           cam.order
			core:            if main.get_by_id(e, c2_id) != none { .core_2d } else { .core_3d }
			clip_from_view:  cam.computed.clip_from_view
			world_from_view: math.mat4_from_affine3a(gt.affine)
			world_position:  gt.translation()
			viewport:        vp
			clear:           clear
		}
	}
	views.sort(a.order < b.order)
	ctx.views = views
}

// views_of returns the views drawing to window `e`, in camera order.
pub fn (c &RenderContext) views_of(e ecs.Entity) []ExtractedView {
	return c.views.filter(it.target == e)
}
