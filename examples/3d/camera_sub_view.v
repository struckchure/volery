// camera_sub_view (Bevy's `examples/3d/camera_sub_view.rs`): different sub
// view effects. A sub view is a smaller section of a larger view. Uses:
// - split one image across several cameras, for multi-monitor setups
// - magnify a section of the image, by rendering a small sub view in
//   another camera
// - change the sub view offset rapidly for a screen shake
//
// Eight cameras look at one scene from one place: a perspective and an
// orthographic main view (large, below), and above each of them three sub
// views: a stretched half, a magnified part that moves, and the top half
// with a matching aspect ratio.
//
// Bounded run: the moving sub views stand still, and it checks every sub
// view against its main view: the pixels of each sub view are those of the
// part of the whole view it should show.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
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
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/camera_sub_view.png'

// frozen_secs is the time the moving sub views show in a bounded run.
const frozen_secs = f32(1.5)

struct MovingCameraMarker {}

enum ExampleViewports {
	perspective_main
	perspective_stretched
	perspective_moving
	perspective_control
	orthographic_main
	orthographic_stretched
	orthographic_moving
	orthographic_control
}

// ExampleViewport says which of the window's viewports a camera draws to.
struct ExampleViewport {
	kind ExampleViewports
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'camera_sub_view'
				resolution: window.WindowResolution.new(640, 480)
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(MoveCameraView{}))
		.add_systems(app.update, ecs.system(ResizeViewports{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('camera_sub_view exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('camera_sub_view: ${err}')
		exit(1)
	}
	println('CAMERA_SUB_VIEW_PASS: the six sub views show their parts of the perspective and orthographic views')
}

fn orthographic() camera.Projection {
	return camera.Projection.from_orthographic(camera.OrthographicProjection{
		scaling_mode: camera.ScalingMode{
			kind: .fixed_vertical
			a:    6
		}
	})
}

// sub_view is the sub view of each example viewport (none for the two main
// views). The moving ones get their offset from `moving_offset`.
fn sub_view(kind ExampleViewports) ?camera.SubCameraView {
	return match kind {
		.perspective_main, .orthographic_main {
			none
		}
		// `size` is half the width of `full_size` and the offset's x half the
		// full width: the right half of the image. The viewport is 1x1 and
		// the sub view 1x2, so the image is stretched sideways.
		// `full_size` and `size` need not be the viewport's size in pixels:
		// only their ratio matters, and `offset` is relative to them.
		.perspective_stretched {
			camera.SubCameraView{
				full_size: math.UVec2{10, 10}
				offset:    math.Vec2{5, 0}
				size:      math.UVec2{5, 10}
			}
		}
		// The offset moves 150 units a second (`MoveCameraView`); with a
		// `full_size` of 500x500 the image crosses the whole image every
		// 3.3 s. `size` is a fifth of `full_size`: the image is zoomed in.
		.perspective_moving, .orthographic_moving {
			camera.SubCameraView{
				full_size: math.UVec2{500, 500}
				size:      math.UVec2{100, 100}
			}
		}
		// The sub view's aspect ratio (2x1) differs from the full view's
		// (2x2) and matches the viewport's: the top half of the whole image,
		// unstretched.
		.perspective_control {
			camera.SubCameraView{
				full_size: math.UVec2{800, 800}
				size:      math.UVec2{800, 400}
			}
		}
		// The left half of the image, stretched sideways.
		.orthographic_stretched {
			camera.SubCameraView{
				full_size: math.UVec2{2, 2}
				size:      math.UVec2{1, 2}
			}
		}
		.orthographic_control {
			camera.SubCameraView{
				full_size: math.UVec2{200, 200}
				size:      math.UVec2{200, 100}
			}
		}
	}
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

// run sets up a simple 3D scene.
fn (mut s Setup) run() ! {
	tf := transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{}, math.vec3_y)

	// Plane
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{2.5, 2.5}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.5, 0.3)
		})})

	// Cube
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.8, 0.7, 0.6)
		})})
		.insert(transform.from_xyz(0, 0.5, 0))

	// Light
	s.commands.spawn(light.PointLight{ shadow_maps_enabled: true })
		.insert(transform.from_xyz(4, 8, 4))

	// The cameras, in Bevy's order: the main perspective image to compare
	// the sub views with, its three sub views, then the same four with an
	// orthographic projection.
	kinds := [ExampleViewports.perspective_main, .perspective_stretched, .perspective_moving,
		.perspective_control, .orthographic_main, .orthographic_stretched, .orthographic_moving,
		.orthographic_control]
	for order, kind in kinds {
		cam := s.commands.spawn(camera.Camera3d{})
			.insert(camera.Camera{
				sub_camera_view: sub_view(kind)
				order:           order
			})
			.insert(ExampleViewport{kind})
			.insert(tf)
		if order >= 4 {
			cam.insert(orthographic())
		}
		if kind in [.perspective_moving, .orthographic_moving] {
			cam.insert(MovingCameraMarker{})
		}
	}
}

// moving_offset is the moving sub views' offset (x and y) at a time.
fn moving_offset(secs f32) f32 {
	v := secs * 150
	return v - 450 * f32(int(v / 450)) - 50
}

struct MovingCamera {
	_ ecs.With[MovingCameraMarker]
mut:
	cam &camera.Camera
}

// MoveCameraView is Bevy's `move_camera_view`. A bounded run keeps the time
// at `frozen_secs`.
struct MoveCameraView {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	cams ecs.Query[MovingCamera]
}

fn (mut s MoveCameraView) run() ! {
	secs := if sdl.interactive() { s.clock.get().elapsed_secs() } else { frozen_secs }
	for mut m in s.cams.iter_mut() {
		if mut sub := m.cam.sub_camera_view {
			sub.offset = math.Vec2{moving_offset(secs), moving_offset(secs)}
			m.cam.sub_camera_view = sub
		}
	}
}

