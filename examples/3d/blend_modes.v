// blend_modes: five spheres over a chessboard floor, one for each of the
// opaque, blend, premultiplied, add and multiply alpha modes, each with a
// label that follows it on screen (Bevy's 3d/blend_modes).
//
// Controls, as in Bevy:
//   Up / Down     increase / decrease alpha
//   Left / Right  rotate the camera
//   H             toggle HDR
//   Spacebar      toggle unlit
//   C             randomize colors
//
// Differences from Bevy: the spheres are UV spheres (Volery has no icosphere
// mesh), and the text uses the embedded default font, not
// `fonts/FiraMono-Medium.ttf`, which is not in the repository. That font
// has no box-drawing characters or long dash, so the labels are drawn with
// `+`, `-` and `|`.
// Bounded run: a script stands in for the keys. It captures the scene lit at
// alpha 0.9, unlit at alpha 0 and 0.5, and with HDR off, and checks that the
// opaque sphere ignores alpha, that the blend, add and multiply spheres
// vanish at alpha 0, what each mode does to the floor behind it at alpha
// 0.5, and that the labels sit over their spheres.
import os
import rand
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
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

const window_width = 1280

const window_height = 720

const capture_dir = 'build/blend_modes'

// The script: what it sets on which frame, and the captures in between.
const shots = ['lit', 'clear', 'half', 'sdr']

const shot_frames = [20, 30, 40, 50]

const sphere_x = [f32(-4), -2, 0, 2, 4]

const mode_names = ['opaque', 'blend', 'premultiplied', 'add', 'multiply']

// ExampleControls says which keys act on an entity's material.
struct ExampleControls {
	unlit bool
	color bool
}

// ExampleLabel is a label that follows `entity` on screen.
struct ExampleLabel {
	entity ecs.Entity
}

// ExampleDisplay marks the text that shows the HDR state and the alpha.
struct ExampleDisplay {}

// ExampleState is what the keys change (a `Local` in Bevy).
struct ExampleState {
mut:
	alpha f32 = 0.9
	unlit bool
}

struct Probe {
mut:
	clip_from_world math.Mat4
	displays        []string // the display text at each capture
	hdr             []bool   // whether the camera had `Hdr` at each capture
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in shots {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'blend_modes'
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
		.insert_resource(ExampleState{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.chain([ecs.system(Script{}), ecs.system(ExampleControlSystem{}),
			ecs.system(Capture{})]))
	if a.run().is_error() {
		eprintln('blend_modes exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('blend_modes: ${err}')
		exit(1)
	}
	println('BLEND_MODES_PASS: opaque, blend, premultiplied, add and multiply spheres, alpha, unlit and HDR switches, labels')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

// run sets up the scene.
fn (mut s Setup) run() ! {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	base_color := color.srgb(0.9, 0.2, 0.3)
	sphere_mesh := meshes.add(mesh.sphere(shape.sphere(0.9), mesh.SphereMeshOptions{
		sectors: 64
		stacks:  32
	}))

	// One sphere for each mode: opaque, blend, premultiplied, add, multiply.
	modes := [pbr.AlphaMode.opaque, .blend, .premultiplied, .add, .multiply]
	mut spheres := []ecs.Entity{}
	for i, mode in modes {
		spheres << s.commands.spawn(mesh.Mesh3d{sphere_mesh})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
				base_color: base_color
				alpha_mode: mode
			})})
			.insert(transform.from_xyz(sphere_x[i], 0, 0))
			.insert(ExampleControls{ unlit: true, color: true })
			.id()
	}

