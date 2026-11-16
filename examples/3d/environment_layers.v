// environment_layers: a skybox and metallic receivers lit by an environment map
// at low and high roughness; checks the skybox face centres. An optional
// argument copies the capture there.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.environment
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

const capture_path = 'build/environment-layers.png'
const hdr_radiance = f32(4)
// low_mip_roughness puts the receiver's LOD (pr * max_mip, max_mip = 1) between
// the two authored mips at an exact multiple of 1/64 (and 1/256): Apple GPUs
// truncate the trilinear LOD fraction to 1/64 (0.089 sampled as 5/64), so an
// off-grid LOD would not match the exact CPU oracle. It stays above the 0.089
// roughness clamp.
const low_mip_roughness = f32(0.125)

fn main() {
	run_probe() or {
		eprintln(err)
		exit(1)
	}
}

fn face_directions() []math.Vec3 {
	return [math.Vec3{1, 0, 0}, math.Vec3{-1, 0, 0}, math.Vec3{0, 1, 0}, math.Vec3{0, -1, 0},
		math.Vec3{0, 0, 1}, math.Vec3{0, 0, -1}]
}

fn face_colors() []math.Vec3 {
	return [math.Vec3{hdr_radiance, 0, 0}, math.Vec3{0, hdr_radiance, 0},
		math.Vec3{0, 0, hdr_radiance}, math.Vec3{hdr_radiance, hdr_radiance, 0},
		math.Vec3{0, hdr_radiance, hdr_radiance}, math.Vec3{hdr_radiance, 0, hdr_radiance}]
}

fn cube_level(size int, colors []math.Vec3) environment.CubeLevel {
	assert colors.len == 6
	mut data := []f32{cap: size * size * 24}
	for c in colors {
		for _ in 0 .. size * size {
			data << [c.x, c.y, c.z, f32(1)]
		}
	}
	return environment.CubeLevel{ size: size, data: data }
}

fn face_map() environment.EnvironmentMap {
	return environment.EnvironmentMap{
		diffuse:  [cube_level(4, []math.Vec3{len: 6})]
		specular: [cube_level(4, face_colors())]
	}
}

fn authored_mip_map() environment.EnvironmentMap {
	// Every face is stable within each mip; only the authored LOD changes color.
	// Diffuse layers remain black, so a layer-offset bug cannot mimic specular.
	return environment.EnvironmentMap{
		diffuse:  [cube_level(2, []math.Vec3{len: 6}), cube_level(1, []math.Vec3{len: 6})]
		specular: [
			cube_level(2, []math.Vec3{len: 6, init: math.Vec3{hdr_radiance, 0, 0}}),
			cube_level(1, []math.Vec3{len: 6, init: math.Vec3{0, 0, hdr_radiance}}),
		]
	}
}

fn run_probe() ! {
	os.mkdir_all('build')!
	os.rm(capture_path) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'ENV layers: +X -X +Y -Y / +Z -Z low-mip high-mip'
				resolution:   window.WindowResolution.new(768, 384)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	mut w := a.world_mut()
	w.insert_resource(light.GlobalAmbientLight{ brightness: 0 })
	mut maps := asset.Assets[environment.EnvironmentMap]{ store: w.resource[asset.Assets[environment.EnvironmentMap]]().store }
	mut meshes := asset.Assets[mesh.Mesh]{ store: w.resource[asset.Assets[mesh.Mesh]]().store }
	mut materials := asset.Assets[pbr.StandardMaterial]{ store: w.resource[asset.Assets[pbr.StandardMaterial]]().store }
	faces := face_map()
	mips := authored_mip_map()
	faces.validate()!
	mips.validate()!
	face_handle := maps.add(faces)
	mip_handle := maps.add(mips)
	cube := meshes.add(mesh.cuboid(shape.Cuboid{}))
	for index in 0 .. 8 {
		cam := w.spawn(camera.Camera3d{})
		w.insert(cam, camera.Camera{
			order:       index
			clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0))
			viewport:    camera.Viewport{
				physical_position: math.UVec2{u32(index % 4) * 192, u32(index / 4) * 192}
				physical_size:     math.UVec2{192, 192}
			}
		})!
		w.insert(cam, camera.Exposure{ ev100: 2 })!
		w.insert(cam, render.Hdr{})!
		w.insert(cam, render.Tonemapping.none)!
		w.insert(cam, render.DebandDither.disabled)!
		w.insert(cam, render.Msaa.off)!
		if index < 6 {
			direction := face_directions()[index]
			// Avoid a parallel look/up basis at the +Y and -Y cube faces.
			up := if index in [2, 3] { math.vec3_z } else { math.vec3_y }
			w.insert(cam, transform.Transform{}.looking_to(direction, up))!
			w.insert(cam, camera.RenderLayers.layer(1))!
			w.insert(cam, environment.Skybox{ image: face_handle })!
			assert environment.cube_address(direction)! == math.Vec3{0.5, 0.5, f32(index)}
		} else {
			w.insert(cam, transform.from_xyz(0, 0, 5))!
			w.insert(cam, camera.Projection.from_orthographic(camera.OrthographicProjection{
				near:         0.1
				far:          20
				scaling_mode: camera.ScalingMode{ kind: .fixed, a: 3, b: 3 }
			}))!
			w.insert(cam, camera.RenderLayers.layer(index))!
			w.insert(cam, environment.EnvironmentMapLight{ environment_map: mip_handle })!
			e := w.spawn(mesh.Mesh3d{ handle: cube })
			w.insert(e, camera.RenderLayers.layer(index))!
			w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{
				handle: materials.add(pbr.StandardMaterial{
					base_color:           color.linear_rgb(1, 1, 1)
					metallic:             1
					perceptual_roughness: if index == 6 { low_mip_roughness } else { f32(1) }
				})
			})!
		}
	}
	a.add_systems(app.update, ecs.system(ResizeProbe{}), ecs.system(CaptureProbe{}))
	if a.run().is_error() { return error('ENV layer probe: application exited with error') }
	bytes := os.read_bytes(capture_path) or { return error('ENV layer probe: no fresh native screenshot: ${err}') }
	captured := image.decode(bytes, .png, false)!
	verify_capture(&captured)!
	if os.args.len > 1 { os.write_bytes(os.args[1], bytes)! }
	println('ENVIRONMENT_LAYERS_PASS: six HDR specular face centers and two nonconstant authored-mip receivers')
}

