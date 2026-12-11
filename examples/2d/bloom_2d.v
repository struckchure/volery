// bloom_2d (Bevy's `examples/2d/bloom_2d.rs`): bloom post-processing in 2D:
// a bright sprite, circle and hexagon on a black background, seen by an HDR
// `Camera2d` with `Bloom`.
//
// Keys as Bevy's: Space toggles bloom, Q/A intensity, W/S low-frequency
// boost, E/D its curvature, R/F high-pass frequency, T/G energy-conserving /
// additive, Y/H threshold, U/J threshold softness, I/K horizontal scale,
// O the next tonemapping.
//
// Simplified from Bevy: a generated disc image stands in for the bird logo
// (not in the repository), and the settings are printed to the terminal when
// they change instead of shown as on-screen text.
//
// Bounded run: it captures the scene with and without bloom and checks that
// the shapes' own colours glow onto the black background beside them only
// with bloom.
import os
import math as stdmath
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.post_process
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const capture_dir = 'build/bloom_2d'

const win_w = 640
const win_h = 480

struct Probe {
mut:
	camera ecs.Entity
	shown  string
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in ['bloom', 'off'] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'bloom_2d'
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
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(sprite_render.ColorMaterialPlugin{})
		.add_plugins(post_process.BloomPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(UpdateBloomSettings{}))
		.add_systems(app.update, ecs.system(SelfCheck{}))
	if a.run().is_error() {
		eprintln('bloom_2d exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('bloom_2d: ${err}')
		exit(1)
	}
	println('BLOOM_2D_PASS: the sprite, circle and hexagon glow onto the background on an HDR Camera2d')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

struct Setup {
mut:
	commands  ecs.Commands
	images    ecs.ResMut[asset.Assets[image.Image]]
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
	probe     ecs.ResMut[Probe]
}

// disc_image is a white disc with a dark eye on a transparent ground, in
// place of Bevy's bird logo.
fn disc_image() image.Image {
	n := 64
	mut img := image.Image.new(u32(n), u32(n), .rgba8_unorm_srgb)
	for y in 0 .. n {
		for x in 0 .. n {
			dx := f32(x) + 0.5 - f32(n) / 2
			dy := f32(y) + 0.5 - f32(n) / 2
			inside := dx * dx + dy * dy < f32(n * n) / 4
			eye := (dx - 10) * (dx - 10) + (dy + 8) * (dy + 8) < 25
			o := (y * n + x) * 4
			v := if eye { u8(20) } else { u8(255) }
			img.data[o] = v
			img.data[o + 1] = v
			img.data[o + 2] = v
			img.data[o + 3] = if inside { u8(255) } else { u8(0) }
		}
	}
	return img
}

fn (mut s Setup) run() ! {
	cam := s.commands.spawn(camera.Camera2d{})
		.insert(camera.Camera{ clear_color: camera.clear_custom(color.color_black) })
		.insert(render.Hdr{})
		.insert(
		// 1. Using a tonemapper that desaturates to white is recommended
		render.Tonemapping.tony_mc_mapface)
		.insert(
		// 2. Enable bloom for the camera
		post_process.Bloom.natural())
		.insert(
		// Optional: bloom causes gradients which cause banding
		render.DebandDither.enabled)
		.id()
	s.probe.get_mut().camera = cam

	// Sprite
	s.commands.spawn(sprite.Sprite{
		image:       s.images.get_mut().add(disc_image())
		// 3. Put something bright in a dark environment to see the effect
		color:       color.srgb(5, 5, 5)
		custom_size: math.Vec2{160, 160}
	})

	// Circle mesh
	s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(mesh.circle(shape.Circle{ radius: 100 },
		mesh.CircleMeshOptions{}))})
		.insert(sprite_render.MeshMaterial2d{s.materials.get_mut().add(sprite_render.ColorMaterial{
			color: color.srgb(7.5, 0, 7.5)
		})})
		.insert(transform.from_xyz(-200, 0, 0))

