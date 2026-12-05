// clustered_decal_maps (Bevy's `examples/3d/clustered_decal_maps.rs`):
// clustered decals with base colour, normal, metallic-roughness and
// (optionally) emissive maps scattered over a crimson plane with its own
// normal map, lit by a point light, seen by an HDR camera.
// Bounded run: it places six decals at once (seeded), then captures them
// with their maps, with the base colour alone, with emissive maps added
// (Bevy's "Emissive Decals: On") and without decals, and checks at each
// decal's centre that the base colour changes the plane, that the normal
// and metallic-roughness maps change the lit result, that the emissive map
// brightens it, and that a corner no decal covers never changes.
// Clustered decals are off on GL 4.1 (Bevy's WebGL 2 rule): that build
// checks the plane is unchanged instead. Simplified from Bevy: the maps
// (Bevy's logo set from its asset repository) and the plane's scratched
// normal map are generated, the decals are placed with a xorshift instead
// of ChaCha8, they do not animate in and out, and there are no gizmos or
// radio buttons (the bounded run switches the emissive maps itself).
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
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

const capture_dir = 'build/clustered_decal_maps'

const all_maps = 'maps'
const base_only = 'base'
const emissive = 'emissive'
const plain = 'plain'

const plane_half_size = f32(2.0)
const decal_min_size = f32(0.5)
const decal_max_size = f32(1.5)
const decal_count = 6

// Textures are the decal maps (Bevy's `AppTextures`).
struct Textures {
mut:
	base_color         asset.Handle[image.Image]
	normal_map         asset.Handle[image.Image]
	metallic_roughness asset.Handle[image.Image]
	emissive           asset.Handle[image.Image]
}

