// spotlight: sixteen swaying, shadow-casting spot lights over a field of
// forty cubes on a white floor, each light marked by two small red spheres
// (Bevy's 3d/spotlight). WASD, Space and Shift move the cubes and the floor;
// the left and right arrows turn the camera around the origin.
// V's `rand` replaces ChaCha8, so the cubes are not where Bevy puts them.
// Bounded run: it captures the scene with the cones part open and again when
// they have closed. The first capture must show the floor lit inside the
// cones, darker where the cubes stand between it and the lights, and the red
// light markers; the second must show the floor dark.
import math as stdmath
import os
import rand
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.basic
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
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const instructions = 'Controls
--------
Horizontal Movement: WASD
Vertical Movement: Space and Shift
Rotate Camera: Left and Right Arrows'

const window_width = 1280

const window_height = 720

const cube_count = 40

const cube_half = f32(0.25)

const camera_position = math.Vec3{-4, 5, 10}

const captures = ['build/spotlight-lit.png', 'build/spotlight-dark.png']

// The cones are part open (about 0.45 rad) 2.9 s in and closed 3.93 s in.
const capture_frames = [174, 236]

// Movable marks what the movement keys move: the cubes and the floor.
struct Movable {}

// LightState is one spot light as it was at the first capture.
struct LightState {
	position math.Vec3
	forward  math.Vec3
	inner    f32
	outer    f32
}

struct Probe {
mut:
	cubes           []math.Vec3
	lights          []LightState
	movables        int
	clip_from_world math.Mat4
	captured        int
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for path in captures {
		os.rm(path) or {}
	}
	mut a := app.App.new()
	a.insert_resource(light.GlobalAmbientLight{ brightness: 20 })
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'spotlight'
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
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	if !sdl.interactive() {
		// One frame is 1/60 s whatever the display does, so the run is exact.
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.chain([ecs.system(LightSway{}), ecs.system(Movement{}),
			ecs.system(Rotation{}), ecs.system(Capture{})]))
	if a.run().is_error() {
		eprintln('spotlight exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	summary := check(a.world().resource[Probe]()) or {
		eprintln('spotlight: ${err}')
		exit(1)
	}
	println('SPOTLIGHT_PASS: ${summary}')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
}

// run sets up the scene.
fn (mut s Setup) run() ! {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	// ground plane
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{50, 50}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{})})
		.insert(Movable{})

	// cubes; the generator is seeded so every run places them alike
	mut rng := rand.new_default(seed_: [u32(0x67467713), 0x1214])
	cube_mesh := meshes.add(mesh.cuboid(shape.cuboid(0.5, 0.5, 0.5)))
	blue := materials.add(pbr.StandardMaterial{
		base_color: color.srgb_u8(124, 144, 255)
	})
	for _ in 0 .. cube_count {
		x := rng.f32_in_range(-5, 5)!
		y := rng.f32_in_range(0, 3)!
		z := rng.f32_in_range(-5, 5)!
		s.commands.spawn(mesh.Mesh3d{cube_mesh})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{blue})
			.insert(transform.from_xyz(x, y, z))
			.insert(Movable{})
		s.probe.get_mut().cubes << math.Vec3{x, y, z}
	}

	sphere_mesh := meshes.add(mesh.sphere(shape.sphere(0.05), mesh.SphereMeshOptions{}))
	sphere_mesh_direction := meshes.add(mesh.sphere(shape.sphere(0.1), mesh.SphereMeshOptions{}))
	red_emissive := materials.add(pbr.StandardMaterial{
		base_color: color.Color(basic.red)
		emissive:   color.LinearRgba{1, 0, 0, 0}
	})
	maroon_emissive := materials.add(pbr.StandardMaterial{
		base_color: color.Color(basic.maroon)
		emissive:   color.LinearRgba{0.369, 0, 0, 0}
	})
	for ix in 0 .. 4 {
		for iz in 0 .. 4 {
			x := f32(ix) - 2
			z := f32(iz) - 2
			// A white spot light pointing down, with a red sphere at the light
			// and a darker one just in front of it.
			spot := s.commands.spawn(light.SpotLight{
				intensity:           40000 // lumens
				color:               color.color_white
				shadow_maps_enabled: true
				inner_angle:         f32(stdmath.pi) / 4 * 0.85
				outer_angle:         f32(stdmath.pi) / 4
			})
				.insert(transform.from_xyz(1 + x, 2, z).looking_at(math.Vec3{1 + x, 0, z},
					math.vec3_x))
				.id()
			s.commands.spawn(mesh.Mesh3d{sphere_mesh})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{red_emissive})
				.insert(ecs.ChildOf{spot})
			s.commands.spawn(mesh.Mesh3d{sphere_mesh_direction})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{maroon_emissive})
				.insert(transform.from_xyz(0, 0, -0.1))
				.insert(light.NotShadowCaster{})
				.insert(ecs.ChildOf{spot})
		}
	}

	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(render.Hdr{})
		.insert(transform.from_translation(camera_position).looking_at(math.Vec3{}, math.vec3_y))

	s.commands.spawn(ui.Text{instructions})
		.insert(ui.Node{
			position_type: .absolute
			top:           ui.px(12)
			left:          ui.px(12)
		})
}