	// Hexagon mesh
	s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(mesh.regular_polygon(shape.regular_polygon(100,
		6)))})
		.insert(sprite_render.MeshMaterial2d{s.materials.get_mut().add(sprite_render.ColorMaterial{
			color: color.srgb(6.25, 9.4, 9.1)
		})})
		.insert(transform.from_xyz(200, 0, 0))
}

// next_tonemap is Bevy's `next_tonemap`.
fn next_tonemap(t render.Tonemapping) render.Tonemapping {
	return match t {
		.linear { render.Tonemapping.aces_fitted }
		.aces_fitted { .agx }
		.agx { .blender_filmic }
		.blender_filmic { .reinhard }
		.reinhard { .reinhard_luminance }
		.reinhard_luminance { .somewhat_boring_display_transform }
		.somewhat_boring_display_transform { .tony_mc_mapface }
		.tony_mc_mapface { .khronos_pbr_neutral }
		.none, .khronos_pbr_neutral { .linear }
	}
}

struct TonemappingItem {
	tonemapping &render.Tonemapping
}

struct BloomItem {
	bloom &post_process.Bloom
}

// UpdateBloomSettings is Bevy's `update_bloom_settings`.
struct UpdateBloomSettings {
	clock ecs.Res[vtime.Time[vtime.Empty]]
	keys  ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	commands    ecs.Commands
	probe       ecs.ResMut[Probe]
	bloom       ecs.Query[BloomItem]
	tonemapping ecs.Query[TonemappingItem]
}

fn clamp(v f32, lo f32, hi f32) f32 {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}

// axis is +1 while `up` is held, -1 while `down` is, 0 otherwise.
fn axis(k &input.ButtonInput[input.KeyCode], up input.KeyCode, down input.KeyCode) f32 {
	mut v := f32(0)
	if k.pressed(up) {
		v += 1
	}
	if k.pressed(down) {
		v -= 1
	}
	return v
}

fn (mut s UpdateBloomSettings) run() ! {
	if !sdl.interactive() {
		return
	}
	k := s.keys.get()
	cam := s.probe.get().camera
	mut text := 'Bloom: Off (Toggle: Space)'
	mut found := false
	for item in s.bloom.iter() {
		b := item.bloom
		found = true
		if k.just_pressed(.space) {
			s.commands.entity(cam).remove[post_process.Bloom]()
			break
		}
		dt := s.clock.get().delta_secs()
		mode := if k.pressed(.key_g) {
			post_process.BloomCompositeMode.additive
		} else if k.pressed(.key_t) {
			post_process.BloomCompositeMode.energy_conserving
		} else {
			b.composite_mode
		}
		next := post_process.Bloom{
			enabled:                       true
			intensity:                     clamp(b.intensity + axis(k, .key_q, .key_a) * dt / 10, 0, 1)
			low_frequency_boost:           clamp(b.low_frequency_boost + axis(k, .key_w, .key_s) * dt / 10, 0, 1)
			low_frequency_boost_curvature: clamp(b.low_frequency_boost_curvature + axis(k, .key_e, .key_d) * dt / 10, 0, 1)
			// Bevy lets this reach 0, where its blend curve divides by zero.
			high_pass_frequency:           clamp(b.high_pass_frequency + axis(k, .key_r, .key_f) * dt / 10, 0.01, 1)
			composite_mode:                mode
			prefilter:                     post_process.BloomPrefilter{
				threshold:          f32(stdmath.max(b.prefilter.threshold + axis(k, .key_y, .key_h) * dt, 0))
				threshold_softness: clamp(b.prefilter.threshold_softness + axis(k, .key_u, .key_j) * dt / 10, 0, 1)
			}
			max_mip_dimension:             b.max_mip_dimension
			scale:                         math.Vec2{clamp(b.scale.x + axis(k, .key_i, .key_k) * dt * 2, 0, 8), b.scale.y}
		}
		if next != *b {
			s.commands.entity(cam).insert(next)
		}
		mode_name := if next.composite_mode == .additive { 'Additive' } else { 'Energy-conserving' }
		text = 'Bloom (Toggle: Space)  (Q/A) Intensity: ${next.intensity:.2f}  (W/S) Low-frequency boost: ${next.low_frequency_boost:.2f}  (E/D) Low-frequency boost curvature: ${next.low_frequency_boost_curvature:.2f}  (R/F) High-pass frequency: ${next.high_pass_frequency:.2f}  (T/G) Mode: ${mode_name}  (Y/H) Threshold: ${next.prefilter.threshold:.2f}  (U/J) Threshold softness: ${next.prefilter.threshold_softness:.2f}  (I/K) Horizontal Scale: ${next.scale.x:.2f}'
	}
	if !found && k.just_pressed(.space) {
		s.commands.entity(cam).insert(post_process.Bloom.natural())
	}
	for item in s.tonemapping.iter() {
		text += '  (O) Tonemapping: ${*item.tonemapping}'
		if k.just_pressed(.key_o) {
			s.commands.entity(cam).insert(next_tonemap(*item.tonemapping))
		}
	}
	if text != s.probe.get().shown {
		s.probe.get_mut().shown = text
		println(text)
	}
}

