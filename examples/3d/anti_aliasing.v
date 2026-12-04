// anti_aliasing (Bevy's `examples/3d/anti_aliasing.rs`): compares the
// anti-aliasing techniques, on an HDR camera with distance fog over a floor,
// five textured cubes and a shadowed directional light. Keys as in Bevy:
// 1 no AA, 2 MSAA (Q/W/E: 2, 4, 8 samples), 3 FXAA, 4 SMAA (Q/W/E/R: low,
// medium, high, ultra), 5 TAA; 0 toggles contrast adaptive sharpening
// (-/+ strength, D denoising); O toggles an orthographic projection.
// Without a window (the self-check) it captures the scene without
// anti-aliasing, then with each technique, and checks each: the image
// changes only along the edges (TAA also filters texture and shadow
// aliasing, softly), nothing changes strongly away from the edges, and the
// edges' steps soften; sharpening steepens them again. For TAA's reprojection, one cube also slides across
// the floor: a frame with TAA is compared with the same frame without.
// Simplified from Bevy: a sphere, a torus and a thin post stand in for the
// FlightHelmet glTF scene, a global ambient light for the environment map
// (KTX2 waits for Phase 13), the menu prints to stdout instead of a text
// node, and FXAA has no sensitivity settings (Volery's `Fxaa` has none).
import math as stdmath
import os
import volery
import volery.pkg.anti_alias
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment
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

const capture_dir = 'build/anti_aliasing'

enum AaMethod {
	off
	msaa
	fxaa
	smaa
	taa
}

// AaState is the camera's anti-aliasing settings (Bevy's example keeps
// them in the camera's components; a resource keeps the menu simple).
struct AaState {
mut:
	camera       ecs.Entity
	method       AaMethod
	msaa         render.Msaa           = .sample4
	smaa         anti_alias.SmaaPreset = .high
	orthographic bool
	// ortho_applied is the projection the camera has (Bevy's
	// `modify_projection` replaces it only on O).
	ortho_applied bool
	// taa_applied: Bevy's `modify_aa` inserts `TemporalAntiAliasing` only
	// when the camera has none, keeping its history.
	taa_applied bool
	// slide is the sliding cube's frame (-1 at rest): the self-check's
	// moving shots set it, so two shots see the same positions.
	slide int = -1
	// Bevy's camera starts with `ContrastAdaptiveSharpening{enabled: false}`.
	cas     anti_alias.ContrastAdaptiveSharpening = anti_alias.ContrastAdaptiveSharpening{
		enabled: false
	}
	changed bool = true
}

// One self-check capture: a method with its settings.
struct Shot {
	name   string
	method AaMethod
	msaa   render.Msaa           = .sample4
	smaa   anti_alias.SmaaPreset = .high
	ortho  bool
	// frames is how long the shot runs before its capture: TAA's history
	// needs about 1 / MIN_HISTORY_BLEND_RATE frames to converge.
	frames int = 8
	// moving slides the first cube during the shot.
	moving bool
	// cas turns contrast adaptive sharpening on (Bevy's defaults).
	cas bool
}

