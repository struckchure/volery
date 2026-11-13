// specialized_mesh_pipeline is Bevy's
// `examples/shader_advanced/specialized_mesh_pipeline.rs`: a user
// specialiser over the mesh pipeline (`SpecializedMeshPipelines`) with a
// custom draw function, for more flexibility than the material API. Three
// triangles with vertex colours and a white rectangle without them are
// queued into the `Opaque3d` phase; the specialiser picks the vertex
// attributes and shader defs from each mesh's layout, and the shader
// (assets/shaders/specialized_mesh_pipeline.glsl) reads the mesh uniforms
// at the batched instance index.
//
// Not in Bevy: the rectangle's positions are not compressed (Volery meshes
// have no compression yet). There is no render-world mirror of
// `CustomRenderedEntity`; the extract system copies each 3D view's visible
// entities of its visibility class, and the queue system re-adds them
// every frame (adding is idempotent; entities no longer visible are
// removed) instead of following `DirtySpecializations` and pending
// queues. Mesh layouts are interned by the example. The specialiser adds
// the mesh bindings' uniform-batch def on GL 4.1 (Bevy's WebGL2 limits),
// and the depth format comes from the view key. The shader's compiled
// variants come from `volery.assets.shaders.gen` (built by
// tools/shaders.vsh), and the example exits after a few frames unless run
// with `VOLERY_INTERACTIVE=1`.
import hash.fnv1a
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
import volery.shader
import volery.shape
import volery.transform
import volery.window

// CustomRenderedEntity marks the meshes rendered with the specialised
// pipeline. Its `on_add` hook adds its visibility class, so the visibility
// checks list it in each view's `VisibleEntities`.
struct CustomRenderedEntity {}

fn (c &CustomRenderedEntity) on_add(mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
	camera.add_visibility_class[CustomRenderedEntity](mut dw, ctx)
}

// required returns the components `CustomRenderedEntity` requires.
fn (c CustomRenderedEntity) required() []ecs.Required {
	return [ecs.require(camera.VisibilityClass{})]
}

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
		.add_plugins(CustomRenderedMeshPipelinePlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{
			script: sdl.ScriptedInput{
				exit_after: 5
			}
		})
		.add_systems(app.startup, ecs.system(Setup{}))
		.run()
}

// Setup spawns the meshes and the camera.
struct Setup {
mut:
	commands ecs.Commands
	meshes   ecs.ResMut[asset.Assets[mesh.Mesh]]
}

fn (mut s Setup) run() ! {
	// A custom triangle mesh with colours: the example only uses a limited
	// set of vertex attributes for simplicity.
	tri := mesh.Mesh.new(.triangle_list, image.RenderAssetUsages{}).with_inserted_indices(mesh.indices_u32([
		u32(0),
		1,
		2,
	])).with_inserted_attribute(mesh.attribute_position, mesh.float32x3([
		[f32(-0.5), -0.5, 0]!,
		[f32(0.5), -0.5, 0]!,
		[f32(0), 0.25, 0]!,
	])).with_inserted_attribute(mesh.attribute_color, mesh.float32x4([
		[f32(1), 0, 0, 1]!,
		[f32(0), 1, 0, 1]!,
		[f32(0), 0, 1, 1]!,
	]))
	mut meshes := s.meshes.get_mut()
	// Three triangles to show that batching works.
	for i, x in [f32(-0.5), 0, 0.5] {
		y := [f32(-0.25), 0.5, -0.25][i]
		h := meshes.add(tri)
		s.commands.spawn(CustomRenderedEntity{}).insert(mesh.Mesh3d{h}).insert(transform.from_xyz(x,
			y, 0))
	}
	mut rect := mesh.rectangle(shape.Rectangle{
		half_size: math.Vec2{0.25, 0.25}
	})
	rect.remove_attribute(mesh.attribute_normal.id) or {}
	rect.remove_attribute(mesh.attribute_uv_0.id) or {}
	rh := meshes.add(rect)
	s.commands.spawn(CustomRenderedEntity{}).insert(mesh.Mesh3d{rh}).insert(transform.from_xyz(0,
		-1.0 / 3.0, -1))
	// Move the camera back a bit to see all the triangles.
	s.commands.spawn(camera.Camera3d{}).insert(transform.from_xyz(0, 0, 3).looking_at(math.Vec3{},
		math.Vec3{0, 1, 0}))
}

