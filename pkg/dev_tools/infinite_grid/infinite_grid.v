// Port of Bevy 0.20's `bevy_dev_tools/src/infinite_grid.rs`: an infinite
// grid with coloured major axes.
//
// The rendering is not actually infinite and fades out over a customisable
// distance to avoid artifacts. This fade out is relative to the camera.
module infinite_grid

import log
import math as stdmath
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.math
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.transform

// shader_module is the grid's engine shader (shaders/dev_tools/infinite_grid.glsl).
pub const shader_module = 'dev_tools::infinite_grid'

// Bevy's group 1 has no Volery slot range; the grid pipeline has no
// material, so its two blocks take the first material uniform blocks.
const grid_uniform_slot = 3
const grid_settings_slot = 4

// InfiniteGridPlugin is the plugin required to make the infinite grid work
// (Bevy's `InfiniteGridPlugin`). Add it after `render.RenderPlugin` and
// `pbr.PbrPlugin` (or `pbr.MeshMaterialPlugin`), which owns the
// `Transparent3d` phase the grid is drawn in.
pub struct InfiniteGridPlugin {}

// InfiniteGrid is the component used to represent an infinite grid (Bevy's
// `InfiniteGrid`). It is intended for use as a ground plane in editor-like
// tools.
pub struct InfiniteGrid {}

// on_add adds the grid's visibility class (Bevy's
// `add_visibility_class::<InfiniteGrid>` hook).
pub fn (g &InfiniteGrid) on_add(mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
	camera.add_visibility_class[InfiniteGrid](mut dw, ctx)
}

// required returns the components an `InfiniteGrid` requires (Bevy's
// `#[require(...)]`; `SyncToRenderWorld` has no Volery equivalent, the
// render world reads the main world at extraction).
pub fn (g InfiniteGrid) required() []ecs.Required {
	return [ecs.require(InfiniteGridSettings{}), ecs.require(transform.Transform{}),
		ecs.require(camera.Visibility.inherited), ecs.require(camera.VisibilityClass{}),
		ecs.require(camera.NoFrustumCulling{})]
}

// InfiniteGridSettings configures the infinite grid (Bevy's
// `InfiniteGridSettings`). It can be put on the grid entity or on a camera
// that can see the grid; a camera's settings win.
pub struct InfiniteGridSettings {
pub mut:
	// x_axis_color is the colour of the X axis.
	x_axis_color color.Color = color.oklcha(0.5232, 0.1404, 13.84, 1.0)
	// z_axis_color is the colour of the Z axis.
	z_axis_color color.Color = color.oklcha(0.4847, 0.1249, 253.08, 1.0)
	// minor_line_color is the colour of the minor lines of the grid.
	minor_line_color color.Color = color.srgb(0.2, 0.2, 0.2)
	// major_line_color is the colour of the major lines of the grid.
	major_line_color color.Color = color.srgb(0.25, 0.25, 0.25)
	// fadeout_distance is how far the grid is visible relative to the camera.
	fadeout_distance f32 = 100
	// dot_fadeout_strength is how quickly the grid fades out.
	dot_fadeout_strength f32 = 0.25
	// scale is the scale of the distance between the lines; a smaller value
	// increases the distance between the lines.
	scale f32 = 1
	// major_line_interval is the interval at which major lines are drawn.
	major_line_interval u32 = 10
}

// InfiniteGridUniform is the grid's placement (Bevy's
// `InfiniteGridUniform`), std140: the inverse rotation's columns, the
// origin and the plane normal, each padded to 16 bytes (80 bytes).
pub struct InfiniteGridUniform {
pub mut:
	rot_matrix math.Mat3
	offset     math.Vec3
	normal     math.Vec3
}

// InfiniteGridUniform.from_transform places the grid at a global transform
// (Bevy's `prepare_infinite_grids`).
pub fn InfiniteGridUniform.from_transform(gt &transform.GlobalTransform) InfiniteGridUniform {
	t := gt.compute_transform()
	return InfiniteGridUniform{
		rot_matrix: math.mat3_from_quat(t.rotation.inverse())
		offset:     gt.translation()
		normal:     gt.up()
	}
}

// floats returns the std140 block as floats.
pub fn (u &InfiniteGridUniform) floats() [20]f32 {
	m := u.rot_matrix
	z := f32(0)
	return [m.x_axis.x, m.x_axis.y, m.x_axis.z, z, m.y_axis.x, m.y_axis.y, m.y_axis.z, z, m.z_axis.x,
		m.z_axis.y, m.z_axis.z, z, u.offset.x, u.offset.y, u.offset.z, z, u.normal.x, u.normal.y,
		u.normal.z, z]!
}