const shots = [
	Shot{
		name:   'off'
		method: .off
	},
	Shot{
		name:   'msaa4'
		method: .msaa
	},
	Shot{
		name:   'fxaa'
		method: .fxaa
	},
	Shot{
		name:   'smaa_low'
		method: .smaa
		smaa:   .low
	},
	Shot{
		name:   'smaa_medium'
		method: .smaa
		smaa:   .medium
	},
	Shot{
		name:   'smaa_high'
		method: .smaa
		smaa:   .high
	},
	Shot{
		name:   'smaa_ultra'
		method: .smaa
		smaa:   .ultra
	},
	Shot{
		name:   'taa'
		method: .taa
		frames: 80
	},
	Shot{
		name:   'cas'
		method: .off
		cas:    true
	},
	Shot{
		name:   'taa_cas'
		method: .taa
		cas:    true
		frames: 80
	},
	Shot{
		name:   'off_moving'
		method: .off
		moving: true
		frames: 40
	},
	Shot{
		name:   'taa_moving'
		method: .taa
		moving: true
		frames: 40
	},
	Shot{
		name:   'ortho_off'
		method: .off
		ortho:  true
	},
	Shot{
		name:   'ortho_smaa'
		method: .smaa
		ortho:  true
	},
	Shot{
		name:   'ortho_taa'
		method: .taa
		ortho:  true
		frames: 80
	},
	Shot{
		name:   'perspective_again'
		method: .off
	},
]!

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for s in shots {
		os.rm(capture_path(s.name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'anti_aliasing'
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
		.insert_resource(light.GlobalAmbientLight{ brightness: 1500 })
		.insert_resource(AaState{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(ModifyAa{}))
		.add_systems(app.update, ecs.system(SelfCheck{}).after(ecs.system_set[ModifyAa]()))
		.add_systems(
		// The settings and the cube follow the frame's shot in that frame,
		// so every run (and backend) captures the same frames.
		app.update, ecs.system(ApplyAa{}).after(ecs.system_set[SelfCheck]()))
		.add_systems(app.update, ecs.system(Slide{}).after(ecs.system_set[SelfCheck]()))
	if a.run().is_error() {
		eprintln('anti_aliasing exited with an application error')
		exit(1)
	}
	if sdl.interactive() || ci_recipe() {
		return
	}
	check() or {
		eprintln('anti_aliasing: ${err}')
		exit(1)
	}
	println('ANTI_ALIASING_PASS: every method softens the edges and leaves the rest')
}

// ci_recipe reports a screenshot-recipe run (examples/ci), which captures
// the default state itself.
fn ci_recipe() bool {
	return os.getenv('CI_TESTING_CONFIG') != ''
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// uv_debug_texture is Bevy's colourful 8x8 test pattern.
fn uv_debug_texture() image.Image {
	palette := [[u8(255), 102, 159], [u8(255), 159, 102], [u8(236), 255, 102], [u8(121), 255, 102],
		[u8(102), 255, 198], [u8(102), 198, 255], [u8(121), 102, 255], [u8(236), 102, 255]]
	mut img := image.Image.new(8, 8, .rgba8_unorm_srgb)
	for y in 0 .. 8 {
		for x in 0 .. 8 {
			c := palette[(x + 8 - y) % 8]
			o := (y * 8 + x) * 4
			img.data[o] = c[0]
			img.data[o + 1] = c[1]
			img.data[o + 2] = c[2]
			img.data[o + 3] = 255
		}
	}
	return img
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	images    ecs.ResMut[asset.Assets[image.Image]]
	state     ecs.ResMut[AaState]
}

fn (mut s Setup) run() ! {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	// Plane
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{10, 10}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb(0.1, 0.2, 0.1)
		})})
	cube_material := materials.add(pbr.StandardMaterial{
		base_color_texture: pbr.MaterialTexture{
			handle: s.images.get_mut().add(uv_debug_texture())
		}
	})
	// Cubes
	cube := meshes.add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.125, 0.125, 0.125}
	}))
	for i in 0 .. 5 {
		c := s.commands.spawn(mesh.Mesh3d{cube})
		c.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{cube_material})
		c.insert(transform.from_xyz(f32(i) * 0.25 - 1.0, 0.125, -f32(i) * 0.5))
		if i == 0 {
			c.insert(Sliding{})
		}
	}
	// Stand-ins for the Flight Helmet: a metal sphere, a torus and a thin post.
	metal := materials.add(pbr.StandardMaterial{
		base_color:           color.srgb(0.8, 0.7, 0.5)
		metallic:             1
		perceptual_roughness: 0.3
	})
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.sphere(shape.Sphere{ radius: 0.15 },
		mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{metal})
		.insert(transform.from_xyz(0, 0.15, 0))
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.torus(shape.Torus{
		minor_radius: 0.02
		major_radius: 0.2
	}, mesh.TorusMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb(0.7, 0.1, 0.1)
		})})
		.insert(transform.from_xyz(0, 0.35, 0).with_rotation(math.quat_from_rotation_x(1.1)))
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.006, 0.3, 0.006}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb(0.9, 0.9, 0.9)
		})})
		.insert(transform.from_xyz(0.3, 0.3, -0.2).with_rotation(math.quat_from_rotation_z(0.3)))
	// Light
	s.commands.spawn(light.DirectionalLight{
		illuminance:         20000 // Bevy's FULL_DAYLIGHT lux
		shadow_maps_enabled: true
	})
		.insert(transform.Transform{
			rotation: math.quat_from_euler(.zyx, 0, f32(stdmath.pi) * -0.15, f32(stdmath.pi) * -0.15)
		})
		.insert(light.CascadeShadowConfig{
			maximum_distance:        3
			first_cascade_far_bound: 0.9
		})
	// Camera
	cam := s.commands.spawn(camera.Camera3d{})
	cam.insert(render.Hdr{})
	cam.insert(transform.from_xyz(0.7, 0.7, 1.0).looking_at(math.Vec3{0, 0.3, 0}, math.vec3_y))
	cam.insert(environment.DistanceFog{
		color:   color.srgb_u8(43, 44, 47)
		falloff: .linear
		start:   1
		end:     4
	})
	mut st := s.state.get_mut()
	st.camera = cam.id()
	st.method = .off
	st.changed = true
}