struct SpotItem {
mut:
	pose &transform.Transform
	spot &light.SpotLight
}

struct LightSway {
mut:
	t ecs.Res[vtime.Time[vtime.Empty]]
	q ecs.Query[SpotItem]
}

// run sways every light and opens and closes its cone.
fn (mut s LightSway) run() ! {
	t := s.t.get().elapsed_secs()
	for mut item in s.q.iter_mut() {
		sway_x := f32(math.sin(t * 0.67 * 3)) * 0.5
		sway_y := f32(math.sin(t * 3)) * 0.5
		item.pose.rotation = math.quat_from_euler(.xyz, -f32(stdmath.pi) / 2 + sway_x, sway_y, 0)
		angle := (f32(math.sin(t * 1.2)) + 1) * (f32(stdmath.pi) / 4 - 0.1)
		item.spot.inner_angle = angle * 0.8
		item.spot.outer_angle = angle
	}
}

struct MovableItem {
mut:
	pose &transform.Transform
	_    ecs.With[Movable]
}

struct Movement {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	t ecs.Res[vtime.Time[vtime.Empty]]
	q ecs.Query[MovableItem]
}

// run moves the cubes and the ground plane with the keys.
fn (mut s Movement) run() ! {
	k := s.keys.get()
	mut translation := math.Vec3{}
	// Horizontal forward and backward movement
	if k.pressed(.key_w) {
		translation.z += 1
	} else if k.pressed(.key_s) {
		translation.z -= 1
	}
	// Horizontal left and right movement
	if k.pressed(.key_a) {
		translation.x += 1
	} else if k.pressed(.key_d) {
		translation.x -= 1
	}
	// Vertical movement
	if k.pressed(.shift_left) {
		translation.y += 1
	} else if k.pressed(.space) {
		translation.y -= 1
	}
	translation = translation.mul_scalar(2 * s.t.get().delta_secs())
	for mut item in s.q.iter_mut() {
		item.pose.translation += translation
	}
}

struct CameraItem {
mut:
	pose &transform.Transform
	_    ecs.With[camera.Camera]
}

struct Rotation {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	t ecs.Res[vtime.Time[vtime.Empty]]
	q ecs.Query[CameraItem]
}

// run turns the camera around the origin with the arrow keys.
fn (mut s Rotation) run() ! {
	k := s.keys.get()
	delta := s.t.get().delta_secs()
	for mut item in s.q.iter_mut() {
		if k.pressed(.arrow_left) {
			item.pose.rotate_around(math.Vec3{}, math.quat_from_rotation_y(delta))
		} else if k.pressed(.arrow_right) {
			item.pose.rotate_around(math.Vec3{}, math.quat_from_rotation_y(-delta))
		}
	}
}

struct SpotRead {
	pose &transform.Transform
	spot &light.SpotLight
}

