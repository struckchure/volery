// custom_phase_item is Bevy's `examples/shader_advanced/custom_phase_item.rs`:
// it enqueues custom draw commands in a render phase. One entity with
// custom rendering is binned into the `Opaque3d` phase as a non-mesh item
// with its own pipeline (specialised on the view's MSAA) and its own draw
// function, which binds a vertex and an index buffer and draws a single
// triangle (assets/shaders/custom_phase_item.glsl) in clip space.
//
// Not in Bevy: there is no render-world mirror of `CustomRenderedEntity`
// (Bevy's `ExtractComponentPlugin`); the extract system copies each 3D
// view's visible entities of its visibility class instead, and the queue
// system re-adds them every frame (adding is idempotent; entities no
// longer visible are removed) instead of following `DirtySpecializations`.
// The pipeline is a `SpecializedRenderPipelines` over a base descriptor
// (Bevy's `Variants`), and the depth format is Volery's core 3D one
// (depth24 / stencil8). The shader's compiled variant comes from
// `volery.assets.shaders.gen` (built by tools/shaders.vsh), and the example
// exits after a few frames unless run with `VOLERY_INTERACTIVE=1`.
import volery
import volery.app
import volery.asset
import volery.assets.shaders.gen
import volery.camera
import volery.dev_tools.ci_testing
import volery.ecs
import volery.extract
import volery.image
import volery.input
import volery.math
import volery.mesh
import volery.pbr
import volery.render
import volery.sdl
import volery.transform
import volery.window

// CustomRenderedEntity marks the entity rendered with the custom phase
// item. Its `on_add` hook adds its visibility class, so the visibility
// checks list it in each view's `VisibleEntities`.
struct CustomRenderedEntity {}

fn (c &CustomRenderedEntity) on_add(mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
	camera.add_visibility_class[CustomRenderedEntity](mut dw, ctx)
}

// required returns the components `CustomRenderedEntity` requires.
fn (c CustomRenderedEntity) required() []ecs.Required {
	return [ecs.require(camera.VisibilityClass{})]
}

// Vertex is the CPU-side structure of one vertex of the triangle: its
// position and colour, each padded to 16 bytes.
struct Vertex {
	position math.Vec3
	pad0     u32
	color    math.Vec3
	pad1     u32
}

// vertices is a single triangle's worth of vertices.
const vertices = [
	Vertex{
		position: math.Vec3{-0.866, -0.5, 0.5}
		color:    math.Vec3{1, 0, 0}
	},
	Vertex{
		position: math.Vec3{0.866, -0.5, 0.5}
		color:    math.Vec3{0, 1, 0}
	},
	Vertex{
		position: math.Vec3{0, 1, 0.5}
		color:    math.Vec3{0, 0, 1}
	},
]

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	// Two chains: one longer chain of generic calls exhausts the pinned V's
	// memory (spikes/v_capabilities).
	a.add_plugins(render.ShaderVariantsPlugin{
		variants: gen.variants()
	})
		.add_plugins(pbr.MeshMaterialPlugin{})
		.add_plugins(CustomPhaseItemPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{
			script: sdl.ScriptedInput{
				exit_after: 5
			}
		})
		.add_systems(app.startup, ecs.system(Setup{}))
		.run()
}

// Setup spawns the entity with custom rendering and the camera.
struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	// The `Aabb` is necessary for the visibility checks to work.
	s.commands.spawn(camera.Visibility.inherited).insert(transform.Transform{}).insert(camera.Aabb{
		center:       math.vec3a(0, 0, 0)
		half_extents: math.vec3a_splat(0.5)
	}).insert(CustomRenderedEntity{})
	s.commands.spawn(camera.Camera3d{}).insert(transform.from_xyz(0, 0, 1).looking_at(math.Vec3{},
		math.Vec3{0, 1, 0}))
}