// ModifyAa reads Bevy's keys, and the screenshot recipe's
// `Custom("<method>")` events (off, msaa, fxaa, smaa, taa, cas).
struct ModifyAa {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	ci    ecs.MessageReader[ci_testing.CiTestingCustomEvent]
	state ecs.ResMut[AaState]
}

fn (mut s ModifyAa) run() ! {
	k := s.keys.get()
	mut st := s.state.get_mut()
	before := *st
	for e in s.ci.read() {
		match e.text {
			'off' { st.method = .off }
			'msaa' { st.method = .msaa }
			'fxaa' { st.method = .fxaa }
			'smaa' { st.method = .smaa }
			'taa' { st.method = .taa }
			'cas' { st.cas.enabled = !st.cas.enabled }
			else {}
		}
	}
	if k.just_pressed(.digit1) {
		st.method = .off
	}
	if k.just_pressed(.digit2) && st.method != .msaa {
		st.method = .msaa
		st.msaa = .sample4
	}
	if k.just_pressed(.digit3) {
		st.method = .fxaa
	}
	if k.just_pressed(.digit4) {
		st.method = .smaa
	}
	if k.just_pressed(.digit5) {
		st.method = .taa
	}
	match st.method {
		.msaa {
			if k.just_pressed(.key_q) {
				st.msaa = .sample2
			}
			if k.just_pressed(.key_w) {
				st.msaa = .sample4
			}
			if k.just_pressed(.key_e) {
				st.msaa = .sample8
			}
		}
		.smaa {
			if k.just_pressed(.key_q) {
				st.smaa = .low
			}
			if k.just_pressed(.key_w) {
				st.smaa = .medium
			}
			if k.just_pressed(.key_e) {
				st.smaa = .high
			}
			if k.just_pressed(.key_r) {
				st.smaa = .ultra
			}
		}
		else {}
	}
	// Bevy's `modify_sharpening`.
	if k.just_pressed(.digit0) {
		st.cas.enabled = !st.cas.enabled
	}
	if st.cas.enabled {
		if k.just_pressed(.minus) {
			st.cas.sharpening_strength = f32(stdmath.clamp(st.cas.sharpening_strength - 0.1,
				0, 1))
		}
		if k.just_pressed(.equal) {
			st.cas.sharpening_strength = f32(stdmath.clamp(st.cas.sharpening_strength + 0.1,
				0, 1))
		}
		if k.just_pressed(.key_d) {
			st.cas.denoise = !st.cas.denoise
		}
	}
	if k.just_pressed(.key_o) {
		st.orthographic = !st.orthographic
	}
	if st.method != before.method || st.msaa != before.msaa || st.smaa != before.smaa
		|| st.orthographic != before.orthographic || st.cas != before.cas {
		st.changed = true
	}
}

// SelfCheck steps through `shots` without a window and captures each.
struct SelfCheck {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	state    ecs.ResMut[AaState]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s SelfCheck) run() ! {
	if sdl.interactive() || ci_recipe() {
		return
	}
	// Find the shot of frame n: each runs its frames, then captures.
	mut n := int(s.frames.get().count)
	mut i := 0
	for i < shots.len && n >= shots[i].frames {
		n -= shots[i].frames
		i++
	}
	if i >= shots.len {
		s.exit.write(app.AppExit.success())
		return
	}
	shot := shots[i]
	mut st := s.state.get_mut()
	if n == 0 {
		st.method = shot.method
		st.msaa = shot.msaa
		st.smaa = shot.smaa
		st.orthographic = shot.ortho
		st.cas = anti_alias.ContrastAdaptiveSharpening{
			enabled: shot.cas
		}
		st.changed = true
	}
	st.slide = if shot.moving { n } else { -1 }
	if n == shot.frames - 1 {
		s.commands.spawn(render.Screenshot{ path: capture_path(shot.name) })
	}
}

// Sliding marks the cube the moving shots slide.
struct Sliding {}

struct SlidingItem {
	marker ecs.With[Sliding]
mut:
	tf &transform.Transform
}

// Slide places the sliding cube at its frame's position: 4 mm a frame
// (about 3 pixels) along x.
struct Slide {
	state ecs.Res[AaState]
mut:
	q ecs.Query[SlidingItem]
}

fn (mut s Slide) run() ! {
	slide := s.state.get().slide
	x := if slide < 0 { f32(-1) } else { -1 + 0.004 * f32(slide) }
	for mut item in s.q.iter_mut() {
		if item.tf.translation.x != x {
			item.tf.translation.x = x
		}
	}
}