struct MovableRead {
	movable &Movable
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	spots    ecs.Query[SpotRead]
	movables ecs.Query[MovableRead]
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
		mut p := s.probe.get_mut()
		if i == 0 {
			for item in s.spots.iter() {
				p.lights << LightState{
					position: item.pose.translation
					forward:  item.pose.rotation.mul_vec3(math.Vec3{0, 0, -1})
					inner:    item.spot.inner_angle
					outer:    item.spot.outer_angle
				}
			}
			for _ in s.movables.iter() {
				p.movables++
			}
			v := render.context().views[0]
			p.clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
		}
		p.captured++
		s.commands.spawn(render.Screenshot{ path: captures[i] })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// blocked says whether the segment from `a` to `b` passes through a cube,
// with the cubes' half size taken as `half`.
fn blocked(cubes []math.Vec3, half f32, a math.Vec3, b math.Vec3) bool {
	d := b - a
	for c in cubes {
		mut t0 := f32(0)
		mut t1 := f32(1)
		mut hit := true
		for axis in 0 .. 3 {
			o := [a.x, a.y, a.z][axis] - [c.x, c.y, c.z][axis]
			dir := [d.x, d.y, d.z][axis]
			if math.abs(dir) < 1e-6 {
				if math.abs(o) > half {
					hit = false
					break
				}
				continue
			}
			mut near := (-half - o) / dir
			mut far := (half - o) / dir
			if near > far {
				near, far = far, near
			}
			t0 = math.max(t0, near)
			t1 = math.min(t1, far)
			if t0 > t1 {
				hit = false
				break
			}
		}
		if hit {
			return true
		}
	}
	return false
}

fn luma(p [4]u8) f32 {
	return (f32(p[0]) * 3 + f32(p[1]) * 6 + f32(p[2])) / 10
}

// screen is where a world point lands in a capture, as fractions of its size.
fn screen(m math.Mat4, p math.Vec3) (f32, f32) {
	ndc := m.project_point3(p)
	return ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5
}

fn pixel(img &image.Image, fx f32, fy f32) [4]u8 {
	return img.pixel_rgba8(u32(fx * f32(img.width)), u32(fy * f32(img.height)))
}

fn check(p &Probe) !string {
	if p.captured != captures.len {
		return error('${p.captured} captures, want ${captures.len}')
	}
	if p.lights.len != 16 {
		return error('${p.lights.len} spot lights, want 16')
	}
	if p.movables != cube_count + 1 {
		return error('${p.movables} movable entities, want ${cube_count} cubes and the floor')
	}
	lit_img := image.decode(os.read_bytes(captures[0])!, .png, false)!
	dark_img := image.decode(os.read_bytes(captures[1])!, .png, false)!
	m := p.clip_from_world
	// The light markers also hide the floor behind them.
	mut hiding := p.cubes.clone()
	for l in p.lights {
		hiding << l.position
	}
	// Floor points the camera sees, sorted by what the lights do there.
	mut lit_sum := f32(0)
	mut lit_n := 0
	mut shadow_sum := f32(0)
	mut shadow_n := 0
	mut dark_sum := f32(0)
	for iz in 0 .. 60 {
		for ix in 0 .. 60 {
			point := math.Vec3{-2.5 + f32(ix) * 0.1, 0, -3.5 + f32(iz) * 0.1}
			if blocked(hiding, cube_half + 0.1, camera_position, point) {
				continue
			}
			fx, fy := screen(m, point)
			// The instructions cover the top left corner.
			if fx < 0.35 && fy < 0.25 {
				continue
			}
			// The light each spot would send here with no cubes (Bevy's cone
			// falloff, the inverse square law and the floor's slant), and how
			// much of it the cubes surely stop or surely let through.
			mut open_light := f32(0)
			mut clear_light := f32(0)
			mut unsure_light := f32(0)
			for l in p.lights {
				to_point := point - l.position
				distance := to_point.length()
				cos_angle := to_point.dot(l.forward) / distance
				cone := math.clamp((cos_angle - math.cos(l.outer)) / (math.cos(l.inner) - math.cos(l.outer)),
					0, 1)
				w := f32(cone * cone) * l.position.y / (distance * distance * distance)
				open_light += w
				if !blocked(p.cubes, cube_half + 0.08, l.position, point) {
					clear_light += w
				} else if !blocked(p.cubes, cube_half - 0.05, l.position, point) {
					unsure_light += w
				}
			}
			// 0.25 is one light straight overhead.
			if open_light < 0.1 || unsure_light > open_light * 0.05 {
				continue
			}
			if clear_light > open_light * 0.9 {
				lit_sum += luma(pixel(&lit_img, fx, fy))
				dark_sum += luma(pixel(&dark_img, fx, fy))
				lit_n++
			} else if clear_light < open_light * 0.1 {
				shadow_sum += luma(pixel(&lit_img, fx, fy))
				shadow_n++
			}
		}
	}
	if lit_n < 200 {
		return error('only ${lit_n} visible floor points inside a cone')
	}
	if shadow_n < 10 {
		return error('only ${shadow_n} visible floor points have the cubes between them and their lights')
	}
	lit := lit_sum / f32(lit_n)
	shadow := shadow_sum / f32(shadow_n)
	dark := dark_sum / f32(lit_n)
	if lit < 100 {
		return error('floor inside the cones has mean luma ${lit}, want it lit')
	}
	if shadow > lit * 0.6 {
		return error("floor in the cubes' shadows has mean luma ${shadow}, lit floor ${lit}: no shadows")
	}
	if dark > lit * 0.4 {
		return error('floor with the cones closed has mean luma ${dark}, lit floor ${lit}')
	}
	// The markers: a red sphere at each light. Every marker well clear of
	// the cubes must show, and most of the sixteen do.
	mut red := 0
	for l in p.lights {
		fx, fy := screen(m, l.position)
		px := pixel(&lit_img, fx, fy)
		if int(px[0]) > 80 && int(px[0]) > int(px[1]) * 2 && int(px[0]) > int(px[2]) * 2 {
			red++
		} else if !blocked(p.cubes, cube_half + 0.1, camera_position, l.position) {
			return error('the marker of the light at ${l.position} is in plain view but its pixel is ${px}, want red')
		}
	}
	if red < 8 {
		return error('only ${red} of the 16 light markers show red')
	}
	return '16 swaying spot lights: lit floor ${lit:.0}, shadowed ${shadow:.0} (${shadow_n} points), cones closed ${dark:.0}; ${red} red markers'
}
