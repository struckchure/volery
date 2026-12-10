// bloom_3d (Bevy's `examples/3d/bloom_3d.rs`): bloom post-processing with
// HDR and emissive materials: a field of bouncing spheres, some of them
// very bright, in a dark scene.
//
// Keys as Bevy's: Space toggles bloom, Q/A intensity, W/S low-frequency
// boost, E/D its curvature, R/F high-pass frequency, T/G energy-conserving /
// additive, Y/H threshold, U/J threshold softness, I/K horizontal scale.
//
// Simplified from Bevy: the settings are printed to the terminal when they
// change instead of shown as on-screen text.
//
// Bounded run: the spheres stand still, and it captures the scene without
// bloom and with the natural, old-school, screen-blur and anamorphic
// settings. It checks that natural bloom spreads light around the bright
// spheres, that additive bloom darkens nothing, that the screen blur removes
// the sharp edges, and that the anamorphic bloom is stretched sideways.
import math as stdmath
import os
import time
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
import volery.pkg.pbr
import volery.pkg.post_process
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const capture_dir = 'build/bloom_3d'

const captures = ['natural', 'off', 'old_school', 'screen_blur', 'anamorphic']

// sphere_kinds is the material of each sphere, row x = -5..4, column
// z = -5..4: the values Bevy's example gets from hashing `(x, z)` with
// Rust's `DefaultHasher` (`(hash + 3) % 6`), so the layout is Bevy's.
const sphere_kinds = ['2312032350', '2100345012', '1402423511', '3542315514', '0252035251', '5201240205',
	'5524105020', '0435511231', '3200315044', '2544543220']

struct Bouncing {}

struct Probe {
mut:
	camera ecs.Entity
	shown  string
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in captures {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'bloom_3d'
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
		.insert_resource(Probe{})
	if !sdl.interactive() {
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
	}
	a.add_systems(app.startup, ecs.system(SetupScene{}))
		.add_systems(app.update, ecs.system(UpdateBloomSettings{}))
		.add_systems(app.update, ecs.system(BounceSpheres{}))
		.add_systems(app.update, ecs.system(SelfCheck{}))
	if a.run().is_error() {
		eprintln('bloom_3d exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('bloom_3d: ${err}')
		exit(1)
	}
	println('BLOOM_3D_PASS: natural bloom glows, additive darkens nothing, screen blur blurs, anamorphic stretches sideways')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

struct SetupScene {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
}

fn (mut s SetupScene) run() ! {
	cam := s.commands.spawn(camera.Camera3d{})
		.insert(camera.Camera{ clear_color: camera.clear_custom(color.color_black) })
		.insert(render.Hdr{})
		.insert(
		// 1. Using a tonemapper that desaturates to white is recommended
		render.Tonemapping.tony_mc_mapface)
		.insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{}, math.vec3_y))
		.insert(
		// 2. Enable bloom for the camera
		post_process.Bloom.natural())
		.id()
	s.probe.get_mut().camera = cam

	mut materials := s.materials.get_mut()
	// 3. Put something bright in a dark environment to see the effect.
	// (The emissive alpha is Bevy's `emissive_exposure_weight`, 0.)
	material_emissive1 := materials.add(pbr.StandardMaterial{
		emissive: color.LinearRgba{0, 0, 150, 0}
	})
	material_emissive2 := materials.add(pbr.StandardMaterial{
		emissive: color.LinearRgba{1000, 1000, 1000, 0}
	})
	material_emissive3 := materials.add(pbr.StandardMaterial{
		emissive: color.LinearRgba{50, 0, 0, 0}
	})
	material_non_emissive := materials.add(pbr.StandardMaterial{
		base_color: color.color_black
	})

	// Bevy uses an icosphere; Volery's sphere mesh is a UV sphere.
	sphere := s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 0.4 }, mesh.SphereMeshOptions{}))

	for x in -5 .. 5 {
		for z in -5 .. 5 {
			material, scale := match sphere_kinds[x + 5][z + 5] {
				`0` { material_emissive1, f32(0.5) }
				`1` { material_emissive2, f32(0.1) }
				`2` { material_emissive3, f32(1.0) }
				else { material_non_emissive, f32(1.5) }
			}
			s.commands.spawn(mesh.Mesh3d{sphere})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{material})
				.insert(transform.from_xyz(f32(x) * 2, 0, f32(z) * 2).with_scale(math.Vec3{scale, scale, scale}))
				.insert(Bouncing{})
		}
	}
}

struct BloomItem {
	bloom &post_process.Bloom
}

// UpdateBloomSettings is Bevy's `update_bloom_settings`.
struct UpdateBloomSettings {
	clock ecs.Res[vtime.Time[vtime.Empty]]
	keys  ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	commands ecs.Commands
	probe    ecs.ResMut[Probe]
	bloom    ecs.Query[BloomItem]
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
	if text != s.probe.get().shown {
		s.probe.get_mut().shown = text
		println(text)
	}
}

struct BouncingItem {
	_ ecs.With[Bouncing]
mut:
	tf &transform.Transform
}

