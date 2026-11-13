// custom_shader_instancing is Bevy's
// `examples/shader_advanced/custom_shader_instancing.rs`: a shader that
// renders a mesh many times in one draw call. A cube carries 100 instances
// (a 10 x 10 grid of offsets, scales and colours); a custom draw function
// binds the cube's vertex buffer and an instance vertex buffer and draws
// them all in one call, through a specialiser over the mesh pipeline that
// swaps the shader (assets/shaders/instancing.glsl) and adds the instance
// buffer's layout. The item goes into the `Transparent3d` phase.
//
// Bevy batches and instances meshes with the same mesh and material by
// itself; this example shows a custom instancing implementation on the low
// level render API.
//
// Not in Bevy: there is no render-world mirror of `InstanceMaterialData`
// (Bevy's `ExtractComponentPlugin`); the extract system copies the
// instance data of the entities each 3D view sees. The instance buffer is
// a transient vertex buffer rewritten every frame (Bevy creates a new
// buffer every frame). The sort key uses the mesh's origin rather than its
// box centre (the cube's box is centred on it), and the camera needs no
// `NoIndirectDrawing` (Volery draws without indirect calls). The shader's
// compiled variants come from `volery.assets.shaders.gen` (built by
// tools/shaders.vsh), and the example exits after a few frames unless run
// with `VOLERY_INTERACTIVE=1`.
import volery
import volery.app
import volery.asset
import volery.assets.shaders.gen
import volery.camera
import volery.color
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
import volery.shape
import volery.transform
import volery.window

// InstanceData is one instance: its offset, scale and colour (32 bytes,
// the instance buffer's stride).
struct InstanceData {
	position math.Vec3
	scale    f32
	color    [4]f32
}

// InstanceMaterialData holds the instances of a mesh.
struct InstanceMaterialData {
	data []InstanceData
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
		.add_plugins(CustomMaterialPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{
			script: sdl.ScriptedInput{
				exit_after: 5
			}
		})
		.add_systems(app.startup, ecs.system(Setup{}))
		.run()
}

// Setup spawns the instanced cube and the camera.
struct Setup {
mut:
	commands ecs.Commands
	meshes   ecs.ResMut[asset.Assets[mesh.Mesh]]
}

fn (mut s Setup) run() ! {
	mut data := []InstanceData{cap: 100}
	for xi in 1 .. 11 {
		for yi in 1 .. 11 {
			x := f32(xi) / 10
			y := f32(yi) / 10
			data << InstanceData{
				position: math.Vec3{x * 10 - 5, y * 10 - 5, 0}
				scale:    1
				color:    color.hsla(x * 360, y, 0.5, 1).to_linear().to_f32_array()
			}
		}
	}
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.25, 0.25, 0.25}
	}))
	// Frustum culling uses the mesh's box at the entity's transform: the
	// instances are not taken into account, so the cube at the origin would
	// cull all of them when it leaves the view. `NoFrustumCulling` turns
	// culling off for it.
	s.commands.spawn(mesh.Mesh3d{cube}).insert(InstanceMaterialData{data}).insert(camera.NoFrustumCulling{})
	s.commands.spawn(camera.Camera3d{}).insert(transform.from_xyz(0, 0, 15).looking_at(math.Vec3{},
		math.Vec3{0, 1, 0}))
}

// InstanceBuffer is an entity's instance vertex buffer and instance count.
struct InstanceBuffer {
	buffer render.GpuBuffer
	length int
}

// InstancingState is the render world's state of the example (Bevy's
// `CustomPipeline`, `SpecializedMeshPipelines<CustomPipeline>`, the
// extracted `InstanceMaterialData` and the `InstanceBuffer`s): one heap
// object shared by the systems and the draw function.
@[heap]
struct InstancingState {
mut:
	visible_entities ecs.ComponentId
	data_id          ecs.ComponentId
	mesh_class       int
	// instances holds the extracted instance data, by main entity.
	instances map[u64][]InstanceData
	// visible holds each 3D view's visible instanced entities, by view.
	visible     map[u64][]ecs.Entity
	queued      map[u64][]ecs.Entity
	buffers     map[u64]InstanceBuffer
	pipeline    CustomPipeline
	pipelines   render.SpecializedMeshPipelines
	layouts     mesh.MeshVertexBufferLayouts
	layout_refs map[string]mesh.MeshVertexBufferLayoutRef
	transparent render.PhaseId
	draw_fn     render.DrawFunctionId
}

