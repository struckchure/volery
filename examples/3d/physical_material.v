// physical_material: one cuboid face shaded by `StandardMaterial`, compared
// pixel by pixel with a CPU BRDF. VOLERY_PHYSICAL_CASE picks the case; run one
// per process.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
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

const physical_capture = 'build/physical-material.png'

fn physical_case() string {
	name := os.getenv('VOLERY_PHYSICAL_CASE')
	return if name == '' { 'directional' } else { name }
}

fn probe_material() pbr.StandardMaterial {
	name := physical_case()
	return pbr.StandardMaterial{
		base_color:           color.linear_rgb(0.3, 0.5, 0.7)
		metallic:             0.25
		perceptual_roughness: 0.6
		unlit:                name == 'unlit'
		emissive:             if name in ['emissive0', 'emissive1'] {
			color.LinearRgba{
				red:   0.1
				green: 0.2
				blue:  0.3
				alpha: if name == 'emissive0' { f32(0) } else { f32(1) }
			}
		} else {
			color.linear_rgba_black
		}
	}
}

fn main() {
	assert physical_case() in ['directional', 'point', 'spot', 'ambient', 'empty', 'index255',
		'emissive0', 'emissive1', 'unlit']
	os.mkdir_all('build') or { panic(err) }
	os.rm(physical_capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'I4 physical constant material'
				resolution:   window.WindowResolution.new(320, 240)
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
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.add_systems(app.startup, ecs.system(SetupPhysical{}))
		.add_systems(app.update, ecs.system(CapturePhysical{}))
	a.insert_resource(light.GlobalAmbientLight{
		brightness: if physical_case() == 'ambient' { f32(2) } else { f32(0) }
	})
	a.run()
	ctx := render.context()
	assert ctx.views.len == 1
	view := ctx.views[0]
	mut world := a.world_mut()
	projection := world.get[camera.Projection](view.entity) or { panic('missing camera projection') }
	data := pbr.extract_physical_lighting(mut world, view.entity, *projection, view.world_from_view) or { panic(err) }
	if physical_case() == 'index255' {
		assert data.lights.len == 256 && data.lights[255].kind == .point
	}
	bytes := os.read_bytes(physical_capture) or { panic('missing physical capture: ${err}') }
	img := image.decode(bytes, .png, false) or { panic(err) }
	m := probe_material()
	base := m.base_color.to_linear()
	for dy in -2 .. 3 {
		for dx in -2 .. 3 {
			x, y := int(img.width) / 2 + dx, int(img.height) / 2 + dy
			// Fixed4x3 orthographic volume, unit cuboid front at worldZ=.5.
			// The lights are on-axis, so top/bottom image origin is symmetric.
			position := math.Vec3{4 * ((f32(x) + 0.5) / f32(img.width) - 0.5), 3 * ((f32(y) + 0.5) / f32(img.height) - 0.5), 0.5}
			n := math.Vec3{0, 0, 1}
			mut expected := math.Vec3{base.red, base.green, base.blue}
			if !m.unlit {
				radiance := pbr.physical_lighting_reference(data, position, n, n,
					expected, m.metallic, m.perceptual_roughness, m.reflectance)
				expected = pbr.expose_physical_lighting(radiance,
					math.Vec4{m.emissive.red, m.emissive.green, m.emissive.blue, m.emissive.alpha},
					view.exposure)
			}
			srgb := color.linear_rgb(expected.x, expected.y, expected.z).to_srgba()
			rgb := [int(srgb.red * 255 + 0.5), int(srgb.green * 255 + 0.5), int(srgb.blue * 255 + 0.5)]
			offset := (y * int(img.width) + x) * 4
			for channel in 0 .. 3 {
				delta := int(img.data[offset + channel]) - rgb[channel]
				assert delta >= -4 && delta <= 4, '${physical_case()} RGB mismatch at ${x},${y}: channel${channel}'
			}
		}
	}
	println('PHYSICAL_MATERIAL_I4_PASS: ${physical_case()} CPU-reference patch')
}

struct SetupPhysical {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s SetupPhysical) run() ! {
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	material := s.materials.get_mut().add(probe_material())
	s.commands.spawn(mesh.Mesh3d{cube}).insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{material})
	cam := s.commands.spawn(camera.Camera3d{})
	cam.insert(transform.from_xyz(0, 0, 5))
	cam.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{
		scaling_mode: camera.ScalingMode{ kind: .fixed, a: 4, b: 3 }
	}))
	cam.insert(camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) })
	cam.insert(camera.Exposure{ ev100: 2 })
	cam.insert(render.Tonemapping.none)
	cam.insert(if os.getenv('VOLERY_PROBE_MSAA') == '4' {
		render.Msaa.sample4
	} else {
		render.Msaa.off
	})
	if os.getenv('VOLERY_PROBE_HDR') == '1' {
		cam.insert(render.Hdr{})
	}
	name := physical_case()
	if name == 'directional' {
		s.commands.spawn(light.DirectionalLight{ illuminance: 7 })
	} else if name in ['point', 'index255'] {
		if name == 'index255' {
			for _ in 0 .. 255 {
				s.commands.spawn(light.DirectionalLight{ illuminance: 0 })
			}
		}
		s.commands.spawn(light.PointLight{ intensity: f32(28 * stdmath.pi), range: 8 })
			.insert(transform.from_xyz(0, 0, 3))
	} else if name == 'spot' {
		s.commands.spawn(light.SpotLight{ intensity: f32(28 * stdmath.pi), range: 8 })
			.insert(transform.from_xyz(0, 0, 3))
	}
}

struct CapturePhysical {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s CapturePhysical) run() ! {
	frame := s.frames.get().count
	if frame == 8 {
		ctx := render.context()
		assert ctx.views.len == 1
		assert ctx.views[0].hdr && ctx.views[0].format.hdr
		state := pbr.mesh_material_state()
		key := render.ViewKey(ctx.views[0].entity.to_bits())
		opaque := render.render_phases().binned_phase(state.opaque_id).get(key) or { panic('missing opaque phase') }
		assert opaque.entity_count() == 1
		s.commands.spawn(render.Screenshot{ path: physical_capture })
	}
	if frame >= 14 {
		s.exit.write(app.AppExit.success())
	}
}
