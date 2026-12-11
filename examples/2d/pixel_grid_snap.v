// pixel_grid_snap: graphics that snap to a coarse pixel grid, by drawing a
// 2D world into a 160x90 image and showing that image scaled up by a whole
// number (Bevy's 2d/pixel_grid_snap). One camera draws layer 0 (a rotating
// sprite and a black capsule) into the canvas image; the outer camera draws
// layer 1 (the canvas sprite and a second rotating sprite at full
// resolution) to the window.
// Bevy's `pixel/bevy_pixel_dark.png` and `bevy_pixel_light.png` are not in
// the repository: two generated 24x16 sprites stand in for them.
// Bevy sets nearest filtering for every image with
// `ImagePlugin::default_nearest()`; Volery's `ImagePlugin.default_sampler` is
// not read by the renderer yet, so each image here asks for a nearest sampler
// itself.
// Bounded run: the canvas must fill the window with Bevy's gray, everything
// on the canvas must come out as whole 8x8 blocks and lie along the angle
// the rotate system reached, and the full-resolution sprite must not be
// blocky.
import os
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

// The in-game resolution.
const res_width = 160

const res_height = 90

const window_width = 1280

const window_height = 720

// pixel_perfect_layer is the default layer; it is named here for clarity.
const pixel_perfect_layer = 0

const high_res_layer = 1

// The stand-in sprites' body colours.
const dark_body = [u8(40), 30, 110]!

const light_body = [u8(250), 240, 190]!

// nearest is a sampler of its own with nearest filtering (the descriptor's
// default), in place of the renderer's linear default sampler.
const nearest = image.ImageSampler{
	is_default: false
}

const capture = 'build/pixel_grid_snap.png'

const capture_frame = 60

// Canvas marks the sprite that shows the low-resolution image.
struct Canvas {}

// InGameCamera marks the camera that draws the pixel-perfect world into the
// canvas image.
struct InGameCamera {}

// OuterCamera marks the camera that draws the canvas, and whatever else is
// on the high-resolution layer, to the window.
struct OuterCamera {}

// Rotate marks what the rotate system turns.
struct Rotate {}

struct Probe {
mut:
	axis     math.Vec3 // the capsule's long axis at the capture
	scale    f32       // the outer projection's scale at the capture
	captured bool
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'pixel_grid_snap'
				resolution:   window.WindowResolution.new(window_width, window_height)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(sprite_render.ColorMaterialPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	if !sdl.interactive() {
		// One frame is 1/60 s whatever the display does, so the run is exact.
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.chain([ecs.system(RotateSystem{}), ecs.system(FitCanvas{}),
			ecs.system(Capture{})]))
	if a.run().is_error() {
		eprintln('pixel_grid_snap exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('pixel_grid_snap: ${err}')
		exit(1)
	}
	println('PIXEL_GRID_SNAP_PASS: the canvas fills the window, its sprite and capsule snap to 8x8 blocks, the high-resolution sprite does not')
}

// pixel_sprite is a 24x16 stand-in sprite: a solid body with one corner cut
// away, so its rotation shows.
fn pixel_sprite(body [3]u8) image.Image {
	mut img := image.Image.new(24, 16, .rgba8_unorm_srgb)
	img.sampler = nearest
	for y in 0 .. 16 {
		for x in 0 .. 24 {
			if x >= 18 && y < 6 {
				continue
			}
			o := (y * 24 + x) * 4
			img.data[o] = body[0]
			img.data[o + 1] = body[1]
			img.data[o + 2] = body[2]
			img.data[o + 3] = 255
		}
	}
	return img
}

struct Setup {
mut:
	commands  ecs.Commands
	images    ecs.ResMut[asset.Assets[image.Image]]
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
}

fn (mut s Setup) run() ! {
	mut images := s.images.get_mut()
	// The sprite drawn into the pixel-perfect canvas.
	s.commands.spawn(sprite.Sprite.from_image(images.add(pixel_sprite(dark_body))))
		.insert(transform.from_xyz(-45, 20, 2))
		.insert(Rotate{})
		.insert(camera.RenderLayers.layer(pixel_perfect_layer))
	// The sprite drawn in the high-resolution outer world.
	s.commands.spawn(sprite.Sprite.from_image(images.add(pixel_sprite(light_body))))
		.insert(transform.from_xyz(-45, -20, 2))
		.insert(Rotate{})
		.insert(camera.RenderLayers.layer(high_res_layer))
	// A capsule on the pixel-perfect layer.
	s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(mesh.capsule2d(shape.Capsule2d{},
		mesh.Capsule2dMeshOptions{}))})
		.insert(sprite_render.MeshMaterial2d{s.materials.get_mut().add(sprite_render.ColorMaterial.from_color(color.color_black))})
		.insert(transform.from_xyz(25, 0, 2).with_scale(math.Vec3{32, 32, 32}))
		.insert(Rotate{})
		.insert(camera.RenderLayers.layer(pixel_perfect_layer))

