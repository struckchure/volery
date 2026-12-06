module main

import math as stdmath
import os
import volery.pkg.anti_alias
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.image
import volery.pkg.light
import volery.pkg.math
import volery.pkg.pbr
import volery.pkg.post_process
import volery.pkg.render
import volery.pkg.transform

// Quality picks the renderer features the town uses (`FPS_QUALITY`).
//
// `low` is the plain forward look: MSAA 4, the sky colour as the clear
// colour, distance fog and an ambient light. `high` (the default) is what a
// Bevy game would turn on: HDR with TAA and contrast-adaptive sharpening,
// an atmosphere sky, bloom, a vignette, decals for bullet holes and blood,
// and depth of field while aiming. `ultra` adds SSAO, which costs about
// 5 ms at 2560x1440 for soft contact shading in the corners. `FPS_OFF`
// switches single effects off, e.g. `FPS_OFF=dof,vignette`.
//
// Volumetric fog was tried and left out: thin haze over the town cost 6 ms
// (17 ms at 32 steps) at 2560x1440 for little to see, and it took the
// shader that draws the decals out of sokol's default pool (README).
enum Quality {
	low
	high
	ultra
}

// Effects are the switches `high` turns on.
struct Effects {
mut:
	taa      bool
	ssao     bool
	sky      bool
	bloom    bool
	vignette bool
	decals   bool
	dof      bool
}

const effect_names = ['taa', 'ssao', 'sky', 'bloom', 'vignette', 'decals', 'dof']!

fn quality_from_env() Quality {
	return match os.getenv('FPS_QUALITY') {
		'low' { .low }
		'high' { .high }
		'ultra' { .ultra }
		else { default_quality() }
	}
}

// default_quality is `high` on the desktop and `low` on the web, iOS and
// Android: their GLES3 / WebGL2 tier has no compute (no SSAO, no
// atmosphere), and phones and browsers have less to spend on TAA, bloom and
// depth of field at full resolution.
fn default_quality() Quality {
	$if wasm32_emscripten || ios || android {
		return .low
	}
	return .high
}

fn effects_for(q Quality) Effects {
	if q == .low {
		return Effects{}
	}
	off := os.getenv('FPS_OFF').split(',').map(it.trim_space())
	for name in off {
		if name != '' && name !in effect_names {
			eprintln('fps: FPS_OFF: unknown effect `${name}` (${effect_names.join(', ')})')
		}
	}
	mut e := Effects{
		taa:      'taa' !in off
		ssao:     q == .ultra && 'ssao' !in off
		sky:      'sky' !in off
		bloom:    'bloom' !in off
		vignette: 'vignette' !in off
		decals:   'decals' !in off
		dof:      'dof' !in off
	}
	$if volery_gl ? {
		// No compute on macOS GL 4.1: SSAO and the atmosphere are off there
		// (the engine would warn and skip them; the atmosphere would leave
		// the sky black), so the sky colour stays.
		e.ssao = false
		e.sky = false
	}
	return e
}

// Look is the sky and the light balance the effects give.
struct Look {
	// atmosphere draws the sky with `Atmosphere`.
	atmosphere bool
	// light_scale multiplies the ambient light, emissive colours and the
	// muzzle flash: the atmosphere uses real sunlight and a sunny-day
	// exposure (EV100 13 against the default 9.7), so every light but the
	// sun is 2^3.3 brighter to look the same.
	light_scale f32 = 1
	sun_lux     f32 = 9000
	ambient     f32 = 900
	// sun_dir is where the sunlight goes.
	sun_dir math.Vec3 = math.Vec3{-0.55, -1, -0.35}
}

const sunny_ev100 = f32(13)