// CustomMeshState is the render world's state of the example (Bevy's
// `CustomMeshPipeline`, `SpecializedMeshPipelines<CustomMeshPipeline>` and
// the queues): one heap object shared by the systems and the draw
// function.
@[heap]
struct CustomMeshState {
mut:
	visible_entities ecs.ComponentId
	class            int
	// visible holds each 3D view's visible custom entities, by view.
	visible     map[u64][]ecs.Entity
	queued      map[u64][]ecs.Entity
	pipeline    CustomMeshPipeline
	pipelines   render.SpecializedMeshPipelines
	layouts     mesh.MeshVertexBufferLayouts
	layout_refs map[string]mesh.MeshVertexBufferLayoutRef
	opaque      render.PhaseId
	draw_fn     render.DrawFunctionId
}

// CustomRenderedMeshPipelinePlugin adds the extract and queue systems and
// registers the draw function with the `Opaque3d` phase.
struct CustomRenderedMeshPipelinePlugin {}

fn (p CustomRenderedMeshPipelinePlugin) build(mut a app.App) {
	mut st := &CustomMeshState{}
	mut w := a.world_mut()
	st.visible_entities = w.register_component[camera.VisibleEntities]()
	st.class = camera.visibility_class_id[CustomRenderedEntity]()
	mut phases := render.render_phases()
	st.opaque = phases.binned_phase_id(pbr.opaque_3d) or {
		panic('specialized_mesh_pipeline: add pbr.MeshMaterialPlugin first')
	}
	ptr := voidptr(st)
	mut opaque := phases.binned_phase(st.opaque)
	st.draw_fn = opaque.draw_functions.add('draw_specialized_pipeline_commands', draw_specialized_pipeline_commands,
		ptr)
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractCustomRendered{
		state: ptr
	}))
	sub.add_systems(render.render_schedule, ecs.system(QueueCustomMeshPipeline{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.queue)))
}

// CustomMeshPipeline holds what specialising needs: the base mesh
// pipeline (for the mesh bindings' defs) and the shader.
struct CustomMeshPipeline {
	mesh_pipeline pbr.MeshPipeline
	shader        string = '/shaders/specialized_mesh_pipeline'
}