// ApplyAa writes the settings into the camera's components, removing the
// other methods' as Bevy's `modify_aa` does, and prints the menu (Bevy's
// `update_ui`).
struct ApplyAa {
mut:
	commands ecs.Commands
	state    ecs.ResMut[AaState]
}

fn (mut s ApplyAa) run() ! {
	mut st := s.state.get_mut()
	if !st.changed {
		return
	}
	st.changed = false
	mut cam := s.commands.entity(st.camera)
	cam.remove[anti_alias.Fxaa]()
	cam.remove[anti_alias.Smaa]()
	if st.method != .taa && st.taa_applied {
		st.taa_applied = false
		// Bevy's `TaaComponents`.
		cam.remove[anti_alias.TemporalAntiAliasing]()
		cam.remove[camera.TemporalJitter]()
		cam.remove[camera.MipBias]()
		cam.remove[environment.DepthPrepass]()
		cam.remove[environment.MotionVectorPrepass]()
	}
	cam.insert(if st.method == .msaa { st.msaa } else { render.Msaa.off })
	cam.insert(st.cas)
	match st.method {
		.fxaa { cam.insert(anti_alias.Fxaa{ enabled: true }) }
		.smaa { cam.insert(anti_alias.Smaa{ preset: st.smaa }) }
		.taa {
			if !st.taa_applied {
				st.taa_applied = true
				cam.insert(anti_alias.TemporalAntiAliasing{})
			}
		}
		else {}
	}
	if st.orthographic != st.ortho_applied {
		st.ortho_applied = st.orthographic
		cam.insert(if st.orthographic {
			camera.Projection{
				kind:         .orthographic
				orthographic: camera.OrthographicProjection{
					scale: 0.002
				}
			}
		} else {
			camera.Projection{}
		})
	}
	if sdl.interactive() {
		print_menu(st)
	}
}

fn item(label string, key string, on bool) string {
	star := if on { '*' } else { '' }
	return '(${key}) ${star}${label}${star}\n'
}

fn print_menu(st &AaState) {
	mut ui := 'Antialias Method\n'
	ui += item('No AA', '1', st.method == .off)
	ui += item('MSAA', '2', st.method == .msaa)
	ui += item('FXAA', '3', st.method == .fxaa)
	ui += item('SMAA', '4', st.method == .smaa)
	ui += item('TAA', '5', st.method == .taa)
	if st.method == .msaa {
		ui += '\n----------\n\nSample Count\n'
		ui += item('2', 'Q', st.msaa == .sample2)
		ui += item('4', 'W', st.msaa == .sample4)
		ui += item('8', 'E', st.msaa == .sample8)
	}
	if st.method == .smaa {
		ui += '\n----------\n\nQuality\n'
		ui += item('Low', 'Q', st.smaa == .low)
		ui += item('Medium', 'W', st.smaa == .medium)
		ui += item('High', 'E', st.smaa == .high)
		ui += item('Ultra', 'R', st.smaa == .ultra)
	}
	ui += '\n----------\n\n'
	ui += item('Sharpening', '0', st.cas.enabled)
	if st.cas.enabled {
		ui += '(-/+) Strength: ${st.cas.sharpening_strength:.1f}\n'
		ui += item('Denoising', 'D', st.cas.denoise)
	}
	ui += '\n----------\n\n'
	ui += item('Orthographic', 'O', st.orthographic)
	println(ui)
}

fn luma(p [4]u8) f64 {
	return 0.2126 * f64(p[0]) + 0.7152 * f64(p[1]) + 0.0722 * f64(p[2])
}

fn load(name string) !image.Image {
	return image.decode(os.read_bytes(capture_path(name))!, .png, false)!
}

// Stats compares a capture with the capture without anti-aliasing.
struct Stats {
	// changed is the fraction of pixels whose luma moved by more than 4.
	changed f64
	// changed_off_edge is the fraction of changed pixels more than two
	// pixels away from an edge of the reference (a luma step above 24).
	changed_off_edge f64
	// strong_off_edge is the fraction of pixels more than two pixels from
	// an edge whose luma moved by more than 24: ghosts, not filtering.
	strong_off_edge f64
	// roughness is the mean squared luma step between neighbours over the
	// reference's edge pixels, relative to the reference's: below 1 when
	// the edges' staircase softens.
	roughness f64
}