fn look_for(e Effects) Look {
	if !e.sky {
		return Look{}
	}
	scale := f32(stdmath.pow(2, sunny_ev100 - camera.Exposure{}.ev100))
	return Look{
		atmosphere:  true
		light_scale: scale
		sun_lux:     light.lux_raw_sunlight
		// Bevy lights an atmosphere scene with `AtmosphereEnvironmentMapLight`;
		// here it runs sokol's view pool dry (README), so a sky-blue ambient
		// light stands in.
		ambient:     600 * scale
		// A lower, warmer afternoon sun: longer shadows.
		sun_dir:     math.Vec3{-0.6, -0.55, -0.4}
	}
}

// setup_sky adds the atmosphere.
fn setup_sky(mut w ecs.World, mut g Game) ! {
	if !g.look.atmosphere {
		return
	}
	mut media := asset.Assets[light.ScatteringMedium]{
		store: w.resource[asset.Assets[light.ScatteringMedium]]().store
	}
	earth := media.add(light.ScatteringMedium.earth(256, 256))
	g.medium = media.retain(earth)!
	w.spawn(light.Atmosphere.earth(earth))
}

// setup_camera_effects puts the effects' view components on the camera.
fn setup_camera_effects(mut w ecs.World, g &Game, cam ecs.Entity) ! {
	e := g.fx_on
	if g.quality != .low {
		w.insert(cam, render.Hdr{})!
		w.insert(cam, render.Tonemapping.tony_mc_mapface)!
	}
	if e.taa {
		// TAA requires the depth and motion-vector prepasses (the decals and
		// SSAO read them too) and MSAA off; Bevy pairs it with light
		// contrast-adaptive sharpening.
		w.insert(cam, render.Msaa.off)!
		w.insert(cam, anti_alias.TemporalAntiAliasing{})!
		w.insert(cam, anti_alias.ContrastAdaptiveSharpening{
			sharpening_strength: 0.3
		})!
	} else {
		w.insert(cam, render.Msaa.sample4)!
	}
	if e.decals {
		w.insert(cam, environment.DepthPrepass{})!
	}
	if e.ssao {
		// SSAO needs MSAA off too; without TAA it gets no temporal noise.
		w.insert(cam, render.Msaa.off)!
		w.insert(cam, pbr.ScreenSpaceAmbientOcclusion{})!
	}
	if e.bloom {
		w.insert(cam, post_process.Bloom{
			enabled:   true
			intensity: 0.12
		})!
	}
	if e.vignette {
		w.insert(cam, post_process.Vignette{
			intensity:  0.35
			radius:     0.9
			smoothness: 3
		})!
	}
	if g.look.atmosphere {
		w.insert(cam, pbr.AtmosphereSettings{})!
		w.insert(cam, camera.Exposure{ ev100: sunny_ev100 })!
		w.insert(cam, camera.Camera{
			clear_color: camera.clear_custom(color.color_black)
		})!
		// Haze towards the horizon, close to the atmosphere's colour there.
		w.insert(cam, environment.DistanceFog{
			color:   color.srgb(0.62, 0.72, 0.85)
			falloff: .linear
			start:   70
			end:     380
		})!
	} else {
		w.insert(cam, camera.Camera{
			clear_color: camera.clear_custom(sky_color)
		})!
		w.insert(cam, environment.DistanceFog{
			color:   sky_color
			falloff: .linear
			start:   35
			end:     160
		})!
	}
}

// Decals: bullet holes where shots hit the town and blood under hit zombies
// (Bevy's `ForwardDecal`), on the high quality. Their textures are
// generated here.
const max_holes = 48
const max_blood = 32

struct Decals {
mut:
	hole  asset.StrongHandle[pbr.ExtendedMaterial[pbr.StandardMaterial, pbr.ForwardDecalMaterialExt]]
	blood asset.StrongHandle[pbr.ExtendedMaterial[pbr.StandardMaterial, pbr.ForwardDecalMaterialExt]]
	holes []ecs.Entity
	pools []ecs.Entity
}