// CustomPhaseState is the render world's state of the example (Bevy's
// `CustomPhasePipeline`, `CustomPhaseItemBuffers` and the queues): one
// heap object shared by the systems and the draw function.
@[heap]
struct CustomPhaseState {
mut:
	visible_entities ecs.ComponentId
	class            int
	// visible holds each 3D view's visible custom entities, by view.
	visible map[u64][]ecs.Entity
	queued  map[u64][]ecs.Entity
	// pipelines caches the pipeline of each MSAA sample count.
	pipelines   render.SpecializedRenderPipelines
	specializer CustomPhaseSpecializer
	vertices    ?render.GpuBuffer
	indices     ?render.GpuBuffer
	opaque      render.PhaseId
	draw_fn     render.DrawFunctionId
}

// CustomPhaseItemPlugin adds the extract, prepare and queue systems and
// registers the draw function with the `Opaque3d` phase (Bevy's
// `add_render_command::<Opaque3d, DrawCustomPhaseItemCommands>`).
struct CustomPhaseItemPlugin {}

fn (p CustomPhaseItemPlugin) build(mut a app.App) {
	mut st := &CustomPhaseState{
		specializer: CustomPhaseSpecializer.new()
	}
	mut w := a.world_mut()
	st.visible_entities = w.register_component[camera.VisibleEntities]()
	st.class = camera.visibility_class_id[CustomRenderedEntity]()
	mut phases := render.render_phases()
	st.opaque = phases.binned_phase_id(pbr.opaque_3d) or {
		panic('custom_phase_item: add pbr.MeshMaterialPlugin first')
	}
	ptr := voidptr(st)
	mut opaque := phases.binned_phase(st.opaque)
	st.draw_fn = opaque.draw_functions.add('draw_custom_phase_item', draw_custom_phase_item,
		ptr)
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractCustomRendered{
		state: ptr
	}))
	sub.add_systems(render.render_schedule, ecs.system(PrepareCustomPhaseItemBuffers{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.prepare)))
	sub.add_systems(render.render_schedule, ecs.system(QueueCustomPhaseItem{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.queue)))
}