	// The canvas: the low-resolution game screen.
	mut canvas_image := image.Image.new(res_width, res_height, .rgba8_unorm_srgb)
	canvas_image.sampler = nearest
	canvas := images.add(canvas_image)
	// This camera draws the pixel-perfect layer into the canvas, before the
	// outer camera draws.
	s.commands.spawn(camera.Camera2d{})
		.insert(camera.Camera{
			order:       -1
			clear_color: camera.clear_custom(color.Color(css.gray))
		})
		.insert(camera.render_target_image(canvas))
		.insert(render.Msaa.off)
		.insert(render.Tonemapping.none)
		.insert(InGameCamera{})
		.insert(camera.RenderLayers.layer(pixel_perfect_layer))
	s.commands.spawn(sprite.Sprite.from_image(canvas))
		.insert(Canvas{})
		.insert(camera.RenderLayers.layer(high_res_layer))
	// The outer camera draws the high-resolution layer to the window: the
	// canvas and one of the sprites.
	s.commands.spawn(camera.Camera2d{})
		.insert(render.Msaa.off)
		.insert(render.Tonemapping.none)
		.insert(OuterCamera{})
		.insert(camera.RenderLayers.layer(high_res_layer))
}

struct RotateItem {
mut:
	pose &transform.Transform
	_    ecs.With[Rotate]
}

struct RotateSystem {
mut:
	t ecs.Res[vtime.Time[vtime.Empty]]
	q ecs.Query[RotateItem]
}

// run turns everything marked `Rotate`, which shows the grid snapping.
fn (mut s RotateSystem) run() ! {
	dt := s.t.get().delta_secs()
	for mut item in s.q.iter_mut() {
		item.pose.rotate_z(dt)
	}
}

struct OuterProjection {
mut:
	projection &camera.Projection
	_          ecs.With[OuterCamera]
}

struct FitCanvas {
mut:
	resized ecs.MessageReader[window.WindowResized]
	q       ecs.Query[OuterProjection]
}

// run scales the outer camera so the canvas fits the window, by whole
// multiples only.
fn (mut s FitCanvas) run() ! {
	for resized in s.resized.read() {
		h_scale := resized.width / f32(res_width)
		v_scale := resized.height / f32(res_height)
		for mut item in s.q.iter_mut() {
			if item.projection.kind == .orthographic {
				item.projection.orthographic.scale = 1 / math.floor(math.min(h_scale,
					v_scale))
			}
		}
	}
}

