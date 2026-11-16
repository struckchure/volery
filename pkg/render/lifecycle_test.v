module render

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.mesh
import volery.pkg.shape
import volery.internal.sokol_gfx as sg
import volery.pkg.window
import volery.pkg.asset

@[heap]
struct CleanupTrace {
mut:
	calls []int
}

fn lifecycle_headless_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(RenderPlugin{})
	a.add_plugins(MeshRenderAssetPlugin{})
	mut ctx := context()
	ctx.init_headless() or { panic(err) }
	return a
}

fn lifecycle_dummy_shader_desc(_ sg.Backend) &sg.ShaderDesc {
	return &sg.ShaderDesc{ label: c'lifecycle_test' }
}

fn test_device_cleanup_is_before_shutdown_idempotent_and_survives_reopen() {
	mut a := app.App.new()
	a.add_plugins(RenderPlugin{})
	mut ctx := context()
	mut trace := &CleanupTrace{}
	ctx.register_device_cleanup(fn [mut trace] (mut c RenderContext) {
		assert c.device.ready
		assert sg.is_valid()
		trace.calls << 1
	})
	ctx.register_device_cleanup(fn [mut trace] (mut c RenderContext) {
		assert c.device.ready
		assert sg.is_valid()
		trace.calls << 2
	})
	ctx.init_headless() or { panic(err) }
	// Cached view textures and image targets are render attachments, whose
	// initial contents are supplied by passes rather than immutable uploads.
	attachment := TextureDescriptor{
		width:  4
		height: 4
		usage:  TextureUsages{ render_attachment: true }
	}
	ctx.texture_cache.get(attachment) or { panic(err) }
	ctx.image_targets['test'] = create_texture(attachment, []) or {
		panic(err)
	}
	ctx.default_sampler() or { panic(err) }
	ctx.tonemapping_luts() or { panic(err) }
	mut cache := pipeline_cache()
	id := cache.queue_render_pipeline(RenderPipelineDescriptor{
		shader_desc: lifecycle_dummy_shader_desc
		fragment:    FragmentState{ targets: [ColorTargetState{ format: .rgba8_unorm }] }
	})
	cache.process_queue()
	pipeline := cache.get_render_pipeline(id) or { panic('pipeline not prepared') }
	ctx.shutdown()
	assert trace.calls == [2, 1]
	assert !ctx.device.ready
	assert !sg.is_valid()
	assert ctx.texture_cache.len() == 0
	assert ctx.image_targets.len == 0
	assert ctx.fallback == none
	assert ctx.fallback_zero == none
	assert ctx.sampler == none
	assert voidptr(ctx) !in tonemapping_states
	assert cache.get_render_pipeline(id) == none
	assert cache.get_render_pipeline_state(id) == .queued
	assert cache.waiting_len() == 1
	ctx.shutdown()
	assert trace.calls == [2, 1]
	ctx.init_headless() or { panic(err) }
	assert ctx.fallback != none
	cache.process_queue()
	reopened := cache.get_render_pipeline(id) or { panic('pipeline not recreated') }
	assert reopened.id != 0
	// Sokol may recycle resource ids across full setup/shutdown; validity on
	// the new device, rather than numeric inequality, is the lifecycle rule.
	assert pipeline.id != 0
	assert sg.query_pipeline_state(reopened) == .valid
	ctx.shutdown()
	assert trace.calls == [2, 1, 2, 1]
}

fn test_prepared_mesh_replacement_removal_and_reopen() {
	mut a := lifecycle_headless_app()
	mut ctx := context()
	defer { ctx.shutdown() }
	mut w := a.world_mut()
	mut resource := w.resource_mut[asset.Assets[mesh.Mesh]]()
	mut meshes := resource.get_mut()
	h := meshes.add(mesh.cuboid(shape.Cuboid{}))
	owner := meshes.retain(h) or { panic(err) }
	defer { owner.release() or { panic(err) } }
	a.update()
	a.update()
	first := render_assets[GpuMesh]().get(h.id) or { panic('mesh not prepared') }
	meshes.insert(h.id, mesh.cuboid(shape.Cuboid{}))
	a.update()
	a.update()
	second := render_assets[GpuMesh]().get(h.id) or { panic('replacement not prepared') }
	assert second.vertex_buffer.handle.id != first.vertex_buffer.handle.id
	assert sg.query_buffer_state(first.vertex_buffer.handle) != .valid
	ctx.shutdown()
	assert render_assets[GpuMesh]().len() == 0
	assert !ctx.device.ready && !sg.is_valid()
	ctx.init_headless() or { panic(err) }
	assert sg.query_backend() == .dummy
	a.update()
	rebuilt := render_assets[GpuMesh]().get(h.id) or { panic('mesh not rebuilt after reopen') }
	assert sg.query_buffer_state(rebuilt.vertex_buffer.handle) == .valid
	meshes.remove(h.id) or { panic('mesh missing') }
	a.update()
	a.update()
	assert render_assets[GpuMesh]().len() == 0
	assert sg.query_buffer_state(rebuilt.vertex_buffer.handle) != .valid
	ctx.shutdown()
	ctx.init_headless() or { panic(err) }
	a.update()
	assert render_assets[GpuMesh]().len() == 0
}