	// Chessboard plane
	black_material := materials.add(pbr.StandardMaterial{
		base_color: color.color_black
	})
	white_material := materials.add(pbr.StandardMaterial{})
	plane_mesh := meshes.add(mesh.plane(shape.Plane3d{ half_size: math.Vec2{1, 1} }, mesh.PlaneMeshOptions{}))
	for x in -3 .. 4 {
		for z in -3 .. 4 {
			s.commands.spawn(mesh.Mesh3d{plane_mesh})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{if (x + z) % 2 == 0 {
					black_material
				} else {
					white_material
				}})
				.insert(transform.from_xyz(f32(x) * 2, -1, f32(z) * 2))
				.insert(ExampleControls{ unlit: false, color: true })
		}
	}

	// Light
	s.commands.spawn(light.PointLight{}).insert(transform.from_xyz(4, 8, 4))

	// Camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 2.5, 10).looking_at(math.Vec3{}, math.vec3_y))
		.insert(render.Hdr{})

	// Controls text
	s.commands.spawn(ui.Text{'Up / Down - Increase / Decrease Alpha\nLeft / Right - Rotate Camera\nH - Toggle HDR\nSpacebar - Toggle Unlit\nC - Randomize Colors'})
		.insert(ui.Node{
			position_type: .absolute
			top:           ui.px(12)
			left:          ui.px(12)
		})
	s.commands.spawn(ui.Text{})
		.insert(ui.Node{
			position_type: .absolute
			top:           ui.px(12)
			right:         ui.px(12)
		})
		.insert(ExampleDisplay{})

	// A label is an empty node the control system moves to its sphere, with
	// the text standing on it.
	captions := ['+- Opaque\n|\n|\n|\n|', '+- Blend\n|\n|\n|', '+- Premultiplied\n|\n|', '+- Add\n|',
		'+- Multiply']
	for i, caption in captions {
		node := s.commands.spawn(ui.Node{
			position_type: .absolute
		})
			.insert(ExampleLabel{ entity: spheres[i] })
			.id()
		s.commands.spawn(ui.Text{caption})
			.insert(text.TextColor{color.Color(css.orange)})
			.insert(ui.Node{
				position_type: .absolute
				bottom:        ui.px(0)
			})
			.insert(text.TextLayout{ linebreak: .no_wrap })
			.insert(ecs.ChildOf{node})
	}
}

struct ControlledItem {
	material &pbr.MeshMaterial3d[pbr.StandardMaterial]
	controls &ExampleControls
}

struct CameraItem {
	entity ecs.Entity
	cam    &camera.Camera
	global &transform.GlobalTransform
	hdr    ecs.Has[render.Hdr]
mut:
	pose &transform.Transform
	_    ecs.With[camera.Camera3d]
}

struct LabelItem {
	label &ExampleLabel
mut:
	node &ui.Node
}

struct DisplayItem {
mut:
	text &ui.Text
	_    ecs.With[ExampleDisplay]
}

struct LabeledItem {
	global &transform.GlobalTransform
}

struct ExampleControlSystem {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	materials    ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	controllable ecs.Query[ControlledItem]
	camera       ecs.Query[CameraItem]
	label_nodes  ecs.Query[LabelItem]
	display      ecs.Query[DisplayItem]
	labeled      ecs.Query[LabeledItem]
	state        ecs.ResMut[ExampleState]
	t            ecs.Res[vtime.Time[vtime.Empty]]
	commands     ecs.Commands
}

fn (mut s ExampleControlSystem) run() ! {
	k := s.keys.get()
	dt := s.t.get().delta_secs()
	mut state := s.state.get_mut()
	if k.pressed(.arrow_up) {
		state.alpha = math.min(state.alpha + dt, 1)
	} else if k.pressed(.arrow_down) {
		state.alpha = math.max(state.alpha - dt, 0)
	}
	if k.just_pressed(.space) {
		state.unlit = !state.unlit
	}
	randomize_colors := k.just_pressed(.key_c)

	mut materials := s.materials.get_mut()
	for item in s.controllable.iter() {
		mut material := materials.get_mut(item.material.handle.id) or { continue }
		if item.controls.color && randomize_colors {
			material.base_color = color.srgba(rand.f32(), rand.f32(), rand.f32(), state.alpha)
		} else {
			material.base_color.set_alpha(state.alpha)
		}
		if item.controls.unlit {
			material.unlit = state.unlit
		}
	}

	mut cam := s.camera.single_mut()!
	if k.just_pressed(.key_h) {
		if cam.hdr.value {
			s.commands.entity(cam.entity).remove[render.Hdr]()
		} else {
			s.commands.entity(cam.entity).insert(render.Hdr{})
		}
	}
	rotation := if k.pressed(.arrow_left) {
		dt
	} else if k.pressed(.arrow_right) {
		-dt
	} else {
		f32(0)
	}
	cam.pose.rotate_around(math.Vec3{}, math.quat_from_rotation_y(rotation))

	for mut item in s.label_nodes.iter_mut() {
		labeled := s.labeled.get(item.label.entity)!
		world_position := labeled.global.translation() + math.vec3_y
		viewport_position := cam.cam.world_to_viewport(cam.global, world_position) or { continue }
		item.node.top = ui.px(viewport_position.y)
		item.node.left = ui.px(viewport_position.x)
	}

	mut display := s.display.single_mut()!
	hdr := if cam.hdr.value { 'ON ' } else { 'OFF' }
	display.text.text = '  HDR: ${hdr}\nAlpha: ${state.alpha:.2f}'
}

