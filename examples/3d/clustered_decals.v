// clustered_decals (Bevy's `examples/3d/clustered_decals.rs`): two clustered
// decals of one icon projected onto a silver cube whose material extension
// (assets/shaders/custom_clustered_decal.glsl) tints each decal by its tag:
// decal A (tag 1) red, decal B (tag 2) blue.
// Bounded run: it captures the cube with the decals, despawns them, captures
// it again and checks that the icon shows red where decal A projects it and
// blue where decal B does. Clustered decals are off on GL 4.1 (Bevy's
// WebGL 2 rule; Bevy's example exits with an error there): that build checks
// the cube is unchanged instead. Simplified from Bevy: the icon is
// generated (a ring) instead of Bevy's branding PNG, there are no gizmos,
// no drag-to-move or number-input UI, and the cube turns only in
// interactive runs.
import math as stdmath
import os
import volery
import volery.assets.shaders.gen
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

const capture_dir = 'build/clustered_decals'

const with_decals = 'decals'
const without_decals = 'plain'

const cube_rotation_speed = f32(0.02)

// CustomDecalExtension switches the cube to the tag-tinting shader (Bevy's
// `CustomDecalExtension`). The material type is written out in full: a
// type alias of this generic instance makes the pinned V emit two C names
// for one type.
@[volery.pbr.MaterialExtension(fragment: 'shaders/custom_clustered_decal.glsl')]
struct CustomDecalExtension {}

// Cube marks the turning cube.
struct Cube {}

struct Probe {
mut:
	clip_from_world math.Mat4
	gl41            bool
	decals          []ecs.Entity
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [with_decals, without_decals] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'clustered_decals'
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
	a.add_plugins(render.ShaderVariantsPlugin{
		table: gen.table()
	})
		.add_plugins(pbr.ExtendedMaterialPlugin[CustomDecalExtension]{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(RotateCube{}))
		.add_systems(app.update, ecs.system(Cycle{}))
	if a.run().is_error() {
		eprintln('clustered_decals exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('clustered_decals: ${err}')
		exit(1)
	}
	if a.world().resource[Probe]().gl41 {
		println('CLUSTERED_DECALS_PASS: off on GL 4.1, the cube is unchanged')
	} else {
		println('CLUSTERED_DECALS_PASS: decal A tints its icon red, decal B blue')
	}
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// icon is a white ring on a transparent background, standing in for Bevy's
// branding/icon.png.
fn icon() image.Image {
	size := 128
	mut img := image.Image.new(u32(size), u32(size), .rgba8_unorm_srgb)
	for y in 0 .. size {
		for x in 0 .. size {
			dx, dy := f64(x) + 0.5 - 64, f64(y) + 0.5 - 64
			r := stdmath.sqrt(dx * dx + dy * dy)
			o := (y * size + x) * 4
			if r > 24 && r < 56 {
				img.data[o], img.data[o + 1], img.data[o + 2], img.data[o + 3] = 255, 255, 255, 255
			}
		}
	}
	return img
}

// decal_transform is Bevy's `calculate_initial_decal_transform`: a decal
// between `start` and `looking_at`, `size` across, looking along the line.
fn decal_transform(start math.Vec3, looking_at math.Vec3, size math.Vec2) transform.Transform {
	direction := looking_at - start
	center := start + direction.mul_scalar(0.5)
	scale := math.Vec3{size.x * 0.5, size.y * 0.5, direction.length()}
	return transform.from_translation(center).with_scale(scale).looking_to(direction,
		math.vec3_y)
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.ExtendedMaterial[pbr.StandardMaterial, CustomDecalExtension]]]
	images    ecs.ResMut[asset.Assets[image.Image]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	mut cube_tf := transform.Transform{}
	cube_tf.rotate_y(f32(stdmath.pi / 3))
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{1.5, 1.5, 1.5}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.ExtendedMaterial[pbr.StandardMaterial, CustomDecalExtension]]{s.materials.get_mut().add(pbr.ExtendedMaterial[pbr.StandardMaterial, CustomDecalExtension]{
			base: pbr.StandardMaterial{
				base_color: color.srgb(0.75, 0.75, 0.75) // Bevy's css SILVER
			}
		})})
		.insert(cube_tf)
		.insert(Cube{})
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 2.5, 9).looking_at(math.Vec3{}, math.vec3_y))
	s.commands.spawn(light.DirectionalLight{})
		.insert(transform.from_xyz(4, 8, 4).looking_at(math.Vec3{}, math.vec3_y))
	ring := s.images.get_mut().add(icon())
	a := s.commands.spawn(light.ClusteredDecal{
		base_color_texture: ring
		tag:                1
	})
		.insert(decal_transform(math.Vec3{1, 3, 5}, math.Vec3{}, math.Vec2{1.1, 1.1})).id()
	b := s.commands.spawn(light.ClusteredDecal{
		base_color_texture: ring
		tag:                2
	})
		.insert(decal_transform(math.Vec3{-2, -1, 4}, math.Vec3{}, math.Vec2{2, 2})).id()
	s.probe.get_mut().decals << a
	s.probe.get_mut().decals << b
}

