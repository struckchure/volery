module gizmos_render

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.gizmos
import volery.pkg.render
import log

struct FrameGroup {
	config gizmos.GizmoConfig
	data   gizmos.GizmoAsset
}

struct PreparedGroup {
	instances      render.GpuBuffer
	joints         ?render.GpuBuffer
	count          int
	joint_count    int
	line_pipeline  render.CachedRenderPipelineId
	joint_pipeline render.CachedRenderPipelineId
}

struct PreparedView {
	format render.ViewTargetFormat
mut:
	groups []PreparedGroup
}

@[heap]
struct GizmoRenderState {
mut:
	frame []FrameGroup
	views map[u64]PreparedView
	quad  ?render.GpuBuffer
}

// GizmoRenderPlugin consumes CPU gizmos without depending on any material plugin.
// RenderPlugin must be installed first. This bridge never opens or ends a pass.
pub struct GizmoRenderPlugin {}

// build installs CPU frame capture, per-view GPU preparation and the canonical
// draw hook, and registers owned buffers for cleanup before device shutdown.
pub fn (p GizmoRenderPlugin) build(mut a app.App) {
	assert a.is_plugin_added[render.RenderPlugin](), 'GizmoRenderPlugin requires RenderPlugin'
	if !a.is_plugin_added[gizmos.GizmoPlugin]() {
		a.add_plugins(gizmos.GizmoPlugin{})
	}
	state := &GizmoRenderState{}
	ptr := voidptr(state)
	a.add_systems(app.post_update, ecs.system(SnapshotGizmos{ state: ptr })
		.in_set(ecs.set(GizmoRenderSystems.capture))
		.after(ecs.set(gizmos.GizmoSystems.draw)))
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(render.render_schedule, ecs.system(PrepareGizmos{ state: ptr })
		.in_set(ecs.set(render.RenderSystems.queue)))
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut st := unsafe { &GizmoRenderState(ptr) }
		st.release_views()
		if quad := st.quad {
			quad.destroy()
		}
		st.quad = none
	})
	ctx.add_overlay_view_hook(fn [ptr] (view &render.ExtractedView, mut _ render.RenderContext) {
		draw_gizmos(unsafe { &GizmoRenderState(ptr) }, view)
	})
}

// PostUpdate producers must precede this handoff (Update needs no ordering).
pub enum GizmoRenderSystems {
	capture
}

// Snapshot before Last clears GizmoFrame. Ordinary render extraction is too late.
struct SnapshotGizmos {
	state voidptr
mut:
	frame   ecs.Res[gizmos.GizmoFrame]
	configs ecs.Res[gizmos.GizmoConfigStore]
}

fn (mut s SnapshotGizmos) run() ! {
	mut st := unsafe { &GizmoRenderState(s.state) }
	st.frame.clear()
	frame := s.frame.get()
	configs := s.configs.get()
	mut names := frame.groups.keys()
	names.sort()
	for name in names {
		config := configs.get(name)
		if !config.enabled || config.line_width <= 0 {
			continue
		}
		st.frame << FrameGroup{config, frame.snapshot(name)}
	}
}

struct PrepareGizmos {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s PrepareGizmos) run() ! {
	mut st := unsafe { &GizmoRenderState(s.state) }
	ctx := render.context()
	if !ctx.device.ready {
		return
	}
	// Buffers are immutable per-frame uploads. Release the previous frame only
	// outside any active pass, including disappeared cameras and empty frames.
	st.release_views()
	mut complete := false
	defer {
		if !complete {
			st.release_views()
		}
	}
	if st.quad == none {
		st.quad = render.create_buffer_with_data(.vertex, floats_bytes([
			f32(0),
			-1,
			1,
			-1,
			1,
			1,
			0,
			-1,
			1,
			1,
			0,
			1,
		]), 'gizmo shared quad')!
	}
	mut cache := render.pipeline_cache()
	for view in ctx.views {
		key := view.entity.to_bits()
		st.views[key] = PreparedView{view.format, []PreparedGroup{}}
		for frame in st.frame {
			if !frame.config.render_layers.intersects(&view.render_layers) {
				continue
			}
			geometry := prepare_geometry(&frame.data, frame.config, &view)!
			if geometry.instances.len == 0 {
				continue
			}
			instances := render.create_buffer_with_data(.vertex, floats_bytes(geometry.instances),
				'gizmo line instances')!
			mut joints := ?render.GpuBuffer(none)
			if geometry.joints.len > 0 {
				joints = render.create_buffer_with_data(.vertex, floats_bytes(geometry.joints),
					'gizmo CPU joints') or {
					instances.destroy()
					return err
				}
			}
			mut prepared := st.views[key]
			prepared.groups << PreparedGroup{
				instances:      instances
				joints:         joints
				count:          geometry.instances.len / 12
				joint_count:    geometry.joints.len / 8
				line_pipeline:  cache.queue_render_pipeline(line_pipeline(view.format, false))
				joint_pipeline: cache.queue_render_pipeline(line_pipeline(view.format, true))
			}
			st.views[key] = prepared
		}
	}
	// The canonical cache owner processes queued pipelines in Prepare.
	complete = true
}

fn (mut st GizmoRenderState) release_views() {
	for _, view in st.views {
		for group in view.groups {
			group.instances.destroy()
			if buffer := group.joints {
				buffer.destroy()
			}
		}
	}
	st.views.clear()
}

fn draw_gizmos(st &GizmoRenderState, view &render.ExtractedView) {
	prepared := st.views[view.entity.to_bits()] or { return }
	if prepared.format != view.format {
		log.error('gizmos: prepared target differs from active canonical pass')
		return
	}
	quad := st.quad or { return }
	mut pass := render.TrackedRenderPass{}
	cache := render.pipeline_cache()
	for group in prepared.groups {
		if pass.set_cached_pipeline(cache, group.line_pipeline) {
			pass.set_vertex_buffer(0, quad.handle, 0)
			pass.set_vertex_buffer(1, group.instances.handle, 0)
			pass.draw(0, 6, group.count)
		}
		if joints := group.joints {
			if pass.set_cached_pipeline(cache, group.joint_pipeline) {
				pass.set_vertex_buffer(0, joints.handle, 0)
				pass.draw(0, group.joint_count, 1)
			}
		}
	}
}

fn floats_bytes(data []f32) []u8 {
	return unsafe { (&u8(data.data)).vbytes(data.len * int(sizeof(f32))).clone() }
}