struct ResizeProbe {
mut:
	world ecs.WorldAccess
}

fn (mut s ResizeProbe) run() ! {
	mut w := s.world.get_mut()
	windows := w.register_component[window.PrimaryWindow]()
	cameras := w.register_component[camera.Camera]()
	for e in w.entities_with_id(windows) {
		win := w.get[window.Window](e) or { continue }
		width, height := win.physical_width() / 4, win.physical_height() / 2
		for entity in w.entities_with_id(cameras) {
			mut cam := *(w.get[camera.Camera](entity) or { continue })
			cam.viewport = camera.Viewport{
				physical_position: math.UVec2{u32(cam.order % 4) * width, u32(cam.order / 4) * height}
				physical_size:     math.UVec2{width, height}
			}
			w.insert(entity, cam)!
		}
	}
}

struct CaptureProbe {
mut:
	frame    ecs.Res[app.FrameCount]
	commands ecs.Commands
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s CaptureProbe) run() ! {
	if s.frame.get().count == 10 {
		ctx := render.context()
		assert ctx.views.len == 8
		for view in ctx.views {
			assert view.format.hdr && view.tonemapping == .none && !view.deband
			assert view.exposure == camera.Exposure{ ev100: 2 }.exposure()
			if view.order >= 6 {
				state := pbr.mesh_material_state()
				phase := render.render_phases().binned_phase(state.opaque_id)
					.get(render.ViewKey(view.entity.to_bits())) or { panic('ENV mip receiver phase missing') }
				assert phase.entity_count() == 1, 'each mip viewport needs its real metallic receiver'
			}
		}
		s.commands.spawn(render.Screenshot{ path: capture_path })
	}
	if s.frame.get().count >= 16 { s.exit.write(app.AppExit.success()) }
}

fn verify_capture(captured &image.Image) ! {
	if captured.width < 768 || captured.height < 384 || captured.width != captured.height * 2
		|| captured.width % 4 != 0 || captured.height % 2 != 0 {
		return error('ENV layer probe: expected 4x2 square backing-pixel viewports')
	}
	exposure := camera.Exposure{ ev100: 2 }.exposure()
	for face, radiance in face_colors() {
		verify_patch(captured, face, radiance.mul_scalar(exposure), 'specular face ${face}')!
	}
	// White metal: F0=1, spec_occ=1, diffuse irradiance=0. Therefore the
	// archived single-scatter weight is exactly sa.x+sa.y; no ambient/direct/MS.
	// Two authored mips imply textureLod = pr*1, with linear mip filtering.
	for cell in [6, 7] {
		pr := if cell == 6 { low_mip_roughness } else { f32(1) }
		sa := pbr.lighting_f_ab(pr, 1)
		radiance := math.Vec3{hdr_radiance * (1 - pr), 0, hdr_radiance * pr}
		verify_patch(captured, cell, radiance.mul_scalar((sa.x + sa.y) * exposure),
			'authored mip roughness ${pr}')!
	}
	// Strong independent ordering check, in addition to the numerical RGB oracle.
	low := center_pixel(captured, 6)
	high := center_pixel(captured, 7)
	if int(low[0]) <= int(low[2]) + 80 || high[0] > 2 || high[2] < 100 {
		return error('ENV layer probe: red mip0 / blue last-mip ordering missing: low=${low} high=${high}')
	}
}

fn center_pixel(img &image.Image, cell int) [4]u8 {
	width, height := img.width / 4, img.height / 2
	return img.pixel_rgba8(u32(cell % 4) * width + width / 2, u32(cell / 4) * height + height / 2)
}

fn verify_patch(img &image.Image, cell int, expected math.Vec3, label string) ! {
	if !expected.is_finite() { return error('${label}: nonfinite CPU color oracle') }
	linear := [expected.x, expected.y, expected.z]
	mut codes := []f64{}
	for value in linear {
		if value < 0 || value >= 1 {
			return error('${label}: clipped/nonphysical oracle ${expected}')
		}
		codes << if value <= 0.0031308 {
			f64(12.92 * value * 255)
		} else {
			(1.055 * stdmath.pow(value, 1.0 / 2.4) - 0.055) * 255
		}
	}
	width, height := img.width / 4, img.height / 2
	x := int(u32(cell % 4) * width + width / 2)
	y := int(u32(cell / 4) * height + height / 2)
	for dy in -2 .. 3 {
		for dx in -2 .. 3 {
			pixel := img.pixel_rgba8(u32(x + dx), u32(y + dy))
			if pixel[3] != 255 { return error('${label}: opaque output required, got ${pixel}') }
			for channel in 0 .. 3 {
				if stdmath.abs(f64(pixel[channel]) - codes[channel]) > 3 {
					return error('${label} RGB${channel}: GPU ${pixel[channel]}, expected ${codes[channel]:.3f} +/-3 codes')
				}
			}
		}
	}
}