struct CapsuleItem {
	pose  &transform.Transform
	shape &mesh.Mesh2d
	_     ecs.With[Rotate]
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	capsules ecs.Query[CapsuleItem]
	outer    ecs.Query[OuterProjection]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	if n == capture_frame {
		mut p := s.probe.get_mut()
		for item in s.capsules.iter() {
			p.axis = item.pose.rotation.mul_vec3(math.vec3_y)
		}
		for item in s.outer.iter_mut() {
			p.scale = item.projection.orthographic.scale
		}
		p.captured = true
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= capture_frame + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// canvas_pixel is the captured pixel at a position in canvas pixels (x
// right, y down), which may be a fraction.
fn canvas_pixel(img &image.Image, x f32, y f32) [4]u8 {
	return img.pixel_rgba8(u32(x / f32(res_width) * f32(img.width)), u32(y / f32(res_height) * f32(img.height)))
}

// world_pixel is the captured pixel at a position in the 160x90 world (y up).
fn world_pixel(img &image.Image, x f32, y f32) [4]u8 {
	return canvas_pixel(img, x + f32(res_width) / 2, f32(res_height) / 2 - y)
}

fn near(p [4]u8, want [3]u8, tolerance int) bool {
	for i in 0 .. 3 {
		d := int(p[i]) - int(want[i])
		if d > tolerance || d < -tolerance {
			return false
		}
	}
	return true
}

// block is what one canvas pixel's 8x8 screen block shows: its centre pixel
// and whether nine points spread over the block all agree.
fn block(img &image.Image, x int, y int) ([4]u8, bool) {
	centre := canvas_pixel(img, f32(x) + 0.5, f32(y) + 0.5)
	for dy in [f32(0.15), 0.5, 0.85] {
		for dx in [f32(0.15), 0.5, 0.85] {
			if !near(canvas_pixel(img, f32(x) + dx, f32(y) + dy), [centre[0], centre[1], centre[2]]!,
				2) {
				return centre, false
			}
		}
	}
	return centre, true
}

fn check(p &Probe) ! {
	if !p.captured {
		return error('no capture')
	}
	if math.abs(p.scale - 0.125) > 1e-6 {
		return error('the outer projection scale is ${p.scale}, want 1/8 for a 1280x720 window')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	gray := [u8(128), 128, 128]!
	black := [u8(0), 0, 0]!
	// The canvas reaches every corner of the window.
	for corner in [[f32(-78), 43], [f32(78), 43], [f32(-78), -43], [f32(78), -43]] {
		px := world_pixel(&img, corner[0], corner[1])
		if !near(px, gray, 4) {
			return error('pixel at world (${corner[0]}, ${corner[1]}) is ${px}, want the canvas gray (128, 128, 128)')
		}
	}
	// The capsule: 16 wide and 64 long, around (25, 0), along the axis the
	// rotate system reached.
	if math.abs(p.axis.x) < 0.5 {
		return error('the capsule did not rotate (axis ${p.axis})')
	}
	along := world_pixel(&img, 25 + p.axis.x * 26, p.axis.y * 26)
	if !near(along, black, 4) {
		return error('pixel along the capsule axis is ${along}, want black')
	}
	across := world_pixel(&img, 25 + p.axis.y * 26, -p.axis.x * 26)
	if !near(across, gray, 4) {
		return error('pixel across the capsule axis is ${across}, want gray')
	}
	// Everything on the canvas is made of whole blocks. The canvas sprite
	// lies in the upper left quarter; the high-resolution one below it is
	// left out.
	mut black_blocks := 0
	mut dark_blocks := 0
	for y in 0 .. res_height {
		for x in 0 .. res_width {
			if x < 60 && y > res_height / 2 {
				continue
			}
			centre, whole := block(&img, x, y)
			if !whole {
				return error('canvas pixel (${x}, ${y}) is not one flat 8x8 block')
			}
			if near(centre, black, 4) {
				black_blocks++
			} else if near(centre, dark_body, 6) {
				if x > 60 || y > res_height / 2 {
					return error('canvas pixel (${x}, ${y}) shows the canvas sprite, which belongs in the upper left')
				}
				dark_blocks++
			} else if !near(centre, gray, 4) {
				return error('canvas pixel (${x}, ${y}) is ${centre}: not gray, capsule or sprite')
			}
		}
	}
	// A capsule of radius 16 and straight length 32 covers 32*32 + pi*16*16
	// = 1828 canvas pixels; the sprite 24*16 - 6*6 = 348.
	if black_blocks < 1700 || black_blocks > 1950 {
		return error('the capsule covers ${black_blocks} canvas pixels, want about 1828')
	}
	if dark_blocks < 310 || dark_blocks > 390 {
		return error('the canvas sprite covers ${dark_blocks} canvas pixels, want about 348')
	}
	// The high-resolution sprite is drawn at window resolution: its slanted
	// edges cut through blocks.
	mut light_blocks := 0
	mut cut_blocks := 0
	for y in res_height / 2 + 1 .. res_height {
		for x in 0 .. 60 {
			centre, whole := block(&img, x, y)
			if !whole {
				cut_blocks++
			} else if near(centre, light_body, 6) {
				light_blocks++
			}
		}
	}
	if light_blocks < 200 {
		return error('the high-resolution sprite covers only ${light_blocks} whole blocks')
	}
	if cut_blocks < 20 {
		return error('only ${cut_blocks} blocks are cut by the high-resolution sprite: it looks snapped to the grid')
	}
}
