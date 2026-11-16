module pbr

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render

fn test_physical_store_is_current_context_scoped() {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(image.ImagePlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(PbrPlugin{})
	first := physical_lighting_state() or { panic('missing physical store') }
	assert first.context == voidptr(render.context())
	mut b := app.App.new()
	b.add_plugins(asset.AssetPlugin{})
	b.add_plugins(image.ImagePlugin{})
	b.add_plugins(mesh.MeshPlugin{})
	b.add_plugins(render.RenderPlugin{})
	assert physical_lighting_state() == none
	b.add_plugins(PbrPlugin{})
	second := physical_lighting_state() or { panic('missing second physical store') }
	assert voidptr(first) != voidptr(second)
	assert second.context == voidptr(render.context())
}

fn test_physical_snapshot_is_readonly_and_uses_registered_ids() ! {
	mut world := ecs.World.new()
	ids := register_physical_lighting_ids(mut world)
	world.insert_resource(light.GlobalAmbientLight{ brightness: 0 })
	view := world.spawn_empty()
	world.spawn(light.DirectionalLight{ illuminance: 2 })
	// Read-only pointer is intentionally the same interface as ExtractContext.
	main := world
	data := snapshot_physical_lighting(main, ids, view, camera.Projection{}, math.mat4_identity)!
	assert data.lights.len == 1
	assert data.lights[0].radiance == math.Vec3{2, 2, 2}
	assert data.ambient == math.Vec3{}
}

fn test_physical_bind_skips_unprepared_view_without_gpu_work() {
	mut a := app.App.new()
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(PhysicalLightingPlugin{})
	mut pass := render.TrackedRenderPass{}
	assert bind_physical_lighting(render.ViewKey(0), &PreparedMaterial{}, mut pass) == .skip
}

fn test_physical_store_releases_and_recreates_with_canonical_device() ! {
	mut a := app.App.new()
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(PhysicalLightingPlugin{})
	mut ctx := render.context()
	mut state := physical_lighting_state() or { panic('missing physical store') }
	for _ in 0 .. 2 {
		ctx.init_headless()!
		state.snapshots[1] = pack_physical_lighting(PhysicalLighting{})!
		state.prepare()!
		assert state.views.len == 1
		if _ := state.sampler {
		} else {
			assert false, 'prepared lighting requires a sampler'
		}
		ctx.shutdown()
		assert state.views.len == 0 && state.snapshots.len == 0
		if _ := state.sampler {
			assert false, 'shutdown must release the sampler'
		}
	}
}
