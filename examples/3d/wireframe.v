// wireframe: 3D meshes drawn as wireframes. The captured images are for
// inspection; nothing is compared.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

struct FillMaterial {}

struct Probe {
mut:
	source ecs.Entity
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'Canonical 3D wireframe'
				resolution:   window.WindowResolution.new(640, 480)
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
		.add_plugins(pbr.MaterialPlugin[FillMaterial]{})
		.add_plugins(pbr.WireframePlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
		.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
		.run()
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[FillMaterial]]
	probe     ecs.ResMut[Probe]
	config    ecs.ResMut[pbr.WireframeConfig]
}

fn (mut s Setup) run() ! {
	s.config.get_mut().global = true
	mut cube := mesh.cuboid(shape.Cuboid{})
	cube.insert_attribute(mesh.attribute_color, mesh.float32x4([][4]f32{len: cube.count_vertices(), init: [
		f32(0.2),
		0.6,
		0.9,
		1,
	]!}))
	h := s.meshes.get_mut().add(cube)
	m := s.materials.get_mut().add(FillMaterial{})
	for i in 0 .. 2 {
		e := s.commands.spawn(mesh.Mesh3d{h})
			.insert(pbr.MeshMaterial3d[FillMaterial]{m})
			.insert(transform.Transform{ translation: math.Vec3{-0.8 + f32(i) * 1.6, 0, -4} })
		if i == 0 {
			e.insert(pbr.Wireframe{})
			e.insert(pbr.WireframeColor{ color: color.linear_rgb(1, 0.5, 0.1) })
			s.probe.get_mut().source = e.id()
		} else {
			e.insert(pbr.NoWireframe{})
		}
	}
	s.commands.spawn(camera.Camera3d{}).insert(render.Tonemapping.none)
}

struct Capture {
mut:
	world    ecs.WorldAccess
	commands ecs.Commands
	probe    ecs.Res[Probe]
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	frame := s.frames.get().count
	if frame == 8 {
		assert s.world.get().get[pbr.MeshMaterial3d[FillMaterial]](s.probe.get().source) != none
		assert s.probe.get().source.to_bits() !in pbr.mesh_material_state().instances
		s.commands.spawn(render.Screenshot{ path: 'build/wireframe-3d.png' })
	}
	if frame == 10 {
		mut world := s.world.get_mut()
		world.remove[pbr.Wireframe](s.probe.get().source)!
		mut config := world.resource_mut[pbr.WireframeConfig]()
		config.get_mut().global = false
	}
	if frame == 16 {
		assert s.probe.get().source.to_bits() in pbr.mesh_material_state().instances
		assert s.world.get().get[pbr.MeshMaterial3d[FillMaterial]](s.probe.get().source) != none
		s.commands.spawn(render.Screenshot{ path: 'build/wireframe-3d-restored.png' })
	}
	if frame >= 22 {
		s.exit.write(app.AppExit.success())
	}
}
