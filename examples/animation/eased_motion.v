// eased_motion: an orange cube moving back and forth with a cubic ease and
// turning with an elastic ease, each curve a `curve` adaptor chain driving
// a transform field (Bevy's animation/eased_motion). Such curves take
// D19's `CustomCurve` path through `animatable_curve_from`.
import math as stdmath
import volery
import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.curve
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
	add_plugins(mut a, 'eased_motion')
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
	commands         ecs.Commands
	meshes           ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials        ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	animation_graphs ecs.ResMut[asset.Assets[animation.AnimationGraph]]
	animation_clips  ecs.ResMut[asset.Assets[animation.AnimationClip]]
}

struct AnimationInfo {
	target_name ecs.Name
	target_id   animation.AnimationTargetId
	graph       asset.Handle[animation.AnimationGraph]
	node_index  animation.AnimationNodeIndex
}

fn create_animation(mut graphs asset.Assets[animation.AnimationGraph], mut clips asset.Assets[animation.AnimationClip]) !AnimationInfo {
	target_name := ecs.Name.new('Cube')
	target_id := animation.target_id_from_ecs_names([target_name])
	mut clip := animation.AnimationClip{}
	start := math.vec3(-6, 2, 0)
	end := math.vec3(6, 2, 0)
	eased := curve.easing_curve(start, end, curve.ease(.cubic_in_out))
	stretched := curve.reparametrize_linear[math.Vec3](eased, curve.interval(0, 3)!)!
	translation_curve := curve.ping_pong[math.Vec3](stretched)!
	turn := curve.easing_curve(math.quat_identity, math.quat_from_rotation_y(f32(stdmath.pi / 2)),
		curve.ease(.elastic_in_out))
	rotation_curve := curve.reparametrize_linear[math.Quat](turn, curve.interval(0, 4)!)!
	clip.add_curve_to_target(target_id, animation.animatable_curve_from[math.Vec3](animation.animated_field[transform.Transform, math.Vec3]('translation'),
		translation_curve))
	clip.add_curve_to_target(target_id, animation.animatable_curve_from[math.Quat](animation.animated_field[transform.Transform, math.Quat]('rotation'),
		rotation_curve))
	graph, node := animation.animation_graph_from_clip(clips.add(clip))
	return AnimationInfo{
		target_name: target_name
		target_id:   target_id
		graph:       graphs.add(graph)
		node_index:  node
	}
}

fn (mut s Setup) run() ! {
	info := create_animation(mut s.animation_graphs.get_mut(), mut s.animation_clips.get_mut())!
	mut player := animation.AnimationPlayer{}
	player.play(info.node_index).repeat()
	cube := s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.vec3_splat(1)
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(1.0, 0.647, 0.0) // css ORANGE
		})})
		.insert(transform.from_translation(math.vec3(-6, 2, 0)))
		.insert(info.target_name)
		.insert(player)
		.insert(animation.AnimationGraphHandle{info.graph})
		.id()
	s.commands.entity(cube)
		.insert(info.target_id)
		.insert(animation.AnimatedBy{cube})
	s.commands.spawn(light.PointLight{
		shadow_maps_enabled: true
		intensity:           10_000_000
		range:               100
	})
		.insert(transform.from_xyz(8, 16, 8))
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{25, 25}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.753, 0.753, 0.753) // css SILVER
		})})
		.insert(transform.Transform{})
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 6, 12).looking_at(math.vec3(0, 1.5, 0), math.vec3_y))
}
