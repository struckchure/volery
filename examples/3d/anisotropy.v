// anisotropy (Bevy's `examples/3d/anisotropy.rs`, its sphere scene): a grey
// sphere with `anisotropy_strength` 1 and `anisotropy_rotation` 0.5 under a
// directional light, beside a second sphere whose anisotropy comes from an
// anisotropy map (Bevy's `pbr_anisotropy_texture`), as the barn lamp's does.
// Bounded run: it captures the anisotropic spheres, then their isotropic
// variants (strength 0, no map, as Bevy's `MaterialVariants`), and checks
// that anisotropy stretches the first sphere's highlight and that the map
// changes the second sphere. Simplified from Bevy: a generated stripe map on
// a sphere instead of the barn-lamp glTF, no light or camera animation, key
// toggles or text.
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

const capture_dir = 'build/anisotropy'

const anisotropic = 'anisotropic'
const isotropic = 'isotropic'

const radius = f32(0.1)

// The spheres' centres: Bevy's sphere and the mapped one, side by side
// as the camera on -X sees them.
const plain_centre = math.Vec3{0, 0, -0.12}
const mapped_centre = math.Vec3{0, 0, 0.12}

struct Probe {
mut:
	clip_from_world math.Mat4
	materials       []asset.Handle[pbr.StandardMaterial]
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [anisotropic, isotropic] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'anisotropy'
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
		eprintln('anisotropy exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('anisotropy: ${err}')
		exit(1)
	}
	println('ANISOTROPY_PASS: anisotropy stretches the highlight; the anisotropy map changes the mapped sphere')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// stripe_map is an anisotropy map (Bevy's: direction in RG as x * 0.5 +
// 0.5, strength in B): bands along U and along V, full strength.
fn stripe_map() image.Image {
	size := 128
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm)
	for y in 0 .. size {
		for x in 0 .. size {
			along_u := (y / 16) % 2 == 0
			o := (y * size + x) * 4
			img.data[o] = if along_u { u8(255) } else { u8(128) }
			img.data[o + 1] = if along_u { u8(128) } else { u8(255) }
			img.data[o + 2] = 255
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
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-0.6, 0, 0).looking_at(math.Vec3{}, math.vec3_y))
	// Bevy's light half a turn in (time pi): (cos pi, 1, sin pi) * (3, 4, 3),
	// on the camera's side, so the highlights face the camera.
	s.commands.spawn(light.DirectionalLight{
		color:       color.color_white
		illuminance: 3000
	})
		.insert(transform.from_xyz(-3, 4, 0).looking_at(math.Vec3{}, math.vec3_y))
	mut sphere := mesh.sphere(shape.Sphere{ radius: radius }, mesh.SphereMeshOptions{
		sectors: 64
		stacks:  36
	})
	sphere.generate_tangents()!
	sphere_mesh := s.meshes.get_mut().add(sphere)
	grey := color.srgb(0.81960785, 0.8352941, 0.85882354) // Tailwind GRAY_300
	mut materials := s.materials.get_mut()
	plain := materials.add(pbr.StandardMaterial{
		base_color:          grey
		anisotropy_rotation: 0.5
		anisotropy_strength: 1
	})
	mapped := materials.add(pbr.StandardMaterial{
		base_color:          grey
		anisotropy_strength: 1
		anisotropy_texture:  pbr.MaterialTexture{
			handle: s.images.get_mut().add(stripe_map())
		}
	})
	s.probe.get_mut().materials = [plain, mapped]
	for c, h in {
		'plain':  plain
		'mapped': mapped
	} {
		centre := if c == 'plain' { plain_centre } else { mapped_centre }
		s.commands.spawn(mesh.Mesh3d{sphere_mesh})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{h})
			.insert(transform.from_xyz(centre.x, centre.y, centre.z))
	}
}

// Cycle captures the anisotropic spheres, then their isotropic variants.
struct Cycle {
mut:
	commands  ecs.Commands
	frames    ecs.Res[app.FrameCount]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
	exit      ecs.MessageWriter[app.AppExit]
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
			s.commands.spawn(render.Screenshot{ path: capture_path(anisotropic) })
		}
		12 {
			handles := s.probe.get().materials.clone()
			mut materials := s.materials.get_mut()
			for h in handles {
				if mut m := materials.get_mut(h.id) {
					m.anisotropy_strength = 0
					m.anisotropy_rotation = 0
					m.anisotropy_texture = none
				}
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(isotropic) })
		}
		24 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn luminance(p [4]u8) f64 {
	return 0.2126 * f64(p[0]) + 0.7152 * f64(p[1]) + 0.0722 * f64(p[2])
}