// ExtractCustomRendered copies each 3D view's visible entities of the
// `CustomRenderedEntity` class (Bevy's `RenderVisibleEntities`).
struct ExtractCustomRendered {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

fn (mut s ExtractCustomRendered) run() ! {
	mut st := unsafe { &CustomPhaseState(s.state) }
	main_world := s.extract.get().main_world()
	st.visible.clear()
	for v in render.context().views {
		if v.core != .core_3d {
			continue
		}
		vp := main_world.get_by_id(v.entity, st.visible_entities) or { continue }
		ve := unsafe { &camera.VisibleEntities(vp) }
		st.visible[v.entity.to_bits()] = ve.get(st.class)
	}
}

// PrepareCustomPhaseItemBuffers creates the vertex and index buffers once
// the device is up. As the custom phase item is a single triangle, they
// are uploaded once and then left alone.
struct PrepareCustomPhaseItemBuffers {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s PrepareCustomPhaseItemBuffers) run() ! {
	mut st := unsafe { &CustomPhaseState(s.state) }
	if !render.context().device.ready || st.vertices != none {
		return
	}
	vbytes := unsafe { (&u8(vertices.data)).vbytes(vertices.len * int(sizeof(Vertex))) }
	st.vertices = render.create_buffer_with_data(.vertex, vbytes, 'custom_phase_item_vertices')!
	indices := [u32(0), 1, 2]
	ibytes := unsafe { (&u8(indices.data)).vbytes(indices.len * 4) }
	st.indices = render.create_buffer_with_data(.index, ibytes, 'custom_phase_item_indices')!
}

// QueueCustomPhaseItem enqueues the entities with custom rendering into
// the opaque phase of each view, as non-mesh items: the batching skips the
// special handling meshes get.
struct QueueCustomPhaseItem {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s QueueCustomPhaseItem) run() ! {
	mut st := unsafe { &CustomPhaseState(s.state) }
	ctx := render.context()
	if !ctx.device.ready {
		return
	}
	mut phases := render.render_phases()
	opaque := phases.binned_phase(st.opaque)
	for v in ctx.views {
		vk := v.entity.to_bits()
		visible := st.visible[vk] or { continue }
		// The view's phase exists once pbr queued the view.
		mut phase := opaque.get(render.ViewKey(vk)) or { continue }
		// Remove the entities that are no longer visible.
		mut now := map[u64]bool{}
		for e in visible {
			now[e.to_bits()] = true
		}
		for e in st.queued[vk] or { []ecs.Entity{} } {
			if !now[e.to_bits()] {
				phase.remove(e)
			}
		}
		// Ordinarily the key would hold per-view settings such as HDR; for
		// simplicity the view's characteristics are hard-coded, except for
		// the number of MSAA samples.
		pipeline := st.pipelines.specialize(mut phases.pipeline_cache, &st.specializer,
			u64(v.msaa)) or { continue }
		// The bin key is arbitrary; non-mesh items need no mesh.
		key := render.pack_batch_set_key(pipeline, st.draw_fn, 0, 0, 0)
		for e in visible {
			phase.add(key, 0, e, e, 0, .non_mesh)
		}
		st.queued[vk] = visible
	}
}

// CustomPhaseSpecializer specialises the base descriptor for the view's
// MSAA sample count (Bevy's `Specializer<RenderPipeline>` with
// `CustomPhaseKey(Msaa)`).
struct CustomPhaseSpecializer {
	base render.RenderPipelineDescriptor
}

fn CustomPhaseSpecializer.new() CustomPhaseSpecializer {
	return CustomPhaseSpecializer{
		base: render.RenderPipelineDescriptor{
			label:         'custom render pipeline'
			shader_module: '/shaders/custom_phase_item'
			vertex:        render.VertexState{
				buffers: [
					mesh.VertexBufferLayout{
						array_stride: u64(sizeof(Vertex))
						step_mode:    .vertex
						// This needs to match the layout of `Vertex`.
						attributes:   [
							mesh.VertexAttribute{
								format:          .float32x3
								offset:          0
								shader_location: 0
							},
							mesh.VertexAttribute{
								format:          .float32x3
								offset:          16
								shader_location: 1
							},
						]
					},
				]
			}
			// sokol bakes the index format into the pipeline.
			primitive:     render.PrimitiveState{
				index_format: mesh.IndexFormat.uint32
			}
			fragment:      render.FragmentState{
				// Ordinarily you'd check whether the view is HDR and pick
				// its format; this is omitted for simplicity.
				targets: [
					render.ColorTargetState{
						format: .rgba8_unorm_srgb
					},
				]
			}
			// If the view has no depth buffer this needs to change.
			depth_stencil: render.DepthStencilState{
				format:              .depth24_plus_stencil8
				depth_write_enabled: false
				depth_compare:       .always
			}
		}
	}
}

fn (s &CustomPhaseSpecializer) specialize(key u64) !render.RenderPipelineDescriptor {
	return render.RenderPipelineDescriptor{
		...s.base
		multisample: render.MultisampleState{
			count: int(key)
		}
	}
}

// draw_custom_phase_item applies the item's pipeline, binds the vertex and
// index buffers and draws one triangle (Bevy's `SetItemPipeline` and
// `DrawCustomPhaseItem`).
fn draw_custom_phase_item(mut pass render.TrackedRenderPass, _ render.ViewKey, item &render.PhaseItem, user voidptr) render.DrawResult {
	st := unsafe { &CustomPhaseState(user) }
	if !render.set_item_pipeline(mut pass, render.pipeline_cache(), item) {
		return .skip
	}
	vb := st.vertices or { return .skip }
	ib := st.indices or { return .skip }
	// Tell the GPU where the vertices and indices are.
	pass.set_vertex_buffer(0, vb.handle, 0)
	pass.set_index_buffer(ib.handle, 0)
	// Draw one triangle (3 vertices).
	pass.draw(0, 3, 1)
	return .success
}