fn setup_decals(mut w ecs.World, mut g Game) ! {
	if !g.fx_on.decals {
		return
	}
	mut images := asset.Assets[image.Image]{
		store: w.resource[asset.Assets[image.Image]]().store
	}
	mut mats := asset.Assets[pbr.ExtendedMaterial[pbr.StandardMaterial, pbr.ForwardDecalMaterialExt]]{
		store: w.resource[asset.Assets[pbr.ExtendedMaterial[pbr.StandardMaterial, pbr.ForwardDecalMaterialExt]]]().store
	}
	hole_img := images.add(bullet_hole_image())
	blood_img := images.add(blood_image())
	hole := mats.add(pbr.ExtendedMaterial[pbr.StandardMaterial, pbr.ForwardDecalMaterialExt]{
		base:      pbr.StandardMaterial{
			base_color_texture:   pbr.MaterialTexture{
				handle: hole_img
			}
			alpha_mode:           .blend
			perceptual_roughness: 0.95
		}
		extension: pbr.ForwardDecalMaterialExt{
			depth_fade_factor: 0.3
		}
	})
	blood := mats.add(pbr.ExtendedMaterial[pbr.StandardMaterial, pbr.ForwardDecalMaterialExt]{
		base:      pbr.StandardMaterial{
			base_color_texture:   pbr.MaterialTexture{
				handle: blood_img
			}
			alpha_mode:           .blend
			perceptual_roughness: 0.45
		}
		extension: pbr.ForwardDecalMaterialExt{
			depth_fade_factor: 0.5
		}
	})
	g.decals.hole = mats.retain(hole)!
	g.decals.blood = mats.retain(blood)!
}

// spawn_decal places a decal at `p` facing `normal`, `size` metres across,
// and keeps at most `cap` of its kind (the oldest go).
fn (mut g Game) spawn_decal(mut w ecs.World, blood bool, p math.Vec3, normal math.Vec3, size f32) ! {
	if !g.fx_on.decals {
		return
	}
	rot := math.quat_from_rotation_arc(math.vec3_y, normal.normalize()).mul_quat(math.quat_from_rotation_y(rf(0,
		f32(stdmath.tau))))
	handle := if blood { g.decals.blood.handle } else { g.decals.hole.handle }
	e := w.spawn(pbr.ForwardDecal{})
	w.insert(e, pbr.MeshMaterial3d[pbr.ExtendedMaterial[pbr.StandardMaterial, pbr.ForwardDecalMaterialExt]]{handle})!
	w.insert(e, transform.from_translation(p).with_rotation(rot).with_scale(math.Vec3{size, size, size}))!
	if blood {
		g.decals.pools << e
		if g.decals.pools.len > max_blood {
			despawn_one(mut w, g.decals.pools[0])
			g.decals.pools.delete(0)
		}
	} else {
		g.decals.holes << e
		if g.decals.holes.len > max_holes {
			despawn_one(mut w, g.decals.holes[0])
			g.decals.holes.delete(0)
		}
	}
}

// bullet_hole_image is a sooty hole: a dark core, a ragged scorch ring and
// transparent padding (the decal stretches at grazing angles).
fn bullet_hole_image() image.Image {
	size := 64
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm_srgb)
	for y in 0 .. size {
		for x in 0 .. size {
			u := (f32(x) + 0.5) / f32(size) * 2 - 1
			v := (f32(y) + 0.5) / f32(size) * 2 - 1
			r := f32(stdmath.sqrt(u * u + v * v))
			a := f32(stdmath.atan2(v, u))
			ragged := 0.36 + 0.05 * f32(stdmath.sin(a * 7)) + 0.03 * f32(stdmath.sin(a * 13 + 1))
			mut c := f32(0)
			mut alpha := f32(0)
			if r < 0.16 {
				c, alpha = 0.02, 1
			} else if r < ragged {
				t := (r - 0.16) / (ragged - 0.16)
				c, alpha = 0.06 + 0.12 * t, 0.9 * (1 - t * t)
			}
			o := (y * size + x) * 4
			g := u8(c * 255)
			img.data[o], img.data[o + 1], img.data[o + 2], img.data[o + 3] = g, g, g, u8(alpha * 255)
		}
	}
	return img
}

