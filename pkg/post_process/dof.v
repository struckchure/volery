module post_process

import math as stdmath
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.math
import volery.pkg.render
import volery.pkg.shader

// Depth of field (Bevy 0.20's bevy_post_process/src/dof): a blur whose size
// follows each pixel's circle of confusion, from the view's own depth
// texture, with Gaussian or hexagonal bokeh kernels
// (`shaders/post_process/dof/dof.glsl`). It runs in the `depth_of_field`
// stage, after bloom and before the effect stack and tonemapping, as Bevy's
// `depth_of_field.after(bloom).before(tonemapping)`.

// DepthOfFieldMode is the blur kernel (Bevy's `DepthOfFieldMode`; Gaussian
// is the default, listed first because a V enum defaults to its first value).
pub enum DepthOfFieldMode {
	// gaussian is a separable Gaussian blur: cheaper, softer edges.
	gaussian
	// bokeh is a hexagonal blur, like a real camera's: more expensive,
	// two render targets in its first pass.
	bokeh
}

// DepthOfField blurs what is out of focus (Bevy's `DepthOfField`). Only
// perspective cameras use it; an orthographic camera renders without it.
pub struct DepthOfField {
pub mut:
	// mode is the blur kernel.
	mode DepthOfFieldMode
	// focal_distance is the distance in meters to the location in focus.
	focal_distance f32 = 10.0
	// sensor_height is the height of the image sensor in meters
	// (`camera.PhysicalCameraParameters`).
	sensor_height f32 = 0.01866
	// aperture_f_stops is the f-number; lower numbers blur more.
	aperture_f_stops f32 = 1.0
	// max_circle_of_confusion_diameter caps the blur, in pixels.
	max_circle_of_confusion_diameter f32 = 64.0
	// max_depth clamps the depth of distant objects, so that a sky at
	// infinity is blurred like the farthest geometry.
	max_depth f32 = f32(stdmath.inf(1))
}

// DepthOfField.from_physical_camera takes the sensor height and f-number of
// a physical camera (Bevy's `from_physical_camera`).
pub fn DepthOfField.from_physical_camera(c camera.PhysicalCameraParameters) DepthOfField {
	return DepthOfField{
		sensor_height:    c.sensor_height
		aperture_f_stops: c.aperture_f_stops
	}
}

// calculate_focal_length returns the focal length for a sensor height and a
// vertical field of view in radians (Bevy's `calculate_focal_length`).
pub fn calculate_focal_length(sensor_height f32, fov f32) f32 {
	return f32(0.5 * sensor_height / stdmath.tan(0.5 * fov))
}

// view_vertical_fov returns the vertical field of view of a perspective
// projection matrix, or none for any other projection.
pub fn view_vertical_fov(clip_from_view math.Mat4) ?f32 {
	if clip_from_view.z_axis.w != -1 || clip_from_view.y_axis.y <= 0 {
		return none
	}
	return f32(2 * stdmath.atan(1 / clip_from_view.y_axis.y))
}

// depth_of_field_uniform packs `DepthOfFieldParams` (32 bytes) as Bevy's
// `extract_depth_of_field_settings` computes it.
pub fn depth_of_field_uniform(d DepthOfField, fov f32) []u8 {
	focal_length := calculate_focal_length(d.sensor_height, fov)
	mut buf := []u8{len: 32}
	put_f32s(mut buf, 0, [d.focal_distance, focal_length,
		focal_length * focal_length / (d.sensor_height * d.aperture_f_stops),
		d.max_circle_of_confusion_diameter, d.max_depth])
	return buf
}

// DepthOfFieldPlugin installs depth of field (Bevy's `DepthOfFieldPlugin`).
// RenderPlugin must already be installed.
pub struct DepthOfFieldPlugin {}

@[heap]
struct DepthOfFieldState {
	component ecs.ComponentId
mut:
	settings      map[u64]DepthOfField
	depth_sampler ?render.Sampler
}

// build registers the camera component's extraction, the view depth
// request and the `depth_of_field` stage hook.
pub fn (p DepthOfFieldPlugin) build(mut a app.App) {
	mut main := a.world_mut()
	ptr := voidptr(&DepthOfFieldState{
		component: main.register_component[DepthOfField]()
	})
	mut ctx := render.context()
	// Bevy's `configure_depth_of_field_view_targets`.
	ctx.add_view_depth_texture_query(fn [ptr] (view &render.ExtractedView) bool {
		state := unsafe { &DepthOfFieldState(ptr) }
		return view.entity.to_bits() in state.settings
	})
	ctx.add_view_batch_hook(fn [ptr] (view &render.ExtractedView, target &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		mut state := unsafe { &DepthOfFieldState(ptr) }
		if stage != .depth_of_field {
			return source
		}
		settings := state.settings[view.entity.to_bits()] or { return source }
		return apply_depth_of_field(settings, view, target, source, mut state, mut ctx)
	})
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &DepthOfFieldState(ptr) }
		if s := state.depth_sampler {
			s.destroy()
			state.depth_sampler = none
		}
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractDepthOfField{ state: ptr }))
}

struct ExtractDepthOfField {
	state voidptr
mut:
	extract ecs.Res[extract.ExtractContext]
}

fn (mut system ExtractDepthOfField) run() ! {
	mut state := unsafe { &DepthOfFieldState(system.state) }
	main := system.extract.get().main_world()
	extract_depth_of_field(main, mut state)
}