// InfiniteGridSettingsUniform is the shader's view of the settings (Bevy's
// `InfiniteGridSettingsUniform`), std140, 80 bytes.
pub struct InfiniteGridSettingsUniform {
pub mut:
	scale f32
	// one_over_fadeout_distance is 1 / fadeout_distance.
	one_over_fadeout_distance f32
	// one_over_dot_fadeout is 1 / dot_fadeout_strength.
	one_over_dot_fadeout f32
	// one_over_major_line_interval is 1 / major_line_interval.
	one_over_major_line_interval f32
	x_axis_color                 math.Vec3
	z_axis_color                 math.Vec3
	minor_line_color             math.Vec4
	major_line_color             math.Vec4
}

// InfiniteGridSettingsUniform.from_settings converts settings to their
// uniform (Bevy's `from_settings`): reciprocals and linear colours.
pub fn InfiniteGridSettingsUniform.from_settings(s &InfiniteGridSettings) InfiniteGridSettingsUniform {
	interval := if s.major_line_interval > 1 { s.major_line_interval } else { u32(1) }
	x := s.x_axis_color.to_linear()
	z := s.z_axis_color.to_linear()
	minor := s.minor_line_color.to_linear()
	major := s.major_line_color.to_linear()
	return InfiniteGridSettingsUniform{
		scale:                        s.scale
		one_over_fadeout_distance:    1 / s.fadeout_distance
		one_over_dot_fadeout:         1 / s.dot_fadeout_strength
		one_over_major_line_interval: 1 / f32(interval)
		x_axis_color:                 math.Vec3{x.red, x.green, x.blue}
		z_axis_color:                 math.Vec3{z.red, z.green, z.blue}
		minor_line_color:             math.Vec4{minor.red, minor.green, minor.blue, minor.alpha}
		major_line_color:             math.Vec4{major.red, major.green, major.blue, major.alpha}
	}
}

// floats returns the std140 block as floats.
pub fn (u &InfiniteGridSettingsUniform) floats() [20]f32 {
	z := f32(0)
	return [u.scale, u.one_over_fadeout_distance, u.one_over_dot_fadeout,
		u.one_over_major_line_interval, u.x_axis_color.x, u.x_axis_color.y, u.x_axis_color.z, z,
		u.z_axis_color.x, u.z_axis_color.y, u.z_axis_color.z, z, u.minor_line_color.x,
		u.minor_line_color.y, u.minor_line_color.z, u.minor_line_color.w, u.major_line_color.x,
		u.major_line_color.y, u.major_line_color.z, u.major_line_color.w]!
}

fn floats_bytes(f [20]f32) []u8 {
	return unsafe { (&u8(&f[0])).vbytes(80).clone() }
}

// plane_check reports whether `point` is off the grid's plane (Bevy's
// `plane_check`): a view directly on the plane does not draw the grid.
pub fn plane_check(plane &transform.GlobalTransform, point math.Vec3) bool {
	d := plane.up().dot(plane.translation() - point)
	return (if d < 0 { -d } else { d }) > f32(1.1920929e-07)
}

// GridPipelineKey selects a grid pipeline (Bevy's `GridPipelineKey`): the
// view's colour and depth formats and sample count.
pub struct GridPipelineKey {
pub:
	target_format render.TextureFormat
	depth_format  render.TextureFormat
	sample_count  int = 1
}

// pack returns the key as a `SpecializedRenderPipelines` key.
pub fn (k GridPipelineKey) pack() u64 {
	return u64(k.target_format) | (u64(k.depth_format) << 16) | (u64(k.sample_count) << 32)
}

// GridPipelineKey.unpack is the inverse of `pack`.
pub fn GridPipelineKey.unpack(k u64) GridPipelineKey {
	return GridPipelineKey{
		target_format: unsafe { render.TextureFormat(int(k & 0xffff)) }
		depth_format:  unsafe { render.TextureFormat(int((k >> 16) & 0xffff)) }
		sample_count:  int(k >> 32)
	}
}

// InfiniteGridPipeline specialises the grid's pipeline (Bevy's
// `InfiniteGridPipeline` and its `SpecializedRenderPipeline` impl).
pub struct InfiniteGridPipeline {}

// specialize returns the descriptor of a packed `GridPipelineKey`: the
// fullscreen vertex stage, no culling, a reverse-Z depth test without depth
// writes, and straight alpha blending.
pub fn (p &InfiniteGridPipeline) specialize(key u64) !render.RenderPipelineDescriptor {
	k := GridPipelineKey.unpack(key)
	return render.RenderPipelineDescriptor{
		label:         'infinite_grid_render_pipeline'
		shader_module: shader_module
		depth_stencil: render.DepthStencilState{
			format:              k.depth_format
			depth_write_enabled: false
			depth_compare:       .greater
		}
		multisample:   render.MultisampleState{
			count: k.sample_count
		}
		fragment:      render.FragmentState{
			targets: [
				render.ColorTargetState{
					format: k.target_format
					blend:  render.BlendState.alpha_blending()
				},
			]
		}
	}
}