// SelfCheck captures the scene with bloom, then without.
struct SelfCheck {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.Res[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s SelfCheck) run() ! {
	if sdl.interactive() {
		return
	}
	cam := s.probe.get().camera
	match s.frames.get().count {
		10 { s.commands.spawn(render.Screenshot{ path: capture_path('bloom') }) }
		12 { s.commands.entity(cam).remove[post_process.Bloom]() }
		18 { s.commands.spawn(render.Screenshot{ path: capture_path('off') }) }
		22 { s.exit.write(app.AppExit.success()) }
		else {}
	}
}

// at is the capture's pixel at a world position (the camera is at the
// origin, one world unit a logical pixel).
fn at(img &image.Image, x f32, y f32) [4]u8 {
	u := (x + f32(win_w) / 2) / f32(win_w)
	v := (f32(win_h) / 2 - y) / f32(win_h)
	return img.pixel_rgba8(u32(u * f32(img.width)), u32(v * f32(img.height)))
}

fn sum(p [4]u8) int {
	return int(p[0]) + int(p[1]) + int(p[2])
}

fn check() ! {
	bloom := image.decode(os.read_bytes(capture_path('bloom'))!, .png, false)!
	off := image.decode(os.read_bytes(capture_path('off'))!, .png, false)!
	// The shapes themselves are bright in both captures.
	for name, x in {
		'circle':  f32(-200)
		'sprite':  f32(0)
		'hexagon': f32(200)
	} {
		for label, img in {
			'with bloom':    &bloom
			'without bloom': &off
		} {
			p := at(img, x, -40)
			if sum(p) < 450 {
				return error('the ${name} is ${p} ${label}, want it bright')
			}
		}
	}
	// 25 pixels above each shape the background is black without bloom and
	// takes the shape's colour with it: magenta, white, pale cyan.
	above_circle := at(&bloom, -200, 125)
	above_sprite := at(&bloom, 0, 105)
	above_hexagon := at(&bloom, 200, 125)
	println('bloom_2d: glow above the circle ${above_circle}, the sprite ${above_sprite}, the hexagon ${above_hexagon}')
	for name, pos in {
		'circle':  [f32(-200), 125]
		'sprite':  [f32(0), 105]
		'hexagon': [f32(200), 125]
	} {
		p := at(&off, pos[0], pos[1])
		if sum(p) > 12 {
			return error('the background above the ${name} is ${p} without bloom, want black')
		}
	}
	if int(above_circle[0]) < 40 || int(above_circle[2]) < 40
		|| int(above_circle[1]) * 2 > int(above_circle[0]) {
		return error('no magenta glow above the circle: ${above_circle}')
	}
	if sum(above_sprite) < 60 {
		return error('no glow above the sprite: ${above_sprite}')
	}
	if int(above_hexagon[1]) < 40 || int(above_hexagon[2]) < 40 {
		return error('no pale glow above the hexagon: ${above_hexagon}')
	}
	// Far from every shape the glow has faded.
	corner := at(&bloom, -310, -230)
	if sum(corner) > sum(above_circle) {
		return error('the corner ${corner} glows more than beside the circle ${above_circle}')
	}
}
