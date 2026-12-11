// mirror: a mirror made with a second camera (Bevy's 3d/mirror). The mirror
// camera renders the world reflected across the mirror plane into an image,
// with an oblique near plane on the mirror so nothing behind it shows, and
// with culling inverted because the reflection flips every triangle's
// winding. The mirror is a plane whose material (a StandardMaterial
// extension, assets/shaders/screen_space_texture_material.glsl) copies that
// image to the screen at each fragment's screen position.
// Differences from Bevy: Fox.glb is not in this repository, so the animated
// model is the generated fixture assets/fixtures/animation/skinned_strip.gltf
// (an orange two-joint strip playing its "Wave" clip), scaled up; Bevy's
// Feathers radio buttons that pick what a drag moves are keys here, and the
// help text is printed:
//   1  dragging moves the camera     2  dragging moves the model
// The mirror mesh is on render layer 1, which only the main camera draws:
// the mirror camera would otherwise draw it into the image it samples, and a
// pass cannot sample its own target here (Bevy relies on the oblique near
// plane and culling to drop it). The model's reflection shows its back,
// which faces away from the sun, so it is dark orange.
// Bounded run: it captures the scene, then drags the model to another place
// and captures, then drags the camera round and captures. Each time it
// checks that the mirror camera is the main camera reflected across the
// mirror, that the model shows where it stands, and that its reflection
// shows in the mirror where the reflected model projects.
import math as stdmath
import os
import volery
import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.assets.shaders.gen
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.gltf_scene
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
import volery.pkg.world_serialization

const win_w = 1280
const win_h = 720
// The coordinates that the camera looks at.
const camera_target = math.Vec3{-25, 20, 0}
// The camera stays this distance in meters from the camera target.
const camera_orbit_distance = f32(500)
// The speed at which the user can move the camera vertically, in radians
// per mouse input unit.
const camera_pitch_speed = f32(0.003)
// The speed at which the user can move the camera horizontally, in radians
// per mouse input unit.
const camera_yaw_speed = f32(0.004)
// Limiting pitch stops some unexpected rotation past 90° up or down.
const camera_pitch_limit = f32(stdmath.pi / 2 - 0.01)
// The angle that the mirror faces: it is rotated across the X axis by this
// many radians.
const mirror_rotation_angle = -f32(stdmath.pi / 2)
const mirror_position = math.Vec3{-25, 75, 0}
// The path to the animated model, and its scale (the strip is 1 by 2).
const model_path = 'fixtures/animation/skinned_strip.gltf'
const model_scale = f32(40)
const model_start = math.Vec3{-50, 0, -100}

// The bounded run: keys pressed on a frame (released on the next), the
// frames the left mouse button is held with the cursor and mouse motion,
// and the frames captured.
const presses = {
	45: input.KeyCode.digit2
	55: input.KeyCode.digit1
}
const fox_drag = [48, 50] // cursor at fox_cursor, left button down
const fox_cursor = math.Vec2{440, 480}
const camera_drag = [58, 68] // left button down, 5 units of x motion a frame
const capture_frames = [40, 52, 75]

fn capture_path(i int) string {
	return 'build/mirror_${i}.png'
}

// MirrorImage holds the image that contains the rendered mirror world.
struct MirrorImage {
mut:
	handle asset.Handle[image.Image]
}

// MirrorCamera marks the camera that renders the mirror world.
struct MirrorCamera {}

// Mirror marks the mirror mesh itself.
struct Mirror {}

// ModelRoot marks the animated model's root (Bevy queries `WorldAssetRoot`).
struct ModelRoot {}

// ScreenSpaceTextureExtension is the dummy material extension used for the
// mirror surface. Its shader samples the emissive texture at the screen
// space position of each fragment rather than at the UVs: the PBR shader is
// a mask that copies a portion of the emissive texture to the screen. It
// needs no data beyond the StandardMaterial's, but an extension needs at
// least one field, so it has an unused one.
@[volery.pbr.MaterialExtension(fragment: 'shaders/screen_space_texture_material.glsl')]
struct ScreenSpaceTextureExtension {
	dummy f32 @[material.Uniform: 100]
}

