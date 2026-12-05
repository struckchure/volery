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
	materials map[string]quads.UiMaterial
	views     map[u64]PreparedUiView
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
	st.mesh = quads.build_ui_mesh(s.nodes.get().nodes)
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
		vertices := render.create_buffer_with_data(.vertex, floats_bytes(st.mesh.vertices),
			'ui vertices')!
		indices := render.create_buffer_with_data(.index, u32s_bytes(st.mesh.indices),
			'ui indices') or {
			vertices.destroy()
			return err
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
	for _, v in st.views {
		v.vertices.destroy()
		v.indices.destroy()
	}
	st.views.clear()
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

fn floats_bytes(data []f32) []u8 {
	return unsafe { (&u8(data.data)).vbytes(data.len * int(sizeof(f32))).clone() }
}

fn u32s_bytes(data []u32) []u8 {
	return unsafe { (&u8(data.data)).vbytes(data.len * int(sizeof(u32))).clone() }
}