fn compare(off &image.Image, img &image.Image) Stats {
	w := int(off.width)
	h := int(off.height)
	mut edge := []bool{len: w * h}
	for y in 0 .. h - 1 {
		for x in 0 .. w - 1 {
			l := luma(off.pixel_rgba8(u32(x), u32(y)))
			if stdmath.abs(l - luma(off.pixel_rgba8(u32(x + 1), u32(y)))) > 24
				|| stdmath.abs(l - luma(off.pixel_rgba8(u32(x), u32(y + 1)))) > 24 {
				edge[y * w + x] = true
			}
		}
	}
	mut near_edge := []bool{len: w * h}
	for y in 0 .. h {
		for x in 0 .. w {
			if !edge[y * w + x] {
				continue
			}
			for dy in -2 .. 4 {
				for dx in -2 .. 4 {
					if x + dx >= 0 && x + dx < w && y + dy >= 0 && y + dy < h {
						near_edge[(y + dy) * w + x + dx] = true
					}
				}
			}
		}
	}
	mut changed := 0
	mut off_edge := 0
	mut strong := 0
	mut rough_off := 0.0
	mut rough_img := 0.0
	for y in 0 .. h - 1 {
		for x in 0 .. w - 1 {
			a := luma(off.pixel_rgba8(u32(x), u32(y)))
			b := luma(img.pixel_rgba8(u32(x), u32(y)))
			if stdmath.abs(a - b) > 4 {
				changed++
				if !near_edge[y * w + x] {
					off_edge++
					if stdmath.abs(a - b) > 24 {
						strong++
					}
				}
			}
			if edge[y * w + x] {
				ar := a - luma(off.pixel_rgba8(u32(x + 1), u32(y)))
				ad := a - luma(off.pixel_rgba8(u32(x), u32(y + 1)))
				br := b - luma(img.pixel_rgba8(u32(x + 1), u32(y)))
				bd := b - luma(img.pixel_rgba8(u32(x), u32(y + 1)))
				rough_off += ar * ar + ad * ad
				rough_img += br * br + bd * bd
			}
		}
	}
	return Stats{
		changed:          f64(changed) / f64(w * h)
		changed_off_edge: if changed == 0 { 0.0 } else { f64(off_edge) / f64(changed) }
		strong_off_edge:  f64(strong) / f64(w * h)
		roughness:        rough_img / rough_off
	}
}

fn check() ! {
	off := load('off')!
	// Back from orthographic, the perspective frame is the first one.
	again := load('perspective_again')!
	if again.data != off.data {
		return error('the perspective frame changed after the orthographic toggle')
	}
	ortho_off := load('ortho_off')!
	off_moving := load('off_moving')!
	for shot in shots[1..] {
		if shot.name in ['ortho_off', 'perspective_again', 'off_moving'] || shot.cas {
			continue
		}
		reference := if shot.moving {
			&off_moving
		} else if shot.ortho {
			&ortho_off
		} else {
			&off
		}
		img := load(shot.name)!
		st := compare(reference, &img)
		println('${shot.name}: ${st.changed * 100:.2f}% of pixels changed, ${st.changed_off_edge * 100:.2f}% of them off the edges (${st.strong_off_edge * 100:.3f}% of all strongly), edge roughness ${st.roughness:.3f}')
		if st.changed < 0.001 {
			return error('${shot.name}: nothing changed')
		}
		// TAA also filters the textures' and shadows' aliasing, and
		// resamples a moving surface's history (Catmull-Rom), softly.
		off_edge_limit := if shot.method == .taa { 0.5 } else { 0.1 }
		if st.changed_off_edge > off_edge_limit {
			return error('${shot.name}: ${st.changed_off_edge * 100:.1f}% of the changes are off the edges')
		}
		if st.strong_off_edge > 0.001 {
			return error('${shot.name}: ${st.strong_off_edge * 100:.2f}% of the pixels changed strongly off the edges (ghosting)')
		}
		if st.roughness > 0.9 {
			return error('${shot.name}: the edges did not soften (${st.roughness:.3f})')
		}
	}
	// Sharpening steepens the edges' steps again, and only a little.
	for pair in [['off', 'cas'], ['taa', 'taa_cas']] {
		before := load(pair[0])!
		after := load(pair[1])!
		st := compare(&before, &after)
		println('${pair[1]}: ${st.changed * 100:.2f}% of pixels changed from ${pair[0]}, ${st.strong_off_edge * 100:.3f}% strongly off the edges, edge roughness ${st.roughness:.3f}')
		if st.roughness < 1.02 {
			return error('${pair[1]}: the edges did not sharpen (${st.roughness:.3f})')
		}
		if st.strong_off_edge > 0.001 {
			return error('${pair[1]}: ${st.strong_off_edge * 100:.2f}% of the pixels changed strongly off the edges')
		}
	}
}
