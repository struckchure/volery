module render_workflow

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape

struct RttProbe {
mut:
	image_handle     asset.Handle[image.Image]
	display_material asset.Handle[pbr.StandardMaterial]
	top_material     asset.Handle[pbr.StandardMaterial]
	bottom_material  asset.Handle[pbr.StandardMaterial]
	image_camera     ecs.Entity
	key              string
	target_id        u32
	checkpoints      int
}

// run_render_to_texture probes native image-camera sampling, same-id resizing,
// retained output after camera removal, and safe draw skipping after removal.
pub fn run_render_to_texture() ! {
	fresh_outputs('rtt', ['initial', 'resized', 'retained', 'removed'])!
	mut a := base_app('Canonical RTT: red top / blue bottom')
	a.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	mut world := a.world_mut()
	mut meshes := asset.Assets[mesh.Mesh]{ store: world.resource[asset.Assets[mesh.Mesh]]().store }
	mut materials := asset.Assets[pbr.StandardMaterial]{ store: world.resource[asset.Assets[pbr.StandardMaterial]]().store }
	mut images := asset.Assets[image.Image]{ store: world.resource[asset.Assets[image.Image]]().store }
	handle := images.add(image.Image.new(128, 96, .rgba8_unorm))
	top := materials.add(pbr.StandardMaterial{ base_color: color.linear_rgb(0.25, 0.02, 0.04), unlit: true })
	bottom := materials.add(pbr.StandardMaterial{ base_color: color.linear_rgb(0.02, 0.04, 0.5), unlit: true })
	bars := meshes.add(mesh.rectangle(shape.Rectangle{ half_size: math.Vec2{2, 0.75} }))
	add_quad(mut world, bars, top, 1, 0.75)!
	add_quad(mut world, bars, bottom, 1, -0.75)!
	image_camera := add_camera(mut world, camera.render_target_image(handle), 1)!
	display := materials.add(pbr.StandardMaterial{
		base_color_texture: pbr.MaterialTexture{ handle: handle }
		unlit:              true
	})
	quad := meshes.add(mesh.rectangle(shape.Rectangle{ half_size: math.Vec2{1.6, 1.2} }))
	add_quad(mut world, quad, display, 2, 0)!
	add_camera(mut world, camera.RenderTarget{}, 2)!
	world.insert_resource(RttProbe{
		image_handle:     handle
		display_material: display
		top_material:     top
		bottom_material:  bottom
		image_camera:     image_camera
		key:              render.asset_key(handle.id)
	})
	a.add_systems(app.update, ecs.system(RttSteps{}))
	if a.run().is_error() {
		return error('native RTT runner exited with error')
	}
	assert world.resource[RttProbe]().checkpoints == 4
	initial := read_capture('rtt', 'initial')!
	check_patch(&initial, 0.5, 0.3, math.Vec3{0.25, 0.02, 0.04})
	check_patch(&initial, 0.5, 0.7, math.Vec3{0.02, 0.04, 0.5})
	for stage in ['resized', 'retained'] {
		captured := read_capture('rtt', stage)!
		check_patch(&captured, 0.5, 0.3, math.Vec3{0.5, 0.02, 0.04})
		check_patch(&captured, 0.5, 0.7, math.Vec3{0.02, 0.04, 0.25})
	}
	removed := read_capture('rtt', 'removed')!
	check_patch(&removed, 0.5, 0.3, math.Vec3{})
	check_patch(&removed, 0.5, 0.7, math.Vec3{})
	println('RENDER_TO_TEXTURE_PASS: native orientation/linear transfer, same-id resize, retained image, removed-image draw skip')
}

struct RttSteps {
mut:
	commands  ecs.Commands
	frames    ecs.Res[app.FrameCount]
	exit      ecs.MessageWriter[app.AppExit]
	probe     ecs.ResMut[RttProbe]
	images    ecs.ResMut[asset.Assets[image.Image]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut steps RttSteps) run() ! {
	frame := steps.frames.get().count
	mut probe := steps.probe.get_mut()
	if frame in [8, 16, 24, 32] {
		assert_native()
		assert render.asset_key(probe.image_handle.id) == probe.key
		assert_live_material(probe.display_material, probe.key)
		mut ctx := render.context()
		if frame == 32 {
			assert probe.key !in ctx.image_targets
			assert !render.render_assets[render.GpuImage]().contains(probe.image_handle.id)
			// The material and quad remain present; the black capture proves
			// a missing live key skips drawing rather than binding stale/fallback.
		} else {
			target := ctx.image_targets[probe.key] or { panic('missing live image target') }
			gpu := render.render_assets[render.GpuImage]().get(probe.image_handle.id) or {
				panic('missing prepared image')
			}
			assert target.is_valid() && gpu.texture.is_valid()
			assert gpu.texture.image.id == target.image.id
			assert !gpu.owns_texture
			size := if frame == 8 { 128 } else { 192 }
			assert target.descriptor.width == size && target.descriptor.height == size * 3 / 4
			assert gpu.width == size && gpu.height == size * 3 / 4
			if frame == 8 {
				probe.target_id = target.image.id
			} else if frame == 16 {
				assert target.image.id != probe.target_id, 'resize must replace the attachment on the same device'
				probe.target_id = target.image.id
			} else {
				assert target.image.id == probe.target_id
				assert ctx.views.all(it.entity != probe.image_camera)
			}
		}
		stage := match frame {
			8 { 'initial' }
			16 { 'resized' }
			24 { 'retained' }
			else { 'removed' }
		}
		steps.commands.spawn(render.Screenshot{ path: capture_path('rtt', stage) })
		probe.checkpoints++
	}
	if frame == 10 {
		// Reuse the SAME AssetId; do not replace camera/material handles.
		steps.images.get_mut().insert(probe.image_handle.id, image.Image.new(192, 144, .rgba8_unorm))
		steps.materials.get_mut().insert(probe.top_material.id, pbr.StandardMaterial{
			base_color: color.linear_rgb(0.5, 0.02, 0.04)
			unlit:      true
		})
		steps.materials.get_mut().insert(probe.bottom_material.id, pbr.StandardMaterial{
			base_color: color.linear_rgb(0.02, 0.04, 0.25)
			unlit:      true
		})
	}
	if frame == 18 {
		steps.commands.entity(probe.image_camera).despawn()
	}
	if frame == 26 {
		steps.images.get_mut().remove(probe.image_handle.id) or { panic('image already removed') }
	}
	if frame >= 36 {
		steps.exit.write(app.AppExit.success())
	}
}