// BounceSpheres is Bevy's `bounce_spheres`. A bounded run keeps the time at
// zero, so that every capture shows the same scene.
struct BounceSpheres {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	spheres ecs.Query[BouncingItem]
}

fn (mut s BounceSpheres) run() ! {
	t := if sdl.interactive() { s.clock.get().elapsed_secs() } else { f32(0) }
	for mut item in s.spheres.iter_mut() {
		item.tf.translation.y = f32(stdmath.sin(item.tf.translation.x + item.tf.translation.z + t))
	}
}

// SelfCheck captures the scene under each bloom setting.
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
		10 { s.commands.spawn(render.Screenshot{ path: capture_path('natural') }) }
		12 { s.commands.entity(cam).remove[post_process.Bloom]() }
		18 { s.commands.spawn(render.Screenshot{ path: capture_path('off') }) }
		20 { s.commands.entity(cam).insert(post_process.Bloom.old_school()) }
		26 { s.commands.spawn(render.Screenshot{ path: capture_path('old_school') }) }
		28 { s.commands.entity(cam).insert(post_process.Bloom.screen_blur()) }
		34 { s.commands.spawn(render.Screenshot{ path: capture_path('screen_blur') }) }
		36 { s.commands.entity(cam).insert(post_process.Bloom.anamorphic()) }
		42 { s.commands.spawn(render.Screenshot{ path: capture_path('anamorphic') }) }
		46 { s.exit.write(app.AppExit.success()) }
		else {}
	}
}

// lumas is the capture's Rec. 709 luma, row by row.
fn lumas(name string) !([]f64, int, int) {
	img := image.decode(os.read_bytes(capture_path(name))!, .png, false)!
	mut out := []f64{cap: int(img.width * img.height)}
	for y in 0 .. img.height {
		for x in 0 .. img.width {
			p := img.pixel_rgba8(x, y)
			out << 0.2126 * f64(p[0]) + 0.7152 * f64(p[1]) + 0.0722 * f64(p[2])
		}
	}
	return out, int(img.width), int(img.height)
}

// sharpness is the 99.9th percentile of the luma steps between neighbours.
fn sharpness(l []f64, w int, h int) f64 {
	mut steps := []f64{cap: l.len}
	for y in 0 .. h - 1 {
		for x in 0 .. w - 1 {
			steps << stdmath.abs(l[y * w + x] - l[y * w + x + 1])
		}
	}
	steps.sort()
	return steps[steps.len * 999 / 1000]
}

// stretch compares the glow's slopes on the dark background (where the
// scene without bloom, `base`, is black): the sum of the luma steps down a
// column over the sum of those along a row. A round glow gives about 1; one
// stretched sideways changes slowly along a row, so more.
fn stretch(l []f64, base []f64, w int, h int) f64 {
	mut gx := f64(0)
	mut gy := f64(0)
	for y in 0 .. h - 1 {
		for x in 0 .. w - 1 {
			i := y * w + x
			if base[i] > 4 || base[i + 1] > 4 || base[i + w] > 4 {
				continue
			}
			gx += stdmath.abs(l[i] - l[i + 1])
			gy += stdmath.abs(l[i] - l[i + w])
		}
	}
	return gy / gx
}

fn check() ! {
	off, w, h := lumas('off')!
	natural, _, _ := lumas('natural')!
	old_school, _, _ := lumas('old_school')!
	screen_blur, _, _ := lumas('screen_blur')!
	anamorphic, _, _ := lumas('anamorphic')!
	total := w * h
	// Natural: light spreads onto the dark surroundings of the bright spheres.
	mut glow := 0
	for i in 0 .. total {
		if natural[i] > off[i] + 6 {
			glow++
		}
	}
	// Old school is additive: brighter in places, darker nowhere.
	mut brighter := 0
	mut darker := 0
	for i in 0 .. total {
		if old_school[i] > off[i] + 6 {
			brighter++
		} else if old_school[i] < off[i] - 6 {
			darker++
		}
	}
	sharp_off := sharpness(off, w, h)
	sharp_blur := sharpness(screen_blur, w, h)
	stretch_natural := stretch(natural, off, w, h)
	stretch_anamorphic := stretch(anamorphic, off, w, h)
	println('bloom_3d: natural glow ${glow} of ${total} px; old school +${brighter} -${darker} px; sharpness ${sharp_off:.1f} -> ${sharp_blur:.1f}; stretch ${stretch_natural:.2f} -> ${stretch_anamorphic:.2f}')
	if glow < total / 50 {
		return error('natural bloom brightened only ${glow} of ${total} pixels')
	}
	if brighter < total / 200 || darker > 0 {
		return error('old-school (additive) bloom: ${brighter} pixels brighter, ${darker} darker')
	}
	if sharp_blur > sharp_off * 0.5 {
		return error('screen blur left the edges sharp (${sharp_off:.1f} -> ${sharp_blur:.1f})')
	}
	if stretch_anamorphic < stretch_natural * 1.15 {
		return error('anamorphic bloom is not stretched sideways (${stretch_natural:.2f} -> ${stretch_anamorphic:.2f})')
	}
}