// DragAction is what dragging the mouse moves.
enum DragAction {
	move_camera
	move_fox
}

// AppStatus is the settings the user has chosen.
struct AppStatus {
mut:
	drag_action DragAction
}

// AnimationToPlay is the clip to start once the model is spawned.
struct AnimationToPlay {
	graph_handle asset.Handle[animation.AnimationGraph]
	index        animation.AnimationNodeIndex
}

// Shot is one capture: the two cameras and the model's place.
struct Shot {
	main   math.Mat4
	mirror math.Mat4
	model  math.Vec3
	// clip_from_world of the main camera, to project points for the check.
	clip_from_world math.Mat4
}

struct Probe {
mut:
	shots []Shot
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for i in 0 .. capture_frames.len {
		os.rm(capture_path(i)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'Volery Mirror Example'
				resolution: window.WindowResolution.new(win_w, win_h)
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
		.add_plugins(gltf_scene.GltfScenePlugin{})
	a.add_plugins(render.ShaderVariantsPlugin{
		table: gen.table()
	})
		.add_plugins(pbr.ExtendedMaterialPlugin[ScreenSpaceTextureExtension]{})
		.insert_resource(AppStatus{})
		.insert_resource(Probe{})
	if !sdl.interactive() {
		a.add_systems(app.first, ecs.system(BoundedInput{}))
		a.add_systems(app.pre_update, ecs.system(PressKeys{}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(HandleWindowResizeMessages{}))
		.add_systems(app.update, ecs.system(HandleDragActionKeys{}))
		.add_systems(app.update, ecs.system(MoveCameraOnMouseDown{}).after(ecs.system_set[HandleDragActionKeys]()))
		.add_systems(app.update, ecs.system(MoveFoxOnMouseDown{}).after(ecs.system_set[HandleDragActionKeys]()))
		.add_systems(app.update, ecs.system(UpdateMirrorCamera{}).after(ecs.system_set[MoveCameraOnMouseDown]()))
		.add_systems(app.update, ecs.system(PlayFoxAnimation{}))
		.add_systems(app.update, ecs.system(Capture{}).after(ecs.system_set[UpdateMirrorCamera]())
			.after(ecs.system_set[MoveFoxOnMouseDown]()))
	if a.run().is_error() {
		eprintln('mirror exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('mirror: ${err}')
		exit(1)
	}
	println('MIRROR_PASS: the mirror camera reflects the main camera; the model shows in the mirror as it moves and the camera orbits')
}

struct Win {
	win &window.Window
}

struct Setup {
mut:
	commands  ecs.Commands
	server    ecs.Res[asset.AssetServer]
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	mirrors   ecs.ResMut[asset.Assets[pbr.ExtendedMaterial[pbr.StandardMaterial, ScreenSpaceTextureExtension]]]
	images    ecs.ResMut[asset.Assets[image.Image]]
	graphs    ecs.ResMut[asset.Assets[animation.AnimationGraph]]
	windows   ecs.Query[Win]
}

// run spawns the scene and sets up the mirror render target.
fn (mut s Setup) run() ! {
	// Spawn the main camera.
	camera_projection := camera.PerspectiveProjection{}
	camera_transform := transform.from_translation(math.Vec3{-2, 1, -2}.normalize().mul_scalar(camera_orbit_distance)).looking_at(camera_target,
		math.vec3_y)
	s.commands.spawn(camera.Camera3d{})
		.insert(
		// The main camera also draws layer 1, the mirror's.
		camera.RenderLayers.from_layers([0, 1]))
		.insert(camera_transform)
		.insert(camera.Projection.from_perspective(camera_projection))

	// Spawn the light.
	s.commands.spawn(light.DirectionalLight{ illuminance: 5000 })
		.insert(transform.from_xyz(-85, 16, -200).looking_at(math.Vec3{-50, 0, 100}, math.vec3_y))

	// Spawn the objects reflected in the mirror: the circular ground plane
	// and the animated model.
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.circle(shape.circle(200), mesh.CircleMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial.from_color(color.Color(css.green)))})
		.insert(transform.from_rotation(math.quat_from_rotation_x(-f32(stdmath.pi / 2))).with_translation(math.Vec3{-25, 0, 0}))
	spawn_fox(mut s.commands, s.server.get(), mut s.graphs.get_mut())

	// Spawn the mirror and its camera. The image the mirror camera renders
	// to has the window's physical size.
	size := s.windows.single()!.win.resolution.physical_size()
	mirror_render_target_image := s.images.get_mut().add(create_mirror_texture_image(size))
	s.commands.insert_resource(MirrorImage{mirror_render_target_image})
	mirror_transform := transform.from_scale(math.Vec3{300, 1, 150}).with_rotation(math.quat_from_rotation_x(mirror_rotation_angle)).with_translation(mirror_position)
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{0.5, 0.5}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.ExtendedMaterial[pbr.StandardMaterial, ScreenSpaceTextureExtension]]{s.mirrors.get_mut().add(pbr.ExtendedMaterial[pbr.StandardMaterial, ScreenSpaceTextureExtension]{
			base:      pbr.StandardMaterial{
				base_color:           color.color_black
				emissive:             color.linear_rgba_white
				emissive_texture:     pbr.MaterialTexture{
					handle: mirror_render_target_image
				}
				perceptual_roughness: 0
				metallic:             1
			}
			extension: ScreenSpaceTextureExtension{
				dummy: 0
			}
		})})
		.insert(mirror_transform)
		.insert(Mirror{})
		.insert(
		// Hidden from the mirror camera, which renders the image it shows.
		camera.RenderLayers.layer(1))
	mirror_camera_transform, mirror_camera_projection := calculate_mirror_camera_transform_and_projection(camera_transform,
		camera_projection, mirror_transform)
	s.commands.spawn(camera.Camera3d{})
		.insert(camera.Camera{
			order:          -1
			// Reflecting the model across the mirror flips the winding of
			// all the polygons, so backface culling needs `invert_culling`.
			invert_culling: true
		})
		.insert(camera.render_target_image(mirror_render_target_image))
		.insert(mirror_camera_transform)
		.insert(camera.Projection.from_perspective(mirror_camera_projection))
		.insert(MirrorCamera{})

	// The help text (Bevy shows it at the top of the screen, with radio
	// buttons at the bottom).
	println(help_string(.move_camera))
	println('Keys: 1 drags the camera, 2 drags the model')
}

// spawn_fox spawns the animated model; `PlayFoxAnimation` starts its clip.
fn spawn_fox(mut commands ecs.Commands, server &asset.AssetServer, mut graphs asset.Assets[animation.AnimationGraph]) {
	// The parent loads the labels (a label-only request does not).
	server.load[gltf_scene.GltfSceneAsset](model_path)
	graph, index := animation.animation_graph_from_clip(server.load[animation.AnimationClip]('${model_path}#Animation0'))
	commands.spawn(world_serialization.WorldAssetRoot{server.load[world_serialization.WorldAsset]('${model_path}#Scene0')})
		.insert(transform.from_translation(model_start).with_scale(math.Vec3{model_scale, model_scale, model_scale}))
		.insert(AnimationToPlay{graphs.add(graph), index})
		.insert(ModelRoot{})
}

// create_mirror_texture_image is the image the mirror camera renders the
// reflected scene to.
fn create_mirror_texture_image(size math.UVec2) image.Image {
	return image.Image.new(size.x, size.y, .rgba8_unorm_srgb)
}

// calculate_mirror_camera_transform_and_projection returns the transform
// and projection of the mirror camera for the main camera's.
fn calculate_mirror_camera_transform_and_projection(main_camera_transform transform.Transform, main_camera_projection camera.PerspectiveProjection, mirror_transform transform.Transform) (transform.Transform, camera.PerspectiveProjection) {
	// The reflection matrix (a.k.a. Householder matrix) reflects the scene
	// across the mirror plane. It must be applied in matrix form and only
	// then turned into a `Transform`: it has a non-uniform scale, which
	// composing transforms cannot always handle.
	mirror_camera_transform := transform.from_matrix(math.mat4_from_mat3a(math.reflection_matrix(math.vec3_neg_z)) * main_camera_transform.to_matrix())

	// The distance from the camera to the mirror plane: the distance to the
	// near clip plane of the mirror world.
	distance_from_camera_to_mirror := shape.infinite_plane3d(mirror_transform.rotation.mul_vec3(math.vec3_y)).signed_distance(math.isometry3d_identity,
		mirror_transform.translation - main_camera_transform.translation)

	// The normal of the mirror plane in view space.
	view_from_world := main_camera_transform.compute_affine().matrix3.inverse()
	mirror_projection_plane_normal := view_from_world.mul_vec3(mirror_transform.rotation.mul_vec3(math.vec3_neg_y)).normalize()

	// The projection matches the main camera's, with the near plane on the
	// mirror.
	return mirror_camera_transform, camera.PerspectiveProjection{
		...main_camera_projection
		near_clip_plane: math.vec4(mirror_projection_plane_normal.x, mirror_projection_plane_normal.y,
			mirror_projection_plane_normal.z, distance_from_camera_to_mirror)
	}
}

struct MirrorTargetItem {
	is_mirror_camera ecs.With[MirrorCamera]
mut:
	target &camera.RenderTarget
}

struct MirrorMaterialItem {
	is_mirror ecs.With[Mirror]
	material  &pbr.MeshMaterial3d[pbr.ExtendedMaterial[pbr.StandardMaterial, ScreenSpaceTextureExtension]]
}

// HandleWindowResizeMessages reallocates the mirror image when the window
// is resized: it has the window's physical size, so it is replaced and
// reattached to the mirror camera and material.
struct HandleWindowResizeMessages {
mut:
	resize_messages ecs.MessageReader[window.WindowResized]
	windows         ecs.Query[Win]
	mirror_cameras  ecs.Query[MirrorTargetItem]
	mirror_meshes   ecs.Query[MirrorMaterialItem]
	images          ecs.ResMut[asset.Assets[image.Image]]
	mirror_image    ecs.ResMut[MirrorImage]
	materials       ecs.ResMut[asset.Assets[pbr.ExtendedMaterial[pbr.StandardMaterial, ScreenSpaceTextureExtension]]]
}

fn (mut s HandleWindowResizeMessages) run() ! {
	// Run at most once, however many resize messages there were this frame.
	messages := s.resize_messages.read()
	if messages.len == 0 {
		return
	}
	size := s.windows.single()!.win.resolution.physical_size()
	mut images := s.images.get_mut()
	handle := images.add(create_mirror_texture_image(size))
	images.remove(s.mirror_image.get().handle.id)
	s.mirror_image.get_mut().handle = handle
	for mut c in s.mirror_cameras.iter_mut() {
		unsafe {
			*c.target = camera.render_target_image(handle)
		}
	}
	mut materials := s.materials.get_mut()
	for m in s.mirror_meshes.iter() {
		mut material := materials.get_mut(m.material.handle.id) or { continue }
		material.base.emissive_texture = pbr.MaterialTexture{
			handle: handle
		}
	}
}

// HandleDragActionKeys changes the drag action (Bevy's radio buttons).
struct HandleDragActionKeys {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	status ecs.ResMut[AppStatus]
}

fn (mut s HandleDragActionKeys) run() ! {
	keys := s.keys.get()
	mut action := s.status.get().drag_action
	if keys.just_pressed(.digit1) {
		action = .move_camera
	}
	if keys.just_pressed(.digit2) {
		action = .move_fox
	}
	if action != s.status.get().drag_action {
		s.status.get_mut().drag_action = action
		println(help_string(action))
	}
}

fn help_string(action DragAction) string {
	return 'Click and drag to move the ${if action == .move_camera { 'camera' } else { 'model' }}'
}

struct MainCameraPose {
	is_camera  ecs.With[camera.Camera]
	not_mirror ecs.Without[MirrorCamera]
mut:
	pose &transform.Transform
}

// MoveCameraOnMouseDown orbits the main camera while the left button is
// down (mostly copied from examples/camera/camera_orbit).
struct MoveCameraOnMouseDown {
	mouse_buttons ecs.Res[input.ButtonInput[input.MouseButton]]
	mouse_motion  ecs.Res[input.AccumulatedMouseMotion]
	status        ecs.Res[AppStatus]
mut:
	main_cameras ecs.Query[MainCameraPose]
}

fn (mut s MoveCameraOnMouseDown) run() ! {
	if s.status.get().drag_action != .move_camera || !s.mouse_buttons.get().pressed(.left) {
		return
	}
	delta := s.mouse_motion.get().delta
	// Mouse motion is not multiplied by the frame time: it is already the
	// whole movement since the last frame.
	delta_pitch := delta.y * camera_pitch_speed
	delta_yaw := delta.x * camera_yaw_speed
	for mut c in s.main_cameras.iter_mut() {
		// The existing pitch and yaw values of the transform.
		yaw, pitch, _ := c.pose.rotation.to_euler(.yxz)
		// The new yaw and pitch, with the pitch kept within its limits.
		new_pitch := clampf(pitch + delta_pitch, -camera_pitch_limit, camera_pitch_limit)
		c.pose.rotation = math.quat_from_euler(.yxz, yaw + delta_yaw, new_pitch, 0)
		// Keep the camera facing the orbit target.
		c.pose.translation = math.Vec3{} - c.pose.forward().mul_scalar(camera_orbit_distance)
	}
}

fn clampf(v f32, lo f32, hi f32) f32 {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}

struct MainCamera {
	not_mirror ecs.Without[MirrorCamera]
	cam        &camera.Camera
	gt         &transform.GlobalTransform
}

struct ModelPose {
	is_model ecs.With[ModelRoot]
mut:
	pose &transform.Transform
}

// MoveFoxOnMouseDown moves the model to the ground under the cursor while
// the left button is down.
struct MoveFoxOnMouseDown {
	buttons ecs.Res[input.ButtonInput[input.MouseButton]]
	status  ecs.Res[AppStatus]
mut:
	models  ecs.Query[ModelPose]
	windows ecs.Query[Win]
	cameras ecs.Query[MainCamera]
}

fn (mut s MoveFoxOnMouseDown) run() ! {
	if s.status.get().drag_action != .move_fox || !s.buttons.get().pressed(.left) {
		return
	}
	// Find out where the user clicked the mouse.
	mouse_position := s.windows.single()!.win.cursor_position() or { return }
	c := s.cameras.single()!
	// Figure out where the user clicked on the plane.
	ray := c.cam.viewport_to_world(c.gt, mouse_position) or { return }
	ray_distance := ray.intersect_plane(math.Vec3{}, shape.infinite_plane3d(math.vec3_y)) or {
		return
	}
	plane_intersection := ray.get_point(ray_distance)
	// Move the model.
	for mut m in s.models.iter_mut() {
		m.pose.translation = math.Vec3{plane_intersection.x, m.pose.translation.y, plane_intersection.z}
	}
}

struct MainCameraView {
	not_mirror ecs.Without[MirrorCamera]
	is_camera  ecs.With[camera.Camera]
	pose       &transform.Transform
	projection &camera.Projection
}

struct MirrorCameraView {
	is_mirror_camera ecs.With[MirrorCamera]
mut:
	pose       &transform.Transform
	projection &camera.Projection
}

struct MirrorPose {
	is_mirror  ecs.With[Mirror]
	not_camera ecs.Without[MirrorCamera]
	pose       &transform.Transform
}

// UpdateMirrorCamera moves the mirror camera, and changes its projection,
// whenever the main camera moves: the projection takes the view-space
// rotation of, and the distance to, the mirror into account.
struct UpdateMirrorCamera {
mut:
	main_cameras   ecs.Query[MainCameraView]
	mirror_cameras ecs.Query[MirrorCameraView]
	mirrors        ecs.Query[MirrorPose]
	last           ?transform.Transform
}

fn (mut s UpdateMirrorCamera) run() ! {
	main := s.main_cameras.single()!
	if main.projection.kind != .perspective {
		return
	}
	// Only when the main camera's transform changed (Bevy's `Changed`).
	if last := s.last {
		if last == *main.pose {
			return
		}
	}
	s.last = *main.pose
	mirror := s.mirrors.single()!
	new_transform, new_projection := calculate_mirror_camera_transform_and_projection(*main.pose,
		main.projection.perspective, *mirror.pose)
	for mut m in s.mirror_cameras.iter_mut() {
		unsafe {
			*m.pose = new_transform
			*m.projection = camera.Projection.from_perspective(new_projection)
		}
	}
}

// PlayFoxAnimation starts the clip on the model's animation player once the
// model is spawned (players below a root with `AnimationToPlay` that have no
// graph yet).
struct PlayFoxAnimation {
mut:
	world ecs.WorldAccess
}

fn (mut s PlayFoxAnimation) run() ! {
	mut w := s.world.get_mut()
	player_id := w.register_component[animation.AnimationPlayer]()
	graph_id := w.register_component[animation.AnimationGraphHandle]()
	for e in w.entities_with_id(player_id) {
		if _ := w.get_by_id(e, graph_id) {
			continue
		}
		mut up := e
		for {
			if to_play := w.get[AnimationToPlay](up) {
				pp := w.get_mut_by_id(e, player_id) or { break }
				mut player := unsafe { &animation.AnimationPlayer(pp) }
				player.play(to_play.index).repeat()
				w.insert(e, animation.AnimationGraphHandle{to_play.graph_handle})!
				break
			}
			up = w.parent(up) or { break }
		}
	}
}

// BoundedInput is the bounded run's mouse: cursor position and motion.
struct BoundedInput {
	frames ecs.Res[app.FrameCount]
mut:
	windows ecs.Query[Win]
	motion  ecs.MessageWriter[input.MouseMotion]
}

fn (mut s BoundedInput) run() ! {
	n := int(s.frames.get().count)
	for mut w in s.windows.iter_mut() {
		unsafe {
			mut win := w.win
			win.set_cursor_position(fox_cursor)
		}
	}
	if n >= camera_drag[0] && n < camera_drag[1] {
		s.motion.write(input.MouseMotion{ delta: math.Vec2{5, 0} })
	}
}

// PressKeys is the bounded run's keyboard and mouse buttons.
struct PressKeys {
	frames ecs.Res[app.FrameCount]
mut:
	keys    ecs.ResMut[input.ButtonInput[input.KeyCode]]
	buttons ecs.ResMut[input.ButtonInput[input.MouseButton]]
}

fn (mut s PressKeys) run() ! {
	n := int(s.frames.get().count)
	mut keys := s.keys.get_mut()
	if key := presses[n] {
		keys.press(key)
	}
	if key := presses[n - 1] {
		keys.release(key)
	}
	mut buttons := s.buttons.get_mut()
	for drag in [fox_drag, camera_drag] {
		if n == drag[0] {
			buttons.press(.left)
		} else if n == drag[1] {
			buttons.release(.left)
		}
	}
}

struct MainCameraCapture {
	not_mirror ecs.Without[MirrorCamera]
	cam        &camera.Camera
	gt         &transform.GlobalTransform
}

struct MirrorCameraCapture {
	is_mirror_camera ecs.With[MirrorCamera]
	gt               &transform.GlobalTransform
}

struct ModelCapture {
	is_model ecs.With[ModelRoot]
	gt       &transform.GlobalTransform
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands ecs.Commands
	mains    ecs.Query[MainCameraCapture]
	mirrors  ecs.Query[MirrorCameraCapture]
	models   ecs.Query[ModelCapture]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	i := capture_frames.index(n)
	if i >= 0 {
		main := s.mains.single()!
		s.probe.get_mut().shots << Shot{
			main:            math.mat4_from_affine3a(main.gt.affine)
			mirror:          math.mat4_from_affine3a(s.mirrors.single()!.gt.affine)
			model:           s.models.single()!.gt.translation()
			clip_from_world: main.cam.clip_from_view() * math.mat4_from_affine3a(main.gt.affine).inverse()
		}
		s.commands.spawn(render.Screenshot{ path: capture_path(i) })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// project returns the logical window position of a world point.
fn project(clip_from_world math.Mat4, p math.Vec3) math.Vec2 {
	c := clip_from_world.mul_vec4(math.vec4(p.x, p.y, p.z, 1))
	return math.Vec2{(c.x / c.w * 0.5 + 0.5) * win_w, (0.5 - c.y / c.w * 0.5) * win_h}
}

// is_orange matches the model, lit (223, 165, 99) or in shade (57, 36, 14),
// and not the grey background and mirror or the green ground.
fn is_orange(p [4]u8) bool {
	return int(p[0]) > int(p[1]) + 15 && int(p[1]) > int(p[2]) + 15
}

// orange_near reports whether an orange pixel lies within 4 logical pixels
// of a window position.
fn orange_near(img &image.Image, at math.Vec2) bool {
	sf := f32(img.width) / win_w
	for dy := f32(-4); dy <= 4; dy += 1 {
		for dx := f32(-4); dx <= 4; dx += 1 {
			if is_orange(img.pixel_rgba8(u32((at.x + dx) * sf), u32((at.y + dy) * sf))) {
				return true
			}
		}
	}
	return false
}

fn check(p &Probe) ! {
	if p.shots.len != capture_frames.len {
		return error('${p.shots.len} captures, want ${capture_frames.len}')
	}
	reflect := math.mat4_from_mat3a(math.reflection_matrix(math.vec3_neg_z))
	for i, shot in p.shots {
		// The mirror camera is the main camera reflected across the mirror.
		want := reflect * shot.main
		for c in 0 .. 4 {
			d := shot.mirror.col(c) - want.col(c)
			if d.length() > 1e-3 * (1 + want.col(c).length()) {
				return error('capture ${i}: the mirror camera is not the main camera reflected (column ${c}: ${shot.mirror.col(c)}, want ${want.col(c)})')
			}
		}
		img := image.decode(os.read_bytes(capture_path(i))!, .png, false)!
		// The model's lower half, which the wave barely moves, and its
		// reflection across the mirror plane (z = 0).
		model := shot.model + math.Vec3{0, 0.4 * model_scale, 0}
		at := project(shot.clip_from_world, model)
		if !orange_near(img, at) {
			return error('capture ${i}: no model at ${at} (${model})')
		}
		reflected := math.Vec3{model.x, model.y, -model.z}
		in_mirror := project(shot.clip_from_world, reflected)
		if !orange_near(img, in_mirror) {
			return error('capture ${i}: no reflection of the model in the mirror at ${in_mirror} (${reflected})')
		}
	}
	// The drags moved the model and the camera.
	if (p.shots[1].model - p.shots[0].model).length() < 20 {
		return error('the model did not move: ${p.shots[0].model} then ${p.shots[1].model}')
	}
	if (p.shots[2].main.col(3) - p.shots[1].main.col(3)).length() < 20 {
		return error('the camera did not move')
	}
}
