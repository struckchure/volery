// Shared scene and bounded native acceptance for the two controller workflows.
// This is an example helper, not a renderer or a replacement plugin group.
module camera_demo

import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.camera_controller as controls
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

pub fn run(kind controls.ControllerKind) ! {
	if kind !in [.free, .pan_orbit] { return error('demo supports free or pan_orbit') }
	name := if kind == .free { 'free-camera' } else { 'pan-orbit-cad' }
	path := 'build/${name}.png'
	os.mkdir_all('build')!
	if !sdl.interactive() { os.rm(path) or {} }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{ primary_window: none })
		.add_plugins(input.InputPlugin{})
		.add_plugins(controls.CameraControllerPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	mut w := a.world_mut()
	w.insert_resource(light.GlobalAmbientLight{ brightness: 0.15 })
	win := w.spawn(window.Window{
		title:        if kind == .free {
			'Free camera: WASD E/Q, Shift, RMB/M grab, Esc release'
		} else {
			'Pan orbit CAD: RMB orbit, MMB pan, wheel zoom, numpad 1/3/7/5'
		}
		resolution:   window.WindowResolution.new(480, 320)
		present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
			.immediate
		} else {
			.auto_vsync
		}
	})
	w.insert(win, window.PrimaryWindow{})!
	cam := w.spawn(camera.Camera3d{})
	eye := math.Vec3{5, 4, 8}
	if kind == .free {
		w.insert(cam, transform.from_translation(eye).looking_at(math.Vec3{}, math.vec3_y))!
		w.insert(cam, controls.FreeCamera{
			yaw:   stdmath.atan2(f64(eye.x), f64(eye.z))
			pitch: -stdmath.atan2(f64(eye.y), stdmath.sqrt(f64(eye.x * eye.x + eye.z * eye.z)))
		})!
	} else {
		mut orbit := controls.PanOrbitCamera{}
		orbit.set_from_eye(math.DVec3{5, 4, 8}, math.DVec3{})!
		mut pose := transform.Transform{}
		orbit.apply_to_transform(mut pose)!
		w.insert(cam, pose)!
		w.insert(cam, orbit)!
	}
	w.insert(cam, camera.render_target_window(win))!
	w.insert(cam, camera.Camera{ clear_color: camera.clear_custom(color.srgb(0.025, 0.035, 0.06)) })!
	w.insert(cam, camera.Exposure{ ev100: 0 })!
	w.insert(cam, render.Hdr{})!
	w.insert(cam, render.Tonemapping.none)!
	w.insert(cam, render.DebandDither.disabled)!
	w.insert_resource(controls.ActiveCameraController{
		target: controls.ControllerTarget{ camera: cam, window: win, kind: kind }
	})
	add_scene(mut w)!
	a.add_systems(app.update, ecs.system(CaptureDemo{ path: path })
		.after(ecs.system_set[controls.CameraControllerSystems]()))
	if a.run().is_error() { return error('${name}: app exited with error') }
	if sdl.interactive() { return }
	ctx := render.context()
	if ctx.views.len != 1 || ctx.views[0].entity != cam {
		return error('${name}: expected the explicitly selected canonical view')
	}
	pose := w.get[transform.Transform](cam) or { return error('${name}: camera pose missing') }
	if ctx.views[0].world_position.distance(pose.translation) > 0.0001 {
		return error('${name}: rendered view did not adopt controlled camera pose')
	}
	projection := w.get[camera.Projection](cam) or { return error('${name}: projection missing') }
	global := w.get[transform.GlobalTransform](cam) or { return error('${name}: global transform missing') }
	frustum := projection.compute_frustum(global)
	if !frustum.contains_aabb_identity(&camera.Aabb{ half_extents: math.vec3a(0.5, 0.5, 0.5) }) {
		return error('${name}: camera frustum excludes the central cube')
	}
	bytes := os.read_bytes(path) or { return error('${name}: no fresh native capture: ${err}') }
	captured := image.decode(bytes, .png, false)!
	if captured.width < 480 || captured.height < 320 || captured.width * 2 != captured.height * 3 {
		return error('${name}: unexpected backing-pixel capture size')
	}
	mut colored := 0
	for y in 0 .. captured.height {
		for x in 0 .. captured.width {
			p := captured.pixel_rgba8(x, y)
			if p[3] != 255 { return error('${name}: opaque output expected') }
			if int(p[0]) + int(p[1]) + int(p[2]) > 100
				&& (int(p[0]) > int(p[1]) + 30 || int(p[1]) > int(p[2]) + 30 || int(p[2]) > int(p[0]) + 30) {
				colored++
			}
		}
	}
	if colored < captured.width * captured.height / 100 {
		return error('${name}: capture lacks the colored 3D scene')
	}
	if os.args.len > 1 { os.write_bytes(os.args[1], bytes)! }
	println('CAMERA_DEMO_PASS: ${name} pose/frustum and ${colored} colored native pixels')
}

fn add_scene(mut w ecs.World) ! {
	mut meshes := asset.Assets[mesh.Mesh]{ store: w.resource[asset.Assets[mesh.Mesh]]().store }
	mut materials := asset.Assets[pbr.StandardMaterial]{ store: w.resource[asset.Assets[pbr.StandardMaterial]]().store }
	cube := meshes.add(mesh.cuboid(shape.Cuboid{ half_size: math.Vec3{1, 1, 1} }))
	colors := [color.srgb(0.9, 0.08, 0.03), color.srgb(0.04, 0.75, 0.15), color.srgb(0.05, 0.2, 0.95)]
	for i, tint in colors {
		e := w.spawn(mesh.Mesh3d{ handle: cube })
		w.insert(e, transform.from_xyz(f32(i - 1) * 3, 0, 0))!
		w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{
			handle: materials.add(pbr.StandardMaterial{
				base_color:           tint
				perceptual_roughness: 0.7
			})
		})!
	}
	grid := materials.add(pbr.StandardMaterial{ base_color: color.srgb(0.25, 0.3, 0.35), unlit: true })
	for axis in 0 .. 2 {
		bar := meshes.add(mesh.cuboid(shape.Cuboid{
			half_size: if axis == 0 { math.Vec3{6, 0.01, 0.015} } else { math.Vec3{0.015, 0.01, 6} }
		}))
		for line in -6 .. 7 {
			e := w.spawn(mesh.Mesh3d{ handle: bar })
			w.insert(e, transform.from_xyz(if axis == 0 { f32(0) } else { f32(line) }, -1.05,
				if axis == 0 { f32(line) } else { f32(0) }))!
			w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{ handle: grid })!
		}
	}
	sun := w.spawn(light.DirectionalLight{ illuminance: 2 })
	w.insert(sun, transform.Transform{}.looking_to(math.Vec3{-1, -2, -3}, math.vec3_y))!
}

struct CaptureDemo {
	path string
mut:
	frame    ecs.Res[app.FrameCount]
	commands ecs.Commands
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s CaptureDemo) run() ! {
	if sdl.interactive() { return }
	if s.frame.get().count == 8 {
		ctx := render.context()
		assert ctx.views.len == 1
		st := pbr.mesh_material_state()
		phase := render.render_phases().binned_phase(st.opaque_id)
			.get(render.ViewKey(ctx.views[0].entity.to_bits())) or { panic('camera demo opaque phase absent') }
		assert phase.entity_count() >= 3, 'colored cubes must enter the canonical material phase'
		s.commands.spawn(render.Screenshot{ path: s.path })
	}
	if s.frame.get().count >= 14 { s.exit.write(app.AppExit.success()) }
}
