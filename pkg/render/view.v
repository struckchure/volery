module render

import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.transform
import volery.pkg.window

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
	entity ecs.Entity // the camera in the main world
	target ecs.Entity // the window it draws to
	// image_key is the asset key (`asset_key`) of the image it draws to;
	// empty for window targets.
	image_key       string
	order           int
	core            CorePipeline
	clip_from_view  math.Mat4
	world_from_view math.Mat4
	world_position  math.Vec3
	// exposure is the camera's linear radiance multiplier, not its EV100.
	// Extracted 2D cameras default to unity unless they author Exposure.
	exposure f32 = default_view_exposure()
	// viewport is x, y, width, height in physical pixels.
	viewport [4]int
	// clear is the clear colour in linear RGBA (main textures are sRGB
	// formats); none loads what earlier cameras drew.
	clear ?[4]f32
	hdr   bool
	msaa  int = 4
	// Missing camera masks use layer zero, matching visibility and gizmos.
	render_layers camera.RenderLayers
	// output is how the view's main texture is composited onto its target
	// (Bevy's `CameraOutputMode`).
	output camera.CameraOutputMode
	// tonemapping, deband and grading are the camera's `Tonemapping`,
	// `DebandDither` and `ColorGrading`. Without the components, `Camera3d`
	// gets TonyMcMapface with debanding and `Camera2d` linear without, as
	// Bevy's required components give.
	tonemapping Tonemapping
	deband      bool
	grading     ColorGrading
pub mut:
	// format describes the pass the view's hooks draw into, set at
	// extraction (so queue systems can key pipelines on it); pipelines
	// must match its formats and sample count.
	format ViewTargetFormat
	// temporal_jitter is the camera's `camera.TemporalJitter` offset, none
	// without one; temporal anti-aliasing sets it each frame (Bevy's
	// `prepare_taa_jitter`). `clip_from_view` stays unjittered, as Bevy's
	// `ExtractedView`; `jittered_clip_from_view` applies it.
	temporal_jitter ?math.Vec2
	// mip_bias is the camera's `camera.MipBias` (0 without one).
	mip_bias f32
	// invert_culling is the camera's `invert_culling`: meshes are drawn with
	// their front faces swapped (a mirror camera's reflection flips every
	// triangle's winding).
	invert_culling bool
}

// jittered_clip_from_view returns the projection with the view's temporal
// jitter applied (Bevy's `prepare_view_uniforms`): the matrix the view's
// geometry is rasterised with. Without jitter it is `clip_from_view`.
pub fn (v &ExtractedView) jittered_clip_from_view() math.Mat4 {
	offset := v.temporal_jitter or { return v.clip_from_view }
	size := math.Vec2{f32(v.viewport[2]), f32(v.viewport[3])}
	if size.x <= 0 || size.y <= 0 {
		return v.clip_from_view
	}
	return camera.TemporalJitter{
		offset: offset
	}.jitter_projection(v.clip_from_view, size)
}

fn default_view_exposure() f32 {
	return camera.Exposure{}.exposure()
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
	clip_from_view := v.jittered_clip_from_view()
	return ViewUniform{
		clip_from_world: clip_from_view.mul_mat4(view_from_world)
		clip_from_view:  clip_from_view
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
	layers_id := main.register_component[camera.RenderLayers]()
	exposure_id := main.register_component[camera.Exposure]()
	jitter_id := main.register_component[camera.TemporalJitter]()
	mip_bias_id := main.register_component[camera.MipBias]()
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
		mut image_key := ''
		if rp := main.get_by_id(e, rt_id) {
			rt := unsafe { &camera.RenderTarget(rp) }
			match rt.kind {
				.window {
					if w := rt.window {
						target = w
					}
				}
				.image {
					image_key = asset_key(rt.image.id)
				}
				.none {
					continue
				}
			}
		}
		mut te := ecs.Entity{}
		if image_key == '' {
			te = target or { continue }
		}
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
		is_2d := main.get_by_id(e, c2_id) != none
		mut tm := if is_2d { Tonemapping.linear } else { Tonemapping.tony_mc_mapface }
		if tp := main.get_by_id(e, ctx.ids.tonemapping) {
			tm = *unsafe { &Tonemapping(tp) }
		}
		mut deband := !is_2d
		if dp := main.get_by_id(e, ctx.ids.deband) {
			deband = *unsafe { &DebandDither(dp) } == .enabled
		}
		mut grading := ColorGrading{}
		if gp := main.get_by_id(e, ctx.ids.grading) {
			grading = *unsafe { &ColorGrading(gp) }
		}
		mut exposure := if is_2d { f32(1) } else { default_view_exposure() }
		if ep := main.get_by_id(e, exposure_id) {
			exposure = unsafe { &camera.Exposure(ep) }.exposure()
		}
		is_hdr := main.get_by_id(e, hdr_id) != none || (!is_2d && ctx.linear_3d)
		mut layers := camera.RenderLayers{}
		if lp := main.get_by_id(e, layers_id) {
			layers = *unsafe { &camera.RenderLayers(lp) }
		}
		mut jitter := ?math.Vec2(none)
		if jp := main.get_by_id(e, jitter_id) {
			jitter = unsafe { &camera.TemporalJitter(jp) }.offset
		}
		mut mip_bias := f32(0)
		if bp := main.get_by_id(e, mip_bias_id) {
			mip_bias = unsafe { &camera.MipBias(bp) }.bias
		}
		mut msaa := 4
		if mp := main.get_by_id(e, msaa_id) {
			msaa = unsafe { &Msaa(mp) }.samples()
		}
		views << ExtractedView{
			render_layers:   layers
			hdr:             is_hdr
			output:          cam.output_mode
			tonemapping:     tm
			deband:          deband
			grading:         grading
			format:          ViewTargetFormat{
				color:        if is_hdr { TextureFormat.rgba16_float } else { .rgba8_unorm_srgb }
				sample_count: msaa
				hdr:          is_hdr
			}
			msaa:            msaa
			entity:          e
			target:          te
			image_key:       image_key
			order:           cam.order
			core:            if main.get_by_id(e, c2_id) != none { .core_2d } else { .core_3d }
			clip_from_view:  cam.computed.clip_from_view
			world_from_view: math.mat4_from_affine3a(gt.affine)
			world_position:  gt.translation()
			exposure:        exposure
			viewport:        vp
			clear:           clear
			temporal_jitter: jitter
			mip_bias:        mip_bias
			invert_culling:  cam.invert_culling
		}
	}
	views.sort(a.order < b.order)
	ctx.views = views
}

// views_of returns the views drawing to window `e`, in camera order.
pub fn (c &RenderContext) views_of(e ecs.Entity) []ExtractedView {
	return c.views.filter(it.image_key == '' && it.target == e)
}

// image_views returns the views drawing to images, in camera order.
pub fn (c &RenderContext) image_views() []ExtractedView {
	return c.views.filter(it.image_key != '')
}