struct CubeItem {
	_ ecs.With[Cube]
mut:
	tf &transform.Transform
}

// RotateCube turns the cube a bit every frame (Bevy's `rotate_cube`), in
// interactive runs.
struct RotateCube {
mut:
	cubes ecs.Query[CubeItem]
}

fn (mut s RotateCube) run() ! {
	if !sdl.interactive() {
		return
	}
	for mut item in s.cubes.iter_mut() {
		item.tf.rotate_y(cube_rotation_speed)
	}
}

// Cycle captures the cube with the decals, despawns them, and captures it
// again.
struct Cycle {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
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
			s.commands.spawn(render.Screenshot{ path: capture_path(with_decals) })
		}
		12 {
			for e in s.probe.get().decals {
				s.commands.entity(e).despawn()
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(without_decals) })
		}
		24 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn load_capture(name string) !image.Image {
	return image.decode(os.read_bytes(capture_path(name))!, .png, false)!
}

// Tint counts the pixels the decals change: red, blue or neither.
struct Tint {
mut:
	red   int
	blue  int
	other int
}

fn check(p &Probe) ! {
	on := load_capture(with_decals)!
	off := load_capture(without_decals)!
	mut t := Tint{}
	mut red_x, mut blue_x := 0, 0
	for y in 0 .. on.height {
		for x in 0 .. on.width {
			a := on.pixel_rgba8(x, y)
			b := off.pixel_rgba8(x, y)
			dr, dg, db := int(a[0]) - int(b[0]), int(a[1]) - int(b[1]), int(a[2]) - int(b[2])
			if dr == 0 && dg == 0 && db == 0 {
				continue
			}
			if dr * dr + dg * dg + db * db <= 12 {
				continue
			}
			// A changed pixel takes its decal's tint: the white icon then
			// half red or half blue over the neutral silver.
			r, g, bl := int(a[0]), int(a[1]), int(a[2])
			if r - stdmath.max(g, bl) > 6 {
				t.red++
				red_x += int(x)
			} else if bl - stdmath.max(r, g) > 6 {
				t.blue++
				blue_x += int(x)
			} else {
				t.other++
			}
		}
	}
	println('red ${t.red} px, blue ${t.blue} px, other changes ${t.other} px')
	if p.gl41 {
		if t.red + t.blue + t.other > 0 {
			return error('decals changed the cube on GL 4.1, where they are off')
		}
		return
	}
	if t.red < 200 || t.blue < 200 {
		return error('the decals do not show: ${t.red} red and ${t.blue} blue pixels')
	}
	if t.other > (t.red + t.blue) / 10 {
		return error('${t.other} pixels changed without the tag tints')
	}
	// Decal A comes from +X, decal B from -X: A's icon lands right of B's.
	if red_x / t.red <= blue_x / t.blue {
		return error('decal A (red) is not right of decal B (blue)')
	}
}