struct Probe {
mut:
	clip_from_world math.Mat4
	gl41            bool
	textures        Textures
	decals          []ecs.Entity
	centres         []math.Vec3
	placements      []transform.Transform
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [all_maps, base_only, emissive, plain] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'clustered_decal_maps'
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
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('clustered_decal_maps exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	probe := a.world().resource[Probe]()
	check(probe) or {
		eprintln('clustered_decal_maps: ${err}')
		exit(1)
	}
	if probe.gl41 {
		println('CLUSTERED_DECAL_MAPS_PASS: off on GL 4.1, the plane is unchanged')
	} else {
		println('CLUSTERED_DECAL_MAPS_PASS: base colour, normal, metallic-roughness and emissive maps each show')
	}
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// map_image fills a 128x128 image from `f` (u, v in 0..1).
fn map_image(format image.TextureFormat, f fn (u f64, v f64) [4]u8) image.Image {
	size := 128
	mut img := image.Image.new(u32(size), u32(size), format)
	for y in 0 .. size {
		for x in 0 .. size {
			p := f((f64(x) + 0.5) / f64(size), (f64(y) + 0.5) / f64(size))
			o := (y * size + x) * 4
			img.data[o], img.data[o + 1], img.data[o + 2], img.data[o + 3] = p[0], p[1], p[2], p[3]
		}
	}
	return img
}

fn radius(u f64, v f64) f64 {
	return stdmath.sqrt((u - 0.5) * (u - 0.5) + (v - 0.5) * (v - 0.5))
}

// logo is a pale gold disc, opaque within radius 0.4 (Bevy's dark bird).
fn logo(u f64, v f64) [4]u8 {
	return if radius(u, v) < 0.4 { [u8(230), 200, 120, 255]! } else { [u8(0), 0, 0, 0]! }
}

// dome_normal is a hemisphere's tangent-space normal over the disc, flat
// outside (OpenGL convention, linear).
fn dome_normal(u f64, v f64) [4]u8 {
	r := radius(u, v)
	if r >= 0.4 {
		return [u8(128), 128, 255, 255]!
	}
	x, y := (u - 0.5) / 0.4, (0.5 - v) / 0.4
	z := stdmath.sqrt(stdmath.max(0, 1 - x * x - y * y))
	return [u8(x * 127.5 + 127.5), u8(y * 127.5 + 127.5), u8(z * 127.5 + 127.5), 255]!
}

// metal is metallic 1 (blue), roughness 0.2 (green), glTF's channels.
fn metal(u f64, v f64) [4]u8 {
	return [u8(0), 51, 255, 255]!
}

// glow is a warm emissive disc.
fn glow(u f64, v f64) [4]u8 {
	return if radius(u, v) < 0.4 { [u8(255), 160, 40, 255]! } else { [u8(0), 0, 0, 255]! }
}

// ripples is the plane's normal map, gentle diagonal waves (linear),
// standing in for Bevy's ScratchedGold-Normal.png.
fn ripples(u f64, v f64) [4]u8 {
	s := stdmath.sin((u + v) * 40) * 0.25
	return [u8(s * 127.5 + 127.5), u8(s * 127.5 + 127.5), u8(stdmath.sqrt(1 - 2 * s * s) * 127.5 +
		127.5), 255]!
}

// Rng is a xorshift32 standing in for Bevy's seeded ChaCha8.
struct Rng {
mut:
	state u32
}

fn (mut r Rng) range(lo f32, hi f32) f32 {
	r.state ^= r.state << 13
	r.state ^= r.state >> 17
	r.state ^= r.state << 5
	return lo + (hi - lo) * f32(r.state >> 8) / f32(1 << 24)
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	images    ecs.ResMut[asset.Assets[image.Image]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	mut images := s.images.get_mut()
	textures := Textures{
		base_color:         images.add(map_image(.rgba8_unorm_srgb, logo))
		normal_map:         images.add(map_image(.rgba8_unorm, dome_normal))
		metallic_roughness: images.add(map_image(.rgba8_unorm, metal))
		emissive:           images.add(map_image(.rgba8_unorm_srgb, glow))
	}
	// Kept alive while no decal uses them (Bevy's strong handles in
	// `AppTextures`; plain Volery handles do not own their assets).
	for h in [textures.base_color, textures.normal_map, textures.metallic_roughness, textures.emissive] {
		images.pin(h.id)!
	}
	s.probe.get_mut().textures = textures
	// The plane, facing -Z, flat-shaded with tangents (Bevy's).
	mut plane := mesh.plane(shape.Plane3d{
		normal:    math.dir3_neg_z
		half_size: math.Vec2{plane_half_size, plane_half_size}
	})
	plane.duplicate_vertices()
	plane.compute_flat_normals()
	plane.generate_tangents()!
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(plane)})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color:         color.srgb_u8(220, 20, 60) // Bevy's css CRIMSON
			normal_map_texture: pbr.MaterialTexture{
				handle: images.add(map_image(.rgba8_unorm, ripples))
			}
		})})
		.insert(transform.Transform{})
	s.commands.spawn(light.PointLight{
		intensity: 10_000_000
		range:     100
	})
		.insert(transform.from_xyz(8, 16, -8))
	s.commands.spawn(camera.Camera3d{})
		.insert(render.Hdr{})
		.insert(transform.from_xyz(2, 0, -7).looking_at(math.Vec3{}, math.vec3_y))
	// Bevy spawns one decal a second at a random place, size and roll; the
	// bounded run places six at once, at full size.
	mut rng := Rng{19878367}
	for _ in 0 .. decal_count {
		position := math.Vec3{rng.range(-plane_half_size, plane_half_size), rng.range(-plane_half_size,
			plane_half_size), 0}
		size := rng.range(decal_min_size, decal_max_size)
		theta := rng.range(0, f32(stdmath.pi))
		placement := transform.from_translation(position).with_scale(math.Vec3{size, size, 1}).looking_to(math.vec3_z,
			math.Vec3{f32(stdmath.cos(theta)), f32(stdmath.sin(theta)), 0})
		e := s.commands.spawn(decal_with(textures, true, false)).insert(placement).id()
		s.probe.get_mut().decals << e
		s.probe.get_mut().placements << placement
		s.probe.get_mut().centres << position
	}
}

// decal_with is the example's decal: the base colour, with the normal and
// metallic-roughness maps when `maps`, and the emissive map when `glowing`.
fn decal_with(t Textures, maps bool, glowing bool) light.ClusteredDecal {
	mut d := light.ClusteredDecal{
		base_color_texture: t.base_color
	}
	if maps {
		d.normal_map_texture = t.normal_map
		d.metallic_roughness_texture = t.metallic_roughness
	}
	if glowing {
		d.emissive_texture = t.emissive
	}
	return d
}