fn extract_depth_of_field(main &ecs.World, mut state DepthOfFieldState) {
	state.settings.clear()
	for entity in main.entities_with_id(state.component) {
		if p := main.get_by_id(entity, state.component) {
			state.settings[entity.to_bits()] = unsafe { *&DepthOfField(p) }
		}
	}
}

// dof_pass_defs returns the defs of one pass: Bevy's fragment entry point as
// a def, DUAL_INPUT for the second bokeh pass, MULTISAMPLED for MSAA depth.
fn dof_pass_defs(pass string, multisampled bool) []shader.ShaderDefVal {
	mut defs := [shader.def_bool(pass, true)]
	if pass == 'BOKEH_PASS_B' {
		defs << shader.def_bool('DUAL_INPUT', true)
	}
	if multisampled {
		defs << shader.def_bool('MULTISAMPLED', true)
	}
	return defs
}

fn (mut state DepthOfFieldState) nearest_sampler() !render.Sampler {
	if s := state.depth_sampler {
		return s
	}
	s := render.create_sampler(render.SamplerDescriptor{
		mag_filter:    .nearest
		min_filter:    .nearest
		mipmap_filter: .nearest
	})!
	state.depth_sampler = s
	return s
}

fn apply_depth_of_field(settings DepthOfField, view &render.ExtractedView, target &render.ViewTargetInfo, source render.Texture, mut state DepthOfFieldState, mut ctx render.RenderContext) !render.Texture {
	// Bevy removes depth of field from orthographic cameras.
	fov := view_vertical_fov(view.clip_from_view) or { return source }
	depth := target.depth or {
		// Multisampled depth without `msaa_texture_bindings` (macOS GL 4.1).
		ctx.supports('depth of field with MSAA', .msaa_texture_bindings)
		return source
	}
	params := depth_of_field_uniform(settings, fov)
	d := source.descriptor
	multisampled := depth.descriptor.sample_count > 1
	output := dof_target(mut ctx, 'depth_of_field', d)!
	match settings.mode {
		.gaussian {
			horizontal := dof_target(mut ctx, 'depth_of_field_horizontal', d)!
			dof_pass('GAUSSIAN_HORIZONTAL', [horizontal], source, none, depth, multisampled,
				params, view, mut state, mut ctx)!
			dof_pass('GAUSSIAN_VERTICAL', [output], horizontal, none, depth, multisampled,
				params, view, mut state, mut ctx)!
		}
		.bokeh {
			// Bevy's `AuxiliaryDepthOfFieldTexture` and the ping-pong
			// `post_process_write` target between the two passes.
			first := dof_target(mut ctx, 'depth_of_field_bokeh', d)!
			auxiliary := dof_target(mut ctx, 'depth_of_field_auxiliary', d)!
			dof_pass('BOKEH_PASS_A', [first, auxiliary], source, none, depth, multisampled,
				params, view, mut state, mut ctx)!
			dof_pass('BOKEH_PASS_B', [output], first, auxiliary, depth, multisampled, params,
				view, mut state, mut ctx)!
		}
	}
	return output
}

fn dof_target(mut ctx render.RenderContext, label string, d render.TextureDescriptor) !render.Texture {
	return ctx.texture_cache.get(render.TextureDescriptor{
		label:  label
		width:  d.width
		height: d.height
		format: d.format
		usage:  render.TextureUsages{ render_attachment: true }
	})
}

fn dof_pass(pass string, targets []render.Texture, color_a render.Texture, color_b ?render.Texture, depth render.Texture, multisampled bool, params []u8, view &render.ExtractedView, mut state DepthOfFieldState, mut ctx render.RenderContext) ! {
	module_name := 'post_process::dof::dof'
	defs := dof_pass_defs(pass, multisampled)
	mut cache := render.pipeline_cache()
	id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         'depth of field pipeline'
		shader_module: module_name
		shader_defs:   defs
		fragment:      render.FragmentState{
			targets: targets.map(render.ColorTargetState{ format: it.descriptor.format })
		}
	})
	cache.block_on_render_pipeline(id)
	if cache.get_render_pipeline(id) == none {
		return error('post_process: depth of field pipeline: ${cache.get_render_pipeline_error(id)}')
	}
	variant := ctx.shader_variant(module_name, defs)!
	// Bevy's common sampler: bilinear; depth is fetched with a nearest one.
	linear := ctx.default_sampler()!
	nearest := state.nearest_sampler()!
	mut views := [
		render.BindGroupView{ slot: 1, view: depth.view },
		render.BindGroupView{ slot: 2, view: color_a.view },
	]
	if b := color_b {
		views << render.BindGroupView{ slot: 3, view: b.view }
	}
	group := render.BindGroup.new(views, [
		render.BindGroupSampler{ slot: 0, sampler: linear.handle },
		render.BindGroupSampler{ slot: 1, sampler: nearest.handle },
	])
	mut blocks := map[int][]u8{}
	for ub in variant.uniform_blocks {
		blocks[ub.slot] = match ub.slot {
			0 { params }
			shader.ub_view_fragment {
				render.tonemapping_view_uniform(view, &render.ColorGrading{}, ub.size)!
			}
			else { []u8{len: ub.size} }
		}
	}
	mut rpass := render.begin_color_pass_targets(targets)!
	defer { rpass.end() }
	rpass.set_cached_pipeline(cache, id)
	rpass.set_bind_group(0, &group)
	for slot, data in blocks {
		rpass.set_uniforms(slot, data)
	}
	rpass.draw(0, 3, 1)
}