// ExtractedGrid is a grid in the render world (Bevy extracts the settings
// and global transform onto the render entity).
struct ExtractedGrid {
	settings InfiniteGridSettings
	gt       transform.GlobalTransform
}

// PreparedGrid holds a grid's uniform blocks (Bevy's
// `InfiniteGridUniformOffsets` into its dynamic uniform buffers).
struct PreparedGrid {
	position []u8
	settings []u8
}

// InfiniteGridState is the render world's grid state, one heap object
// shared by the systems and the draw function.
@[heap]
struct InfiniteGridState {
mut:
	settings_id ecs.ComponentId
	gt_id       ecs.ComponentId
	visible_id  ecs.ComponentId
	class       int
	grids       map[u64]ExtractedGrid
	// camera_settings are the views' own `InfiniteGridSettings`.
	camera_settings map[u64]InfiniteGridSettings
	// visible holds each 3D view's visible grids.
	visible map[u64][]ecs.Entity
	queued  map[u64][]ecs.Entity
	// prepared, camera_uniforms and view_uniforms are this frame's blocks
	// (Bevy's `InfiniteGridUniforms`, `PerCameraSettingsUniformOffset` and
	// the view bind group).
	prepared        map[u64]PreparedGrid
	camera_uniforms map[u64][]u8
	view_uniforms   map[u64][]u8
	pipelines       render.SpecializedRenderPipelines
	pipeline        InfiniteGridPipeline
	transparent     render.PhaseId
	draw_fn         render.DrawFunctionId
}

// build registers the components and, with a render app, the extract,
// prepare and queue systems and the `Transparent3d` draw function (Bevy
// does the render part in `finish`).
pub fn (p InfiniteGridPlugin) build(mut a app.App) {
	mut st := &InfiniteGridState{}
	mut w := a.world_mut()
	w.register_component[InfiniteGrid]()
	st.settings_id = w.register_component[InfiniteGridSettings]()
	st.gt_id = w.register_component[transform.GlobalTransform]()
	st.visible_id = w.register_component[camera.VisibleEntities]()
	st.class = camera.visibility_class_id[InfiniteGrid]()
	if !a.is_plugin_added[render.RenderPlugin]() {
		return
	}
	mut phases := render.render_phases()
	st.transparent = phases.sorted_phase_id(pbr.transparent_3d) or {
		log.warn('InfiniteGridPlugin: add pbr.PbrPlugin (the Transparent3d phase) first')
		return
	}
	ptr := voidptr(st)
	mut tr := phases.sorted_phase(st.transparent)
	st.draw_fn = tr.draw_functions.add('draw_infinite_grid', draw_infinite_grid, ptr)
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractInfiniteGrids{
		state: ptr
	}))
	sub.add_systems(render.render_schedule, ecs.system(QueueInfiniteGrids{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.queue)))
	sub.add_systems(render.render_schedule, ecs.system(PrepareInfiniteGrids{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.prepare)))
}