// blood_image is a splat: a few overlapping blobs and droplets, dark red,
// soft at the edges.
fn blood_image() image.Image {
	size := 128
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm_srgb)
	mut blobs := [][3]f32{}
	blobs << [f32(0), 0, 0.42]!
	for k in 0 .. 7 {
		a := f32(k) * 0.9 + 0.3
		d := 0.25 + 0.06 * f32(k % 3)
		blobs << [d * f32(stdmath.cos(a)), d * f32(stdmath.sin(a)), 0.1 + 0.03 * f32(k % 4)]!
	}
	for k in 0 .. 9 {
		a := f32(k) * 2.4 + 0.7
		d := 0.6 + 0.04 * f32(k % 5)
		blobs << [d * f32(stdmath.cos(a)), d * f32(stdmath.sin(a)), 0.035]!
	}
	for y in 0 .. size {
		for x in 0 .. size {
			u := (f32(x) + 0.5) / f32(size) * 2 - 1
			v := (f32(y) + 0.5) / f32(size) * 2 - 1
			mut field := f32(0)
			for b in blobs {
				du, dv := u - b[0], v - b[1]
				field += b[2] * b[2] / (du * du + dv * dv + 0.0004)
			}
			alpha := clamp((field - 0.9) * 3, 0, 0.97)
			shade := clamp(0.75 + (field - 1) * 0.05, 0.75, 1)
			o := (y * size + x) * 4
			img.data[o] = u8(72 * shade)
			img.data[o + 1] = u8(4 * shade)
			img.data[o + 2] = u8(3 * shade)
			img.data[o + 3] = u8(alpha * 255)
		}
	}
	return img
}

// update_aim_focus blurs the gun and the near ground while aiming down the
// sights (Bevy's `DepthOfField`, Gaussian), focused on what the crosshair
// is on.
fn (mut g Game) update_aim_focus(mut w ecs.World) ! {
	if !g.fx_on.dof {
		return
	}
	want := g.aim > 0.35 && g.phase == .playing
	if !want {
		if g.dof_on {
			w.remove[post_process.DepthOfField](g.camera)!
			g.dof_on = false
		}
		return
	}
	focus := clamp(g.crosshair_distance(), 2, 60)
	dof := post_process.DepthOfField{
		mode:                             .gaussian
		focal_distance:                   focus
		aperture_f_stops:                 8 - 5 * clamp((g.aim - 0.35) / 0.65, 0, 1)
		max_circle_of_confusion_diameter: 12
	}
	if !g.dof_on {
		w.insert(g.camera, dof)!
		g.dof_on = true
		return
	}
	if mut d := w.get_mut[post_process.DepthOfField](g.camera) {
		cur := d.get()
		if stdmath.abs(cur.focal_distance - dof.focal_distance) > 0.05
			|| stdmath.abs(cur.aperture_f_stops - dof.aperture_f_stops) > 0.05 {
			mut m := d.get_mut()
			m.focal_distance = dof.focal_distance
			m.aperture_f_stops = dof.aperture_f_stops
		}
	}
}

// crosshair_distance is how far the centre of the view hits the town, the
// ground or a zombie.
fn (g &Game) crosshair_distance() f32 {
	o := g.player.eye()
	d := g.player.forward()
	mut best := f32(200)
	if d.y < 0 {
		best = -o.y / d.y
	}
	for b in g.colliders {
		if t := b.ray(o, d) {
			if t < best {
				best = t
			}
		}
	}
	for z in g.zombies {
		if t := ray_capsule(o, d, z.pos + math.Vec3{0, 0.3, 0}, z.pos + math.Vec3{0, 1.6, 0},
			0.4)
		{
			if t < best {
				best = t
			}
		}
	}
	return best
}
