module ui_render

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.ui_render.quads
import log

// UI rendering, ported from Bevy 0.20 `bevy_ui_render` (`lib.rs`, `pipeline.rs`,
// `render_pass.rs`). It follows `gizmos_render`: extraction and meshing in
// PostUpdate, buffer upload in the render app's Queue, and drawing from an
// overlay view hook after the camera's scene, one draw per batch.
//
// UI materials (Bevy's `UiMaterialPlugin<M>` / `MaterialNode<M>`, see
// `quads/material.v`) are drawn in the same pass from the same vertex buffer:
// each registered material gets a pipeline with the UI vertex layout and its
// own program, and the draw loop switches pipelines at material batches.

// ui_pipeline describes the UI pipeline for a view's target formats: alpha
// blending, no depth test or write (UI draws over the scene in stack order).
pub fn ui_pipeline(format render.ViewTargetFormat) render.RenderPipelineDescriptor {
	return ui_pipeline_with('ui', 'ui_render::ui', []shader.ShaderDefVal{}, format)
}

// ui_material_pipeline describes the pipeline of UI material `m` (Bevy's
// `UiMaterialPipeline` specialized for `m`): the UI pipeline's vertex layout,
// blending and depth state, with the material's program and shader defs.
pub fn ui_material_pipeline(m quads.UiMaterial, format render.ViewTargetFormat) render.RenderPipelineDescriptor {
	return ui_pipeline_with('ui_material ${m.key}', m.shader_module, m.defs.map(shader.def(it)),
		format)
}

fn ui_pipeline_with(label string, module_name string, defs []shader.ShaderDefVal, format render.ViewTargetFormat) render.RenderPipelineDescriptor {
	mut attributes := []mesh.VertexAttribute{}
	for k in 0 .. 9 {
		attributes << mesh.VertexAttribute{
			format:          .float32x4
			offset:          u64(16 * k)
			shader_location: u32(k)
		}
	}
	return render.RenderPipelineDescriptor{
		label:         label
		shader_module: module_name
		shader_defs:   defs
		vertex:        render.VertexState{
			buffers: [
				mesh.VertexBufferLayout{
					array_stride: u64(quads.vertex_floats * 4)
					attributes:   attributes
				},
			]
		}
		primitive:     render.PrimitiveState{
			index_format: .uint32
		}
		depth_stencil: render.DepthStencilState{
			format:        format.depth
			depth_compare: .always
		}
		multisample:   render.MultisampleState{
			count: format.sample_count
		}
		fragment:      render.FragmentState{
			targets: [
				render.ColorTargetState{
					format: format.color
					blend:  render.BlendState.alpha_blending()
				},
			]
		}
	}
}

struct PreparedUiView {
	format   render.ViewTargetFormat
	pipeline render.CachedRenderPipelineId
	// material_pipelines are the pipelines of the registered materials this
	// view draws, by material key.
	material_pipelines map[string]render.CachedRenderPipelineId
	vertices           render.GpuBuffer
	indices            render.GpuBuffer
	batches            []quads.UiBatch
	viewport           [4]f32
}

@[heap]
struct UiRenderState {
mut:
	mesh      quads.UiMesh
	order     []quads.UiOrder
	materials map[string]quads.UiMaterial
	views     map[u64]PreparedUiView
	// One pair of transient buffers for the whole frame's UI mesh (Bevy's
	// `RawBufferVec`s in `UiMeta`): written each frame, grown when the mesh
	// outgrows them, shared by the views.
	vertex_buffer ?render.GpuBuffer
	index_buffer  ?render.GpuBuffer
}

// UiRenderPlugin draws UI nodes (extraction and meshing are in the `quads`
// submodule, which does not import `render`). Add it after `render.RenderPlugin`
// and `ui.UiPlugin`.
pub struct UiRenderPlugin {}

// build schedules extraction and meshing after the UI stack, buffer preparation in
// the render app, and the overlay draw.
pub fn (p UiRenderPlugin) build(mut a app.App) {
	a.add_plugins(quads.UiExtractPlugin{})
	a.init_resource[quads.UiMaterials]()
	state := &UiRenderState{}
	ptr := voidptr(state)
	a.add_systems(app.post_update, ecs.system(BuildUiMesh{ state: ptr }).in_set(ecs.set(quads.RenderUiSystems.mesh)))
	if !a.is_plugin_added[render.RenderPlugin]() {
		// CPU only (tests, headless apps)
		return
	}
	// Image nodes and text glyph atlases sample GPU images
	if !a.is_plugin_added[render.ImageRenderAssetPlugin]() {
		a.add_plugins(render.ImageRenderAssetPlugin{})
	}
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(render.render_schedule, ecs.system(PrepareUi{ state: ptr }).in_set(ecs.set(render.RenderSystems.queue)))
	mut ctx := render.context()
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut st := unsafe { &UiRenderState(ptr) }
		st.release_views()
		st.release_buffers()
	})
	ctx.add_overlay_view_hook(fn [ptr] (view &render.ExtractedView, mut c render.RenderContext) {
		draw_ui(unsafe { &UiRenderState(ptr) }, view, mut c)
	})
}

// BuildUiMesh clips, triangulates and batches the extracted quads.
struct BuildUiMesh {
	state voidptr
mut:
	nodes     ecs.Res[quads.ExtractedUiNodes]
	materials ecs.Res[quads.UiMaterials]
}

