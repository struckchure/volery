module render_workflow

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.window

@[heap]
struct ReopenTrace {
mut:
	mesh             ?render.GpuMesh
	image            ?render.GpuImage
	shared_sampler   ?render.Sampler
	destroyed_epochs int
}

struct ReopenProbe {
	trace           &ReopenTrace @[required]
	mesh_handle     asset.Handle[mesh.Mesh]
	image_handle    asset.Handle[image.Image]
	material_handle asset.Handle[pbr.StandardMaterial]
	camera_entity   ecs.Entity
mut:
	original_window ecs.Entity
	reopened_window ecs.Entity
	checkpoints     int
}

// run_window_reopen closes the only native window, preserves the App/assets,
// then opens a new owner and validates fresh prepared assets and native PNGs.
pub fn run_window_reopen() ! {
	fresh_outputs('reopen', ['before', 'after'])!
	mut a := base_app('Canonical device reopen: original owner')
	trace := &ReopenTrace{}
	mut ctx := render.context()
	// Reverse-order cleanup: install BEFORE PbrPlugin creates its asset hooks.
	// The diagnostic therefore runs AFTER those stores destroy owned objects,
	// but BEFORE core cache/fallback destruction or sg.shutdown.
	ctx.register_device_cleanup(fn [trace] (mut c render.RenderContext) {
		assert c.device.ready
		gpu_mesh := trace.mesh or { panic('native mesh was never prepared') }
		gpu_image := trace.image or { panic('native image was never prepared') }
		assert !gpu_mesh.vertex_buffer.is_valid(), 'asset buffer must be destroyed before sg shutdown'
		if buffer := gpu_mesh.index_buffer {
			assert !buffer.is_valid()
		}
		assert !gpu_image.texture.is_valid(), 'asset texture must be destroyed before sg shutdown'
		assert !gpu_image.sampler.is_valid(), 'owned custom sampler must be destroyed before sg shutdown'
		fallback := c.fallback or { panic('core fallback disappeared before diagnostic edge') }
		assert fallback.d2.is_valid() && fallback.sampler.is_valid()
		shared := trace.shared_sampler or { panic('shared sampler missing') }
		assert shared.is_valid(), 'borrowed sampler must remain alive until core cleanup'
		assert render.render_assets[render.GpuMesh]().len() == 0
		assert render.render_assets[render.GpuImage]().len() == 0
		mut observed := unsafe { trace }
		observed.destroyed_epochs++
	})
	a.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	mut world := a.world_mut()
	mut meshes := asset.Assets[mesh.Mesh]{ store: world.resource[asset.Assets[mesh.Mesh]]().store }
	mut images := asset.Assets[image.Image]{ store: world.resource[asset.Assets[image.Image]]().store }
	mut materials := asset.Assets[pbr.StandardMaterial]{ store: world.resource[asset.Assets[pbr.StandardMaterial]]().store }
	quad := meshes.add(mesh.rectangle(shape.Rectangle{ half_size: math.Vec2{1.2, 0.9} }))
	mut pixels := image.Image.new_fill(2, 2, [u8(32), 128, 64, 255], .rgba8_unorm)
	pixels.sampler = image.ImageSampler{ is_default: false }
	handle := images.add(pixels)
	material := materials.add(pbr.StandardMaterial{
		base_color_texture: pbr.MaterialTexture{ handle: handle }
		unlit:              true
	})
	add_quad(mut world, quad, material, 0, 0)!
	primary_id := world.register_component[window.PrimaryWindow]()
	owner := world.entities_with_id(primary_id)[0]
	cam := add_camera(mut world, camera.render_target_window(owner), 0)!
	world.insert_resource(ReopenProbe{
		trace:           trace
		mesh_handle:     quad
		image_handle:    handle
		material_handle: material
		camera_entity:   cam
		original_window: owner
	})
	a.add_systems(app.update, ecs.system(ReopenSteps{}))
	if a.run().is_error() {
		return error('native reopen runner exited with error')
	}
	assert world.resource[ReopenProbe]().checkpoints == 3
	assert trace.destroyed_epochs == 2, 'owner removal and final native runner teardown must both clean assets'
	for stage in ['before', 'after'] {
		captured := read_capture('reopen', stage)!
		check_patch(&captured, 0.5, 0.5, math.Vec3{f32(32) / 255, f32(128) / 255, f32(64) / 255})
		check_patch(&captured, 0.05, 0.05, math.Vec3{})
	}
	println('WINDOW_REOPEN_PASS: same App, pre-sg destruction, native owner replacement, re-prepared assets and two fresh captures')
}

struct ReopenSteps {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
	probe    ecs.ResMut[ReopenProbe]
}

fn (mut steps ReopenSteps) run() ! {
	frame := steps.frames.get().count
	mut probe := steps.probe.get_mut()
	mut ctx := render.context()
	if frame in [8, 22] {
		assert_native()
		assert ctx.views.len == 1 && ctx.views[0].entity == probe.camera_entity
		expected_owner := if frame == 8 { probe.original_window } else { probe.reopened_window }
		assert ctx.device.window_entity == expected_owner
		assert_live_material(probe.material_handle, render.asset_key(probe.image_handle.id))
		gpu_mesh := render.render_assets[render.GpuMesh]().get(probe.mesh_handle.id) or {
			panic('mesh not prepared on native device')
		}
		gpu_image := render.render_assets[render.GpuImage]().get(probe.image_handle.id) or {
			panic('image not prepared on native device')
		}
		assert gpu_mesh.vertex_buffer.is_valid()
		if buffer := gpu_mesh.index_buffer {
			assert buffer.is_valid()
		}
		assert gpu_image.texture.is_valid() && gpu_image.sampler.is_valid()
		assert gpu_image.owns_texture && gpu_image.owns_sampler
		// Snapshot THIS epoch's resources only. Numeric handles can recycle
		// after setup; old handles are never compared against the new device.
		mut observed := unsafe { probe.trace }
		observed.mesh = gpu_mesh
		observed.image = gpu_image
		observed.shared_sampler = ctx.default_sampler()!
		assert probe.trace.destroyed_epochs == if frame == 8 { 0 } else { 1 }
		stage := if frame == 8 { 'before' } else { 'after' }
		steps.commands.spawn(render.Screenshot{ path: capture_path('reopen', stage) })
		probe.checkpoints++
	}
	if frame == 10 {
		steps.commands.entity(probe.original_window).despawn()
	}
	if frame == 12 {
		assert !ctx.device.ready && ctx.windows.len == 0
		assert ctx.fallback == none
		assert render.render_assets[render.GpuMesh]().len() == 0
		assert render.render_assets[render.GpuImage]().len() == 0
		assert probe.trace.destroyed_epochs == 1
		probe.checkpoints++
	}
	if frame == 14 {
		new_window := steps.commands.spawn(probe_window('Canonical device reopen: replacement owner'))
		new_window.insert(window.PrimaryWindow{})
		probe.reopened_window = new_window.id()
		assert probe.reopened_window != probe.original_window
		steps.commands.entity(probe.camera_entity).insert(camera.render_target_window(probe.reopened_window))
	}
	if frame >= 28 {
		steps.exit.write(app.AppExit.success())
	}
}