struct HdrCamera {
	entity ecs.Entity
	hdr    ecs.Has[render.Hdr]
	_      ecs.With[camera.Camera3d]
}

// Script plays the keys' part in a bounded run: alpha 0 and unlit, then
// alpha 0.5, then HDR off.
struct Script {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	state    ecs.ResMut[ExampleState]
	camera   ecs.Query[HdrCamera]
}

fn (mut s Script) run() ! {
	if sdl.interactive() {
		return
	}
	match int(s.frames.get().count) {
		shot_frames[0] + 2 {
			mut state := s.state.get_mut()
			state.alpha = 0
			state.unlit = true
		}
		shot_frames[1] + 2 {
			s.state.get_mut().alpha = 0.5
		}
		shot_frames[2] + 2 {
			cam := s.camera.single()!
			s.commands.entity(cam.entity).remove[render.Hdr]()
		}
		else {}
	}
}

struct DisplayRead {
	text &ui.Text
	_    ecs.With[ExampleDisplay]
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	camera   ecs.Query[HdrCamera]
	display  ecs.Query[DisplayRead]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	i := shot_frames.index(n)
	if i >= 0 {
		mut p := s.probe.get_mut()
		if i == 0 {
			v := render.context().views[0]
			p.clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
		}
		p.displays << s.display.single()!.text.text
		p.hdr << s.camera.single()!.hdr.value
		s.commands.spawn(render.Screenshot{ path: capture_path(shots[i]) })
	}
	if n >= shot_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// Px is one captured pixel's colour.
struct Px {
	r int
	g int
	b int
}

fn (p Px) channels() []int {
	return [p.r, p.g, p.b]
}

// captured is the pixel of a capture where a world point lands.
fn captured(img &image.Image, m math.Mat4, p math.Vec3, dx f32, dy f32) Px {
	ndc := m.project_point3(p)
	fx := ndc.x * 0.5 + 0.5 + dx / window_width
	fy := 0.5 - ndc.y * 0.5 + dy / window_height
	q := img.pixel_rgba8(u32(fx * f32(img.width)), u32(fy * f32(img.height)))
	return Px{int(q[0]), int(q[1]), int(q[2])}
}

// centres is the pixel at the centre of each sphere in a capture.
fn centres(name string, m math.Mat4) ![]Px {
	img := image.decode(os.read_bytes(capture_path(name))!, .png, false)!
	mut out := []Px{}
	for x in sphere_x {
		out << captured(&img, m, math.Vec3{x, 0, 0}, 0, 0)
	}
	return out
}

fn luma(p Px) int {
	return (p.r * 3 + p.g * 6 + p.b) / 10
}

fn close(a Px, b Px, tolerance int) bool {
	ac := a.channels()
	bc := b.channels()
	for i in 0 .. 3 {
		d := ac[i] - bc[i]
		if d > tolerance || d < -tolerance {
			return false
		}
	}
	return true
}

fn is_red(p Px) bool {
	return p.r > 80 && p.r > p.g + 40 && p.r > p.b + 40
}

fn check(p &Probe) ! {
	if p.displays.len != shots.len {
		return error('${p.displays.len} captures, want ${shots.len}')
	}
	want_displays := ['  HDR: ON \nAlpha: 0.90', '  HDR: ON \nAlpha: 0.00', '  HDR: ON \nAlpha: 0.50',
		'  HDR: OFF\nAlpha: 0.50']
	if p.displays != want_displays {
		return error('the display text was ${p.displays}, want ${want_displays}')
	}
	if p.hdr != [true, true, true, false] {
		return error('the camera had Hdr at the captures as ${p.hdr}, want it off only at the last')
	}
	m := p.clip_from_world
	lit := centres('lit', m)!
	clear := centres('clear', m)!
	half := centres('half', m)!
	sdr := centres('sdr', m)!
	full := clear[0] // the unlit sphere colour with nothing blended in

	// The opaque sphere is red whatever the alpha.
	for i, row in [lit, clear, half, sdr] {
		if !is_red(row[0]) {
			return error('${shots[i]}: the opaque sphere is ${row[0]}, want red')
		}
	}
	if !close(clear[0], half[0], 6) {
		return error('the unlit opaque sphere changed with alpha: ${clear[0]} at 0, ${half[0]} at 0.5')
	}
	// At alpha 0.9 every sphere shows.
	for i in [1, 3, 4] {
		if close(lit[i], clear[i], 12) {
			return error('lit: the ${mode_names[i]} sphere at alpha 0.9 is ${lit[i]}, the same as the floor behind it')
		}
	}
	if !is_red(lit[2]) {
		return error('lit: the premultiplied sphere is ${lit[2]}, want red')
	}
	// At alpha 0 the blend, add and multiply spheres leave the white square
	// behind them as it is.
	for i in [1, 3, 4] {
		if is_red(clear[i]) || luma(clear[i]) < 70 {
			return error('clear: the ${mode_names[i]} sphere at alpha 0 shows ${clear[i]}, want the white square behind it')
		}
	}
	// A premultiplied colour is taken as already multiplied by its alpha, so
	// lowering alpha only lets more of the floor through: over its black
	// square the sphere keeps its full colour.
	for i, row in [clear, half] {
		if !close(row[2], full, 16) {
			return error("${shots[i + 1]}: the premultiplied sphere is ${row[2]}, want the opaque sphere's ${full}")
		}
	}
	// At alpha 0.5, with `b` the floor behind the sphere: blend mixes the
	// sphere's colour with b,
	b := clear[1].channels()
	got := half[1].channels()
	for c, f in full.channels() {
		if got[c] < math.min(b[c], f) - 6 || got[c] > math.max(b[c], f) + 6 {
			return error('half: the blend sphere is ${half[1]}, not between the floor ${clear[1]} and the opaque sphere ${full}')
		}
	}
	if close(half[1], clear[1], 12) || close(half[1], full, 12) {
		return error('half: the blend sphere is ${half[1]}, not a mix of the floor ${clear[1]} and the opaque sphere ${full}')
	}
	// add only brightens b, most in red,
	if half[3].r < clear[3].r + 30 || half[3].g < clear[3].g - 6 || half[3].b < clear[3].b - 6 {
		return error('half: the add sphere is ${half[3]} over the floor ${clear[3]}, want it brighter and redder')
	}
	// multiply only darkens b, least in red.
	if half[4].r > clear[4].r + 6 || half[4].g > clear[4].g - 15 || half[4].b > clear[4].b - 15
		|| half[4].r < half[4].g + 12 {
		return error('half: the multiply sphere is ${half[4]} over the floor ${clear[4]}, want the floor darkened and tinted red')
	}
	// Without HDR the spheres still blend.
	if close(sdr[1], clear[1], 12) || close(sdr[1], sdr[0], 12) {
		return error('sdr: the blend sphere is ${sdr[1]}, not a mix of the floor and the opaque sphere ${sdr[0]}')
	}
	// Each label stands on the point one unit above its sphere: its orange
	// text is just up and right of that point.
	img := image.decode(os.read_bytes(capture_path('lit'))!, .png, false)!
	for i, x in sphere_x {
		mut orange := 0
		for dy in 0 .. 40 {
			for dx in 0 .. 30 {
				q := captured(&img, m, math.Vec3{x, 1, 0}, f32(dx), -f32(dy))
				if q.r > 180 && q.g > 100 && q.g < 200 && q.b < 90 {
					orange++
				}
			}
		}
		if orange < 8 {
			return error('lit: ${orange} orange label pixels above the ${mode_names[i]} sphere')
		}
	}
}