// Cycle captures the decals with their maps, with the base colour only,
// with emissive maps, and without decals.
struct Cycle {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

// respawn_decals replaces the decals with ones at the same places with the
// given maps.
fn respawn_decals(mut commands ecs.Commands, mut p Probe, maps bool, glowing bool) {
	mut fresh := []ecs.Entity{}
	for i, e in p.decals {
		commands.entity(e).despawn()
		fresh << commands.spawn(decal_with(p.textures, maps, glowing)).insert(p.placements[i]).id()
	}
	p.decals = fresh
}

fn (mut s Cycle) run() ! {
	if sdl.interactive() {
		return
	}
	match s.frames.get().count {
		10 {
			ctx := render.context()
			v := ctx.views[0]
			s.probe.get_mut().clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			if dialect := ctx.shader_dialect() {
				s.probe.get_mut().gl41 = dialect == .glsl410
			}
			s.commands.spawn(render.Screenshot{ path: capture_path(all_maps) })
		}
		12 {
			// The base colour alone.
			mut p := s.probe.get_mut()
			respawn_decals(mut s.commands, mut p, false, false)
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(base_only) })
		}
		22 {
			// Bevy's "Emissive Decals: On", which applies to the decals
			// spawned after it.
			mut p := s.probe.get_mut()
			respawn_decals(mut s.commands, mut p, true, true)
		}
		30 {
			s.commands.spawn(render.Screenshot{ path: capture_path(emissive) })
		}
		32 {
			for e in s.probe.get().decals {
				s.commands.entity(e).despawn()
			}
		}
		40 {
			s.commands.spawn(render.Screenshot{ path: capture_path(plain) })
		}
		44 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn load_capture(name string) !image.Image {
	return image.decode(os.read_bytes(capture_path(name))!, .png, false)!
}

// mean_rgb is the mean colour of the 9x9 pixels around world point p.
fn mean_rgb(img &image.Image, m math.Mat4, p math.Vec3) ![3]f64 {
	ndc := m.project_point3(p)
	if ndc.x < -0.95 || ndc.x > 0.95 || ndc.y < -0.95 || ndc.y > 0.95 {
		return error('point ${p} is off screen')
	}
	cx := int((ndc.x * 0.5 + 0.5) * f32(img.width))
	cy := int((0.5 - ndc.y * 0.5) * f32(img.height))
	mut sum := [3]f64{}
	mut count := 0
	for y in cy - 4 .. cy + 5 {
		for x in cx - 4 .. cx + 5 {
			px := img.pixel_rgba8(u32(x), u32(y))
			for c in 0 .. 3 {
				sum[c] += f64(px[c])
			}
			count++
		}
	}
	for c in 0 .. 3 {
		sum[c] /= f64(count)
	}
	return sum
}

fn delta(a [3]f64, b [3]f64) f64 {
	return stdmath.abs(a[0] - b[0]) + stdmath.abs(a[1] - b[1]) + stdmath.abs(a[2] - b[2])
}

fn luminance(c [3]f64) f64 {
	return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
}

fn check(p &Probe) ! {
	maps := load_capture(all_maps)!
	base := load_capture(base_only)!
	glowing := load_capture(emissive)!
	none_ := load_capture(plain)!
	m := p.clip_from_world
	mut on_screen := 0
	for c in p.centres {
		with_maps := mean_rgb(&maps, m, c) or { continue }
		with_base := mean_rgb(&base, m, c)!
		with_glow := mean_rgb(&glowing, m, c)!
		without := mean_rgb(&none_, m, c)!
		on_screen++
		println('decal at ${c}: plain ${without}, base ${with_base}, maps ${with_maps}, emissive ${with_glow}')
		if p.gl41 {
			if delta(with_maps, without) > 1 || delta(with_glow, without) > 1 {
				return error('decals changed the plane on GL 4.1, where they are off')
			}
			continue
		}
		if delta(with_base, without) < 30 {
			return error('the base colour map does not show at ${c}')
		}
		if delta(with_maps, with_base) < 6 {
			return error('the normal and metallic-roughness maps do not change ${c}')
		}
		// Bevy adds the emissive map as radiance, which the camera's
		// physical exposure scales down: a faint, consistent brightening.
		if luminance(with_glow) < luminance(with_maps) + 0.2 {
			return error('the emissive map does not brighten ${c}')
		}
	}
	if on_screen < 3 {
		return error('only ${on_screen} decals are on screen')
	}
	// The plane's corner at (-1.9, -1.9) is clear of the decals.
	corner := math.Vec3{-1.9, -1.9, 0}
	ref := mean_rgb(&none_, m, corner)!
	for img in [&maps, &base, &glowing] {
		if delta(mean_rgb(img, m, corner)!, ref) > 1 {
			return error('the uncovered corner changed')
		}
	}
}