fn test_last_window_and_owner_removal_release_device_but_headless_survives() {
	mut a := app.App.new()
	a.add_plugins(RenderPlugin{})
	mut ctx := context()
	ctx.init_headless() or { panic(err) }
	ctx.reconcile_device_window()
	assert ctx.device.ready // an intentionally headless device is not a lost window
	ctx.device.surface = window.GlSurface{ swap: fn () {} }
	ctx.device.window_entity = ecs.Entity.from_bits(123)
	ctx.windows = [ExtractedWindow{
		entity:  ecs.Entity.from_bits(456)
		handles: window.GlSurface{ swap: fn () {} }
	}]
	ctx.reconcile_device_window()
	assert !ctx.device.ready
	ctx.init_headless() or { panic(err) }
	ctx.device.window_entity = ecs.Entity.from_bits(456)
	window.prepare_surface_destruction(ecs.Entity.from_bits(123))
	assert ctx.device.ready
	window.prepare_surface_destruction(ecs.Entity.from_bits(456))
	assert !ctx.device.ready
	ctx.init_headless() or { panic(err) }
	window.prepare_backend_shutdown()
	assert !ctx.device.ready
}

struct BorrowedShaderSpecializer {
	shader sg.Shader
}

fn (s &BorrowedShaderSpecializer) specialize(_ u64) !RenderPipelineDescriptor {
	return RenderPipelineDescriptor{ shader: s.shader }
}

struct BorrowedMeshShaderSpecializer {
	shader sg.Shader
}

fn (s &BorrowedMeshShaderSpecializer) specialize(_ u64, _ &mesh.MeshVertexBufferLayout) !RenderPipelineDescriptor {
	return RenderPipelineDescriptor{ shader: s.shader }
}

fn test_raw_shader_reset_invalidates_key_and_specialized_pipeline() {
	// No GPU calls: queued raw handles are invalidated, not destroyed. Reuse
	// the exact same numeric shader handle to model a fresh device's ids.
	mut cache := PipelineCache{}
	mut specialized := SpecializedRenderPipelines{}
	mut mesh_specialized := SpecializedMeshPipelines{}
	specializer := BorrowedShaderSpecializer{ shader: sg.Shader{ id: 42 } }
	mesh_specializer := BorrowedMeshShaderSpecializer{ shader: specializer.shader }
	layout := mesh.MeshVertexBufferLayout{}
	first := specialized.specialize(mut cache, &specializer, 7) or { panic(err) }
	first_mesh := mesh_specialized.specialize(mut cache, &mesh_specializer, 7,
		mesh.MeshVertexBufferLayoutRef(0), &layout) or { panic(err) }
	assert first_mesh == first
	assert cache.waiting_len() == 1
	cache.reset_device()
	assert cache.get_render_pipeline_state(first) == .err
	assert cache.waiting_len() == 0
	second := specialized.specialize(mut cache, &specializer, 7) or { panic(err) }
	second_mesh := mesh_specialized.specialize(mut cache, &mesh_specializer, 7,
		mesh.MeshVertexBufferLayoutRef(0), &layout) or { panic(err) }
	assert second_mesh == second
	assert second != first
	assert cache.get_render_pipeline_state(second) == .queued
	assert cache.waiting_len() == 1
	direct := cache.queue_render_pipeline(RenderPipelineDescriptor{ shader: specializer.shader })
	assert direct == second
}

fn test_texture_destroy_releases_resolve_attachment_view() {
	mut a := lifecycle_headless_app()
	mut ctx := context()
	defer { ctx.shutdown() }
	texture := create_texture(TextureDescriptor{
		width:  4
		height: 4
		format: .rgba8_unorm
		usage:  TextureUsages{ texture_binding: true, resolve_target: true }
	}, []) or { panic(err) }
	assert texture.attachment_view.id != 0
	assert sg.query_view_state(texture.attachment_view) == .valid
	texture.destroy()
	assert sg.query_view_state(texture.attachment_view) != .valid
	assert sg.query_view_state(texture.view) != .valid
	assert sg.query_image_state(texture.image) != .valid
	_ = a
}