// Rect is a viewport: its top-left corner and size in physical pixels.
struct Rect {
	x u32
	y u32
	w u32
	h u32
}

// viewport_rect is each example viewport's place in a window (Bevy's
// `resize_viewports`): a row of small viewports over two large ones.
fn viewport_rect(kind ExampleViewports, window_w u32, window_h u32) Rect {
	small_height := window_h / 5
	small_width := window_w / 8
	large_height := small_height * 4
	large_width := small_width * 4
	// The small viewports are square, so that their images are unstretched.
	small_dim := if small_height < small_width { small_height } else { small_width }
	return match kind {
		.perspective_main { Rect{0, small_height, large_width, large_height} }
		.perspective_stretched { Rect{0, 0, small_dim, small_dim} }
		.perspective_moving { Rect{small_width, 0, small_dim, small_dim} }
		.perspective_control { Rect{small_width * 2, 0, small_dim * 2, small_dim} }
		.orthographic_main { Rect{large_width, small_height, large_width, large_height} }
		.orthographic_stretched { Rect{small_width * 4, 0, small_dim, small_dim} }
		.orthographic_moving { Rect{small_width * 5, 0, small_dim, small_dim} }
		.orthographic_control { Rect{small_width * 6, 0, small_dim * 2, small_dim} }
	}
}

struct PrimaryWin {
	_   ecs.With[window.PrimaryWindow]
	win &window.Window
}

struct Viewed {
	example &ExampleViewport
mut:
	cam &camera.Camera
}

// ResizeViewports keeps the viewports the same at any window size.
struct ResizeViewports {
mut:
	windows ecs.Query[PrimaryWin]
	cams    ecs.Query[Viewed]
}

fn (mut s ResizeViewports) run() ! {
	win := s.windows.single()!.win
	for mut v in s.cams.iter_mut() {
		r := viewport_rect(v.example.kind, win.physical_width(), win.physical_height())
		want := camera.Viewport{
			physical_position: math.UVec2{r.x, r.y}
			physical_size:     math.UVec2{r.w, r.h}
		}
		if current := v.cam.viewport {
			if current.physical_position == want.physical_position
				&& current.physical_size == want.physical_size {
				continue
			}
		}
		v.cam.viewport = want
	}
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	if n == 12 {
		if render.context().views.len != 8 {
			return error('expected eight views, got ${render.context().views.len}')
		}
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 18 {
		s.exit.write(app.AppExit.success())
	}
}

fn differ(a [4]u8, b [4]u8, by int) bool {
	for c in 0 .. 3 {
		d := int(a[c]) - int(b[c])
		if d > by || d < -by {
			return true
		}
	}
	return false
}

// compare checks sub view `kind` against main view `main_kind`: each of a
// grid of points in the sub view's viewport is found in the main view (the
// whole view has `full_size`'s aspect ratio and the main view's height, so
// only x is rescaled) and the two pixels must agree. It returns how many
// points lay in the main view and how many of those showed the scene, not
// the background.
fn compare(img &image.Image, kind ExampleViewports, main_kind ExampleViewports) !(int, int) {
	mut sub := sub_view(kind) or { return error('${kind} has no sub view') }
	if kind in [.perspective_moving, .orthographic_moving] {
		sub.offset = math.Vec2{moving_offset(frozen_secs), moving_offset(frozen_secs)}
	}
	r := viewport_rect(kind, img.width, img.height)
	m := viewport_rect(main_kind, img.width, img.height)
	full_aspect := f32(sub.full_size.x) / f32(sub.full_size.y)
	main_aspect := f32(m.w) / f32(m.h)
	background := img.pixel_rgba8(m.x + 3, m.y + 3)
	mut seen := 0
	mut scene := 0
	mut wrong := 0
	steps := 24
	for j in 0 .. steps {
		for i in 0 .. steps {
			u := (f32(i) + 0.5) / f32(steps)
			v := (f32(j) + 0.5) / f32(steps)
			// The point in the whole view, as fractions from its top left
			fu := (sub.offset.x + u * f32(sub.size.x)) / f32(sub.full_size.x)
			fv := (sub.offset.y + v * f32(sub.size.y)) / f32(sub.full_size.y)
			// and in the main view
			mu := (fu - 0.5) * full_aspect / main_aspect + 0.5
			if mu < 0.01 || mu > 0.99 || fv < 0.01 || fv > 0.99 {
				continue
			}
			got := img.pixel_rgba8(r.x + u32(u * f32(r.w)), r.y + u32(v * f32(r.h)))
			want := img.pixel_rgba8(m.x + u32(mu * f32(m.w)), m.y + u32(fv * f32(m.h)))
			seen++
			if differ(want, background, 10) {
				scene++
			}
			if differ(got, want, 16) {
				wrong++
			}
		}
	}
	// Edges of the cube and its shadow fall between samples of views drawn
	// at different scales; everything else must agree.
	if wrong * 12 > seen {
		return error('${kind}: ${wrong} of ${seen} points differ from the ${main_kind} view')
	}
	return seen, scene
}

fn check() ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	for kind in [ExampleViewports.perspective_stretched, .perspective_moving, .perspective_control,
		.orthographic_stretched, .orthographic_moving, .orthographic_control] {
		main_kind := if int(kind) < 4 {
			ExampleViewports.perspective_main
		} else {
			ExampleViewports.orthographic_main
		}
		seen, scene := compare(&img, kind, main_kind)!
		println('camera_sub_view: ${kind}: ${seen} points compared, ${scene} on the scene')
		if seen < 100 || scene < seen / 10 {
			return error('${kind}: only ${scene} of ${seen} compared points show the scene')
		}
	}
}
