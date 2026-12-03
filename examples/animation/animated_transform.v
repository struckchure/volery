// animated_transform: a planet moving along a square path, a satellite
// orbiting it, spinning and pulsing in size, all driven by one animation
// clip on three named targets (Bevy's animation/animated_transform).
// Bevy builds the curves with `UnevenSampleAutoCurve`; this port uses the
// built-in keyframe curves, which sample the same (linear, slerp for
// rotations).
import math as stdmath
import volery
import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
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

fn main() {
	mut a := app.App.new()
	add_plugins(mut a, 'animated_transform')
	a.insert_resource(light.GlobalAmbientLight{
		color:      color.color_white
		brightness: 150
	})
	a.add_systems(app.startup, ecs.system(Setup{}))
	a.run()
}

// add_plugins adds Bevy's `DefaultPlugins` as far as Volery has them:
// the headless group, then the window, rendering and animation plugins.
fn add_plugins(mut a app.App, title string) {
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      title
				resolution: window.WindowResolution.new(1280, 720)
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.add_plugins(animation.AnimationPlugin{})
}

struct Setup {
mut:
	commands   ecs.Commands
	meshes     ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials  ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	animations ecs.ResMut[asset.Assets[animation.AnimationClip]]
	graphs     ecs.ResMut[asset.Assets[animation.AnimationGraph]]
}

fn quarter_turns() []math.Quat {
	q := f32(stdmath.pi / 2)
	return [math.quat_identity, math.quat_from_axis_angle(math.vec3_y, q),
		math.quat_from_axis_angle(math.vec3_y, q * 2), math.quat_from_axis_angle(math.vec3_y, q * 3),
		math.quat_identity]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2.0, 2.5, 5.0).looking_at(math.Vec3{}, math.vec3_y))
	s.commands.spawn(light.PointLight{ intensity: 500_000.0 })
		.insert(transform.from_xyz(0.0, 2.5, 0.0))

	planet := ecs.Name.new('planet')
	orbit_controller := ecs.Name.new('orbit_controller')
	satellite := ecs.Name.new('satellite')

	translation := animation.animated_field[transform.Transform, math.Vec3]('translation')
	rotation := animation.animated_field[transform.Transform, math.Quat]('rotation')
	scale := animation.animated_field[transform.Transform, math.Vec3]('scale')
	five := [f32(0), 1, 2, 3, 4]

	mut clip := animation.AnimationClip{}
	planet_id := animation.target_id_from_ecs_names([planet])
	clip.add_curve_to_target(planet_id, animation.animatable_curve(translation, animation.keyframe_curve[math.Vec3](five,
		[math.vec3(1, 0, 1), math.vec3(-1, 0, 1), math.vec3(-1, 0, -1), math.vec3(1, 0, -1),
			math.vec3(1, 0, 1)])!))
	orbit_id := animation.target_id_from_ecs_names([planet, orbit_controller])
	clip.add_curve_to_target(orbit_id, animation.animatable_curve(rotation, animation.keyframe_curve[math.Quat](five,
		quarter_turns())!))
	satellite_id := animation.target_id_from_ecs_names([planet, orbit_controller, satellite])
	mut pulse := []math.Vec3{}
	for i in 0 .. 9 {
		pulse << math.vec3_splat(if i % 2 == 0 { f32(0.8) } else { f32(1.2) })
	}
	clip.add_curve_to_target(satellite_id, animation.animatable_curve(scale, animation.keyframe_curve[math.Vec3]([
		f32(0),
		0.5,
		1,
		1.5,
		2,
		2.5,
		3,
		3.5,
		4,
	], pulse)!))
	clip.add_curve_to_target(satellite_id, animation.animatable_curve(rotation, animation.keyframe_curve[math.Quat](five,
		quarter_turns())!))

	graph, index := animation.animation_graph_from_clip(s.animations.get_mut().add(clip))
	mut player := animation.AnimationPlayer{}
	player.play(index).repeat()

	planet_entity := s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(shape.Sphere{},
		mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.8, 0.7, 0.6)
		})})
		.insert(transform.Transform{})
		.insert(planet)
		.insert(animation.AnimationGraphHandle{s.graphs.get_mut().add(graph)})
		.insert(player)
		.id()
	s.commands.entity(planet_entity)
		.insert(planet_id)
		.insert(animation.AnimatedBy{planet_entity})
	orbit := s.commands.spawn(transform.Transform{})
		.insert(camera.Visibility.inherited)
		.insert(orbit_controller)
		.insert(orbit_id)
		.insert(animation.AnimatedBy{planet_entity})
		.insert(ecs.ChildOf{planet_entity})
		.id()
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.vec3_splat(0.25)
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.9, 0.3)
		})})
		.insert(transform.from_xyz(1.5, 0.0, 0.0))
		.insert(satellite_id)
		.insert(animation.AnimatedBy{planet_entity})
		.insert(satellite)
		.insert(ecs.ChildOf{orbit})
}