// CustomMaterialPlugin adds the extract, prepare and queue systems and
// registers the draw function with the `Transparent3d` phase.
struct CustomMaterialPlugin {}

fn (p CustomMaterialPlugin) build(mut a app.App) {
	mut st := &InstancingState{}
	mut w := a.world_mut()
	st.visible_entities = w.register_component[camera.VisibleEntities]()
	st.data_id = w.register_component[InstanceMaterialData]()
	st.mesh_class = camera.visibility_class_id[mesh.Mesh3d]()
	mut phases := render.render_phases()
	st.transparent = phases.sorted_phase_id(pbr.transparent_3d) or {
		panic('custom_shader_instancing: add pbr.MeshMaterialPlugin first')
	}
	ptr := voidptr(st)
	mut transparent := phases.sorted_phase(st.transparent)
	st.draw_fn = transparent.draw_functions.add('draw_custom', draw_custom, ptr)
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractInstanceMaterialData{
		state: ptr
	}))
	sub.add_systems(render.render_schedule, ecs.system(QueueCustom{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.queue)))
	sub.add_systems(render.render_schedule, ecs.system(PrepareInstanceBuffers{
		state: ptr
	}).in_set(ecs.set(render.RenderSystems.prepare)))
}

// CustomPipeline specialises the mesh pipeline with the instancing shader
// and the instance buffer (Bevy's `SpecializedMeshPipeline` for
// `CustomPipeline`).
struct CustomPipeline {
	shader        string = '/shaders/instancing'
	mesh_pipeline pbr.MeshPipeline
}

fn (p &CustomPipeline) specialize(key u64, layout &mesh.MeshVertexBufferLayout) !render.RenderPipelineDescriptor {
	descriptor := p.mesh_pipeline.specialize(key, layout)!
	mut buffers := descriptor.vertex.buffers.clone()
	buffers << mesh.VertexBufferLayout{
		array_stride: u64(sizeof(InstanceData))
		step_mode:    .instance
		attributes:   [
			mesh.VertexAttribute{
				format:          .float32x4
				offset:          0
				shader_location: 3 // locations 0-2 are the position, normal and uv
			},
			mesh.VertexAttribute{
				format:          .float32x4
				offset:          u64(mesh.VertexFormat.float32x4.size())
				shader_location: 4
			},
		]
	}
	return render.RenderPipelineDescriptor{
		...descriptor
		shader_module: p.shader
		vertex:        render.VertexState{
			buffers: buffers
		}
	}
}

// ExtractInstanceMaterialData copies the instance data of the entities
// the 3D views see, and each view's visible list.
struct ExtractInstanceMaterialData {
	state voidptr
mut:
	main    ecs.MainThread
	extract ecs.Res[extract.ExtractContext]
}

fn (mut s ExtractInstanceMaterialData) run() ! {
	mut st := unsafe { &InstancingState(s.state) }
	main_world := s.extract.get().main_world()
	st.visible.clear()
	st.instances.clear()
	for v in render.context().views {
		if v.core != .core_3d {
			continue
		}
		vp := main_world.get_by_id(v.entity, st.visible_entities) or { continue }
		ve := unsafe { &camera.VisibleEntities(vp) }
		mut list := []ecs.Entity{}
		for e in ve.get(st.mesh_class) {
			dp := main_world.get_by_id(e, st.data_id) or { continue }
			list << e
			if e.to_bits() !in st.instances {
				st.instances[e.to_bits()] = unsafe { &InstanceMaterialData(dp) }.data.clone()
			}
		}
		st.visible[v.entity.to_bits()] = list
	}
}