// Disc is a sphere's screen footprint.
struct Disc {
	cx f32
	cy f32
	r  f32
}

fn disc(img &image.Image, m math.Mat4, c math.Vec3) Disc {
	centre := m.project_point3(c)
	edge := m.project_point3(c + math.Vec3{0, radius, 0})
	return Disc{(centre.x * 0.5 + 0.5) * f32(img.width), (0.5 - centre.y * 0.5) * f32(img.height), f32(stdmath.abs(edge.y - centre.y)) * 0.5 * f32(img.height) * 0.95}
}

// highlight_elongation returns the ratio of the principal axes of the
// pixels where `a` is brighter than `b` by more than 8 (the highlight `a`
// has and `b` lacks), and their count.
fn highlight_elongation(a &image.Image, b &image.Image, d Disc) (f64, int) {
	mut pts := [][2]f64{}
	for y in int(d.cy - d.r) .. int(d.cy + d.r) + 1 {
		for x in int(d.cx - d.r) .. int(d.cx + d.r) + 1 {
			dx, dy := f32(x) - d.cx, f32(y) - d.cy
			if dx * dx + dy * dy > d.r * d.r {
				continue
			}
			if luminance(a.pixel_rgba8(u32(x), u32(y))) - luminance(b.pixel_rgba8(u32(x), u32(y))) > 8 {
				pts << [f64(x), f64(y)]!
			}
		}
	}
	n := pts.len
	if n < 3 {
		return 1, n
	}
	mut mx, mut my := 0.0, 0.0
	for q in pts {
		mx += q[0]
		my += q[1]
	}
	mx /= n
	my /= n
	mut cxx, mut cyy, mut cxy := 0.0, 0.0, 0.0
	for q in pts {
		cxx += (q[0] - mx) * (q[0] - mx)
		cyy += (q[1] - my) * (q[1] - my)
		cxy += (q[0] - mx) * (q[1] - my)
	}
	tr := (cxx + cyy) / n
	det := (cxx * cyy - cxy * cxy) / (n * n)
	half := stdmath.sqrt(stdmath.max(tr * tr / 4 - det, 0))
	l1, l2 := tr / 2 + half, tr / 2 - half
	return stdmath.sqrt(l1 / stdmath.max(l2, 0.0001)), n
}

fn mean_abs_diff(a &image.Image, b &image.Image, d Disc) f64 {
	mut sum, mut n := 0.0, 0
	for y in int(d.cy - d.r) .. int(d.cy + d.r) + 1 {
		for x in int(d.cx - d.r) .. int(d.cx + d.r) + 1 {
			dx, dy := f32(x) - d.cx, f32(y) - d.cy
			if dx * dx + dy * dy > d.r * d.r {
				continue
			}
			sum += stdmath.abs(luminance(a.pixel_rgba8(u32(x), u32(y))) - luminance(b.pixel_rgba8(u32(x),
				u32(y))))
			n++
		}
	}
	return if n == 0 { 0 } else { sum / n }
}

fn check(p &Probe) ! {
	an := image.decode(os.read_bytes(capture_path(anisotropic))!, .png, false)!
	iso := image.decode(os.read_bytes(capture_path(isotropic))!, .png, false)!
	plain := disc(&an, p.clip_from_world, plain_centre)
	mapped := disc(&an, p.clip_from_world, mapped_centre)
	if plain.r < 40 {
		return error('the sphere is only ${plain.r:.0} pixels across')
	}
	e_an, n_an := highlight_elongation(&an, &iso, plain)
	e_iso, n_iso := highlight_elongation(&iso, &an, plain)
	if n_an < 30 || n_iso < 30 || e_an < 1.5 * e_iso {
		return error('anisotropy does not stretch the highlight: elongation ${e_an:.2} (${n_an} px) against ${e_iso:.2} (${n_iso} px) isotropic')
	}
	// The map's bands streak the highlight: many pixels change, if thinly.
	mapped_diff := mean_abs_diff(&an, &iso, mapped)
	_, gained := highlight_elongation(&an, &iso, mapped)
	_, lost := highlight_elongation(&iso, &an, mapped)
	if gained + lost < 1000 {
		return error('the anisotropy map changes only ${gained + lost} pixels of the mapped sphere (mean ${mapped_diff:.2})')
	}
	println('highlight elongation ${e_an:.2} (${n_an} px) anisotropic, ${e_iso:.2} (${n_iso} px) isotropic; mapped sphere: ${gained + lost} pixels change, mean ${mapped_diff:.2}')
}