// ExtractInfiniteGrids copies the grids' settings and transforms, the
// cameras' settings and each 3D view's visible grids (Bevy's
// `extract_infinite_grids` and `RenderVisibleEntities`).
struct ExtractInfiniteGrids {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

fn (mut s ExtractInfiniteGrids) run() ! {
	mut st := unsafe { &InfiniteGridState(s.state) }
	main_world := s.extract.get().main_world()
	st.grids.clear()
	st.camera_settings.clear()
	st.visible.clear()
	for e in main_world.entities_with_id(st.settings_id) {
		sp := main_world.get_by_id(e, st.settings_id) or { continue }
		settings := unsafe { *(&InfiniteGridSettings(sp)) }
		if _ := main_world.get_by_id(e, st.visible_id) {
			// A camera's settings override the grids' for its view.
			st.camera_settings[e.to_bits()] = settings
			continue
		}
		gp := main_world.get_by_id(e, st.gt_id) or { continue }
		st.grids[e.to_bits()] = ExtractedGrid{
			settings: settings
			gt:       unsafe { *(&transform.GlobalTransform(gp)) }
		}
	}
	for v in render.context().views {
		if v.core != .core_3d {
			continue
		}
		vp := main_world.get_by_id(v.entity, st.visible_id) or { continue }
		ve := unsafe { &camera.VisibleEntities(vp) }
		st.visible[v.entity.to_bits()] = ve.get(st.class)
	}
}

// PrepareInfiniteGrids writes each grid's placement and settings blocks,
// the cameras' settings blocks and the views' `View` blocks (Bevy's
// `prepare_infinite_grids`, `prepare_bind_groups_for_infinite_grids` and
// `prepare_view_bind_groups`).
struct PrepareInfiniteGrids {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s PrepareInfiniteGrids) run() ! {
	mut st := unsafe { &InfiniteGridState(s.state) }
	ctx := render.context()
	st.prepared.clear()
	st.camera_uniforms.clear()
	st.view_uniforms.clear()
	for k, g in st.grids {
		st.prepared[k] = PreparedGrid{
			position: floats_bytes(InfiniteGridUniform.from_transform(&g.gt).floats())
			settings: floats_bytes(InfiniteGridSettingsUniform.from_settings(&g.settings).floats())
		}
	}
	for k, settings in st.camera_settings {
		st.camera_uniforms[k] = floats_bytes(InfiniteGridSettingsUniform.from_settings(&settings).floats())
	}
	for v in ctx.views {
		if v.core != .core_3d {
			continue
		}
		mut u := pbr.view_uniform(&v, ctx.globals.frame_count)
		u.set_color_grading(&v.grading)
		st.view_uniforms[v.entity.to_bits()] = u.bytes().clone()
	}
}

// QueueInfiniteGrids adds each view's visible grids to its `Transparent3d`
// phase, drawn first (Bevy's `queue_infinite_grids`). Items are retained;
// grids no longer visible, or whose plane the view sits on, are removed.
struct QueueInfiniteGrids {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s QueueInfiniteGrids) run() ! {
	mut st := unsafe { &InfiniteGridState(s.state) }
	ctx := render.context()
	if !ctx.device.ready {
		return
	}
	mut phases := render.render_phases()
	mut transparent := phases.sorted_phase(st.transparent)
	// Bevy's `distance: f32::NEG_INFINITY`: before every transparent item.
	sort_key := u64(render.f32_sort_key(f32(stdmath.inf(-1))))
	for v in ctx.views {
		if v.core != .core_3d {
			continue
		}
		vk := v.entity.to_bits()
		view_key := render.ViewKey(vk)
		if transparent.get(view_key) == none {
			transparent.prepare_for_new_frame(view_key)
		}
		mut phase := transparent.get(view_key) or { continue }
		visible := st.visible[vk] or { []ecs.Entity{} }
		key := GridPipelineKey{
			target_format: v.format.color
			depth_format:  v.format.depth
			sample_count:  v.format.sample_count
		}
		pipeline := st.pipelines.specialize(mut phases.pipeline_cache, &st.pipeline, key.pack()) or {
			continue
		}
		mut now := []ecs.Entity{}
		for e in visible {
			g := st.grids[e.to_bits()] or { continue }
			// Don't render if the view is directly on the plane.
			if !plane_check(&g.gt, v.world_position) {
				continue
			}
			phase.add_retained(render.PhaseItem{
				entity:      e
				main_entity: e
				pipeline:    pipeline
				draw_fn:     st.draw_fn
				sort_key:    sort_key
			})
			now << e
		}
		// Remove grids that have been despawned or hidden.
		for e in st.queued[vk] or { []ecs.Entity{} } {
			if e !in now {
				phase.remove(e)
			}
		}
		st.queued[vk] = now
	}
}

// draw_infinite_grid draws one grid: its pipeline, the view block, the
// grid's blocks (the camera's settings when it has its own) and one
// fullscreen triangle (Bevy's `DrawInfiniteGrid`).
fn draw_infinite_grid(mut pass render.TrackedRenderPass, view render.ViewKey, item &render.PhaseItem, user voidptr) render.DrawResult {
	st := unsafe { &InfiniteGridState(user) }
	grid := st.prepared[item.main_entity.to_bits()] or {
		log.warn('InfiniteGridUniformOffsets missing')
		return .skip
	}
	view_block := st.view_uniforms[u64(view)] or { return .skip }
	if !render.set_item_pipeline(mut pass, render.pipeline_cache(), item) {
		return .skip
	}
	// The grid binds no views or samplers; drop the previous items' ones.
	pass.clear_bindings()
	pass.set_uniforms(shader.ub_view, view_block)
	pass.set_uniforms(shader.ub_view_fragment, view_block)
	pass.set_uniforms(grid_uniform_slot, grid.position)
	settings := st.camera_uniforms[u64(view)] or { grid.settings }
	pass.set_uniforms(grid_settings_slot, settings)
	pass.draw(0, 3, 1)
	return .success
}