// QueueCustom specialises the pipeline of each instanced mesh and adds it
// to the transparent phase of each view.
struct QueueCustom {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s QueueCustom) run() ! {
	mut st := unsafe { &InstancingState(s.state) }
	ctx := render.context()
	if !ctx.device.ready {
		return
	}
	mut phases := render.render_phases()
	transparent := phases.sorted_phase(st.transparent)
	mesh_state := pbr.mesh_material_state()
	meshes := render.render_assets[render.GpuMesh]()
	for v in ctx.views {
		vk := v.entity.to_bits()
		visible := st.visible[vk] or { continue }
		// The view's phase exists once pbr queued the view.
		mut phase := transparent.get(render.ViewKey(vk)) or { continue }
		view_key := pbr.mesh_view_key(&v)
		rangefinder := render.ViewRangefinder3d.from_world_from_view(math.affine3a_from_mat4(v.world_from_view))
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
			inst := mesh_state.render_mesh_instance(e.to_bits()) or { continue }
			gm := meshes.get_by_key(inst.mesh_key) or { continue }
			index := if _ := gm.index_buffer { ?mesh.IndexFormat(gm.index_format) } else { none }
			key := u64(view_key) | u64(pbr.key_from_primitive_topology_and_index(gm.topology,
				index))
			layout_ref := st.layout_refs[inst.mesh_key] or {
				r := st.layouts.insert(gm.layout)
				st.layout_refs[inst.mesh_key] = r
				r
			}
			pipeline := st.pipelines.specialize(mut phases.pipeline_cache, &st.pipeline,
				key, layout_ref, st.layouts.get(layout_ref)) or {
				eprintln('custom_shader_instancing: ${err}')
				continue
			}
			center := inst.transform.transform_point3(math.Vec3{})
			phase.add_retained(render.PhaseItem{
				entity:      e
				main_entity: e
				pipeline:    pipeline
				draw_fn:     st.draw_fn
				sort_key:    u64(render.f32_sort_key(rangefinder.distance(center)))
			})
		}
		st.queued[vk] = visible
	}
}

// PrepareInstanceBuffers writes each entity's instances into its instance
// vertex buffer.
struct PrepareInstanceBuffers {
	state voidptr
mut:
	main ecs.MainThread
}

fn (mut s PrepareInstanceBuffers) run() ! {
	mut st := unsafe { &InstancingState(s.state) }
	if !render.context().device.ready {
		return
	}
	for k, data in st.instances {
		size := data.len * int(sizeof(InstanceData))
		if size == 0 {
			continue
		}
		mut ib := st.buffers[k] or {
			b := InstanceBuffer{
				buffer: render.create_transient_buffer(.vertex, size, 'instance data buffer')!
				length: data.len
			}
			st.buffers[k] = b
			b
		}
		if ib.buffer.size < size {
			ib.buffer.destroy()
			ib = InstanceBuffer{
				buffer: render.create_transient_buffer(.vertex, size, 'instance data buffer')!
			}
		}
		ib = InstanceBuffer{
			...ib
			length: data.len
		}
		st.buffers[k] = ib
		ib.buffer.write(unsafe { (&u8(data.data)).vbytes(size) }, 0)!
	}
}

// draw_custom draws an instanced mesh: the pipeline, the view and mesh
// uniforms, then the mesh's buffers with the instance buffer in slot 1,
// all instances in one call (Bevy's `DrawCustom`: `SetItemPipeline`,
// `SetMeshViewBindGroup<0>`, `SetMeshBindGroup<2>`, `DrawMeshInstanced`).
fn draw_custom(mut pass render.TrackedRenderPass, _ render.ViewKey, item &render.PhaseItem, user voidptr) render.DrawResult {
	st := unsafe { &InstancingState(user) }
	if !render.set_item_pipeline(mut pass, render.pipeline_cache(), item) {
		return .skip
	}
	mesh_state := pbr.mesh_material_state()
	mesh_state.set_mesh_view_bind_group(mut pass)
	mesh_state.set_mesh_bind_group(mut pass, item)
	// DrawMeshInstanced
	inst := mesh_state.render_mesh_instance(item.main_entity.to_bits()) or { return .skip }
	gm := render.render_assets[render.GpuMesh]().get_by_key(inst.mesh_key) or { return .skip }
	instance_buffer := st.buffers[item.main_entity.to_bits()] or { return .skip }
	pass.set_vertex_buffer(0, gm.vertex_buffer.handle, 0)
	pass.set_vertex_buffer(1, instance_buffer.buffer.handle, 0)
	if ib := gm.index_buffer {
		pass.set_index_buffer(ib.handle, 0)
	}
	pass.draw(0, gm.element_count(), instance_buffer.length)
	return .success
}