fn (mut s BuildUiMesh) run() ! {
	mut st := unsafe { &UiRenderState(s.state) }
	quads.build_ui_mesh_into(s.nodes.get().nodes, mut st.mesh, mut st.order)
	st.materials = s.materials.get().materials.clone()
}

struct PrepareUi {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s PrepareUi) run() ! {
	mut st := unsafe { &UiRenderState(s.state) }
	ctx := render.context()
	if !ctx.device.ready {
		return
	}
	st.release_views()
	if st.mesh.indices.len == 0 {
		return
	}
	vb_bytes := unsafe { (&u8(st.mesh.vertices.data)).vbytes(st.mesh.vertices.len * int(sizeof(f32))) }
	ib_bytes := unsafe { (&u8(st.mesh.indices.data)).vbytes(st.mesh.indices.len * int(sizeof(u32))) }
	vertices := ensure_ui_buffer(mut st.vertex_buffer, .vertex, vb_bytes.len, 'ui vertices')!
	indices := ensure_ui_buffer(mut st.index_buffer, .index, ib_bytes.len, 'ui indices')!
	vertices.write(vb_bytes, 0)!
	indices.write(ib_bytes, 0)!
	mut cache := render.pipeline_cache()
	for view in ctx.views {
		mut batches := []quads.UiBatch{}
		mut material_pipelines := map[string]render.CachedRenderPipelineId{}
		for b in st.mesh.batches {
			if b.camera != view.entity {
				continue
			}
			batches << b
			if b.material != '' && b.material !in material_pipelines {
				if m := st.materials[b.material] {
					material_pipelines[b.material] = cache.queue_render_pipeline(ui_material_pipeline(m,
						view.format))
				}
			}
		}
		if batches.len == 0 {
			continue
		}
		st.views[view.entity.to_bits()] = PreparedUiView{
			format:             view.format
			pipeline:           cache.queue_render_pipeline(ui_pipeline(view.format))
			material_pipelines: material_pipelines
			vertices:           vertices
			indices:            indices
			batches:            batches
			viewport:           [f32(view.viewport[2]), f32(view.viewport[3]), 0, 0]!
		}
	}
}

fn (mut st UiRenderState) release_views() {
	st.views.clear()
}

fn (mut st UiRenderState) release_buffers() {
	if b := st.vertex_buffer {
		b.destroy()
	}
	if b := st.index_buffer {
		b.destroy()
	}
	st.vertex_buffer = none
	st.index_buffer = none
}

// ensure_ui_buffer returns `slot`'s transient buffer, made again (at the next
// power of two) when it is smaller than `size` bytes.
fn ensure_ui_buffer(mut slot ?render.GpuBuffer, kind render.BufferKind, size int, label string) !render.GpuBuffer {
	if b := slot {
		if b.size >= size {
			return b
		}
		b.destroy()
		slot = none
	}
	mut capacity := 4096
	for capacity < size {
		capacity *= 2
	}
	b := render.create_transient_buffer(kind, capacity, label)!
	slot = b
	return b
}

fn draw_ui(st &UiRenderState, view &render.ExtractedView, mut ctx render.RenderContext) {
	prepared := st.views[view.entity.to_bits()] or { return }
	if prepared.format != view.format {
		log.error('ui: prepared target differs from the active pass')
		return
	}
	fallback := ctx.fallback or { return }
	white := fallback.texture(.d2)
	sampler := ctx.default_sampler() or { return }
	images := render.render_assets_opt[render.GpuImage]()
	cache := render.pipeline_cache()
	mut pass := render.TrackedRenderPass{}
	viewport := prepared.viewport
	// The applied pipeline (when `applied`): '' the UI pipeline, else a
	// material key.
	mut applied := false
	mut current := ''
	for b in prepared.batches {
		if !applied || current != b.material {
			applied = false
			pid := if b.material == '' {
				prepared.pipeline
			} else {
				// An unregistered material is not drawn (Bevy skips nodes whose
				// material is not loaded).
				prepared.material_pipelines[b.material] or { continue }
			}
			if !pass.set_cached_pipeline(cache, pid) {
				continue
			}
			// sokol needs the buffers and uniforms again after a pipeline change.
			pass.set_vertex_buffer(0, prepared.vertices.handle, 0)
			pass.set_index_buffer(prepared.indices.handle, 0)
			pass.set_uniforms(0, unsafe { (&u8(&viewport[0])).vbytes(16) })
			current = b.material
			applied = true
		}
		if b.material != '' && b.image_key == '' {
			// A material without an image binds nothing.
			pass.clear_bindings()
			pass.draw(b.index_start, b.index_count, 1)
			continue
		}
		mut tex_view := white.view
		mut smp := sampler.handle
		if b.image_key != '' {
			if store := images {
				if gi := store.get(b.image_id) {
					tex_view = gi.texture.view
					smp = gi.sampler.handle
				}
			}
		}
		group := render.BindGroup.new([render.BindGroupView{
			slot: 0
			view: tex_view
		}], [render.BindGroupSampler{
			slot:    0
			sampler: smp
		}])
		pass.set_bind_group(0, &group)
		pass.draw(b.index_start, b.index_count, 1)
	}
}