// specialize builds the pipeline of a mesh key and vertex layout (Bevy's
// `SpecializedMeshPipeline::specialize`). The key is the mesh pipeline's
// own `MeshPipelineKey`, but it could be anything.
fn (p &CustomMeshPipeline) specialize(key u64, layout &mesh.MeshVertexBufferLayout) !render.RenderPipelineDescriptor {
	mesh_key := pbr.MeshPipelineKey(key)
	mut shader_defs := p.mesh_pipeline.per_object_buffer_defs()
	// The vertex attributes of a standard mesh, at the shader's locations.
	mut vertex_attributes := []mesh.VertexAttributeDescriptor{}
	if layout.contains(mesh.attribute_position.id) {
		vertex_attributes << mesh.attribute_position.at_shader_location(0)
	}
	if layout.contains(mesh.attribute_color.id) {
		shader_defs << shader.def_bool('VERTEX_COLORS', true)
		vertex_attributes << mesh.attribute_color.at_shader_location(1)
	}
	// The vertex buffer layout follows from the vertex attributes.
	vertex_buffer_layout := layout.get_layout(vertex_attributes)!
	return render.RenderPipelineDescriptor{
		label:         'Specialized Mesh Pipeline'
		shader_module: p.shader
		shader_defs:   shader_defs
		vertex:        render.VertexState{
			buffers: [vertex_buffer_layout]
		}
		fragment:      render.FragmentState{
			targets: [
				render.ColorTargetState{
					// Specialise on the view's target format.
					format: mesh_key.target_format()
					// Only opaque meshes here; alpha blending would be set
					// here.
					blend:  none
				},
			]
		}
		primitive:     render.PrimitiveState{
			topology:     mesh_key.primitive_topology()
			index_format: mesh_key.index_format()
			front_face:   .ccw
			cull_mode:    render.Face.back
		}
		// If the view has no depth buffer this needs to change.
		depth_stencil: render.DepthStencilState{
			format:              mesh_key.depth_format() or { render.TextureFormat.depth24_plus_stencil8 }
			depth_write_enabled: true
			depth_compare:       .greater_equal
		}
		// It's generally recommended to specialise for MSAA.
		multisample:   render.MultisampleState{
			count: mesh_key.msaa_samples()
		}
	}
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
	mut st := unsafe { &CustomMeshState(s.state) }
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

// QueueCustomMeshPipeline specialises and enqueues the custom rendered
// meshes into the opaque phase of each view.
struct QueueCustomMeshPipeline {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s QueueCustomMeshPipeline) run() ! {
	mut st := unsafe { &CustomMeshState(s.state) }
	ctx := render.context()
	if !ctx.device.ready {
		return
	}
	mut phases := render.render_phases()
	opaque := phases.binned_phase(st.opaque)
	mesh_state := pbr.mesh_material_state()
	meshes := render.render_assets[render.GpuMesh]()
	for v in ctx.views {
		vk := v.entity.to_bits()
		visible := st.visible[vk] or { continue }
		// The view's phase exists once pbr queued the view.
		mut phase := opaque.get(render.ViewKey(vk)) or { continue }
		view_key := pbr.mesh_view_key(&v)
		// Remove the meshes that are no longer visible.
		mut now := map[u64]bool{}
		for e in visible {
			now[e.to_bits()] = true
		}
		for e in st.queued[vk] or { []ecs.Entity{} } {
			if !now[e.to_bits()] {
				phase.remove(e)
			}
		}
		for e in visible {
			// The mesh instance and its GPU mesh (not there while loading).
			inst := mesh_state.render_mesh_instance(e.to_bits()) or { continue }
			gm := meshes.get_by_key(inst.mesh_key) or { continue }
			// Specialise the key for the mesh: here only its topology and
			// index format.
			index := if _ := gm.index_buffer { ?mesh.IndexFormat(gm.index_format) } else { none }
			mesh_key := u64(view_key) | u64(pbr.key_from_primitive_topology_and_index(gm.topology,
				index))
			layout_ref := st.layout_refs[inst.mesh_key] or {
				r := st.layouts.insert(gm.layout)
				st.layout_refs[inst.mesh_key] = r
				r
			}
			pipeline := st.pipelines.specialize(mut phases.pipeline_cache, &st.pipeline,
				mesh_key, layout_ref, st.layouts.get(layout_ref)) or {
				eprintln('specialized_mesh_pipeline: ${err}')
				continue
			}
			// The mesh asset is the bin key; the entities of one bin are
			// drawn in one batch.
			phase.add(render.pack_batch_set_key(pipeline, st.draw_fn, 0, 0, 0), fnv1a.sum64_string(inst.mesh_key),
				e, e, 0, .batchable_mesh)
		}
		st.queued[vk] = visible
	}
}

// draw_specialized_pipeline_commands draws one batch: the pipeline, the
// view uniforms, the mesh uniforms and the mesh (Bevy's
// `SetItemPipeline`, `SetMeshViewBindGroup<0>`, `SetMeshBindGroup<2>` and
// `DrawMesh`).
fn draw_specialized_pipeline_commands(mut pass render.TrackedRenderPass, _ render.ViewKey, item &render.PhaseItem, _ voidptr) render.DrawResult {
	if !render.set_item_pipeline(mut pass, render.pipeline_cache(), item) {
		return .skip
	}
	mesh_state := pbr.mesh_material_state()
	mesh_state.set_mesh_view_bind_group(mut pass)
	mesh_state.set_mesh_bind_group(mut pass, item)
	return mesh_state.draw_mesh(mut pass, item)
}
