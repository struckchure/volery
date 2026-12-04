// light_textures (Bevy's `examples/3d/light_textures.rs`): a directional, a
// spot and a point light masked by light textures in a room with a cube.
// Bounded run: it captures the scene with the masks, removes them, captures
// it again, and checks that each mask lands where its light projects it: the
// directional light's checker tiles on the floor (dark cells dark, lit cells
// lit), the spot light's half mask on the cube, and the point light's black
// -Y face under it. Simplified from Bevy: the masks are generated here
// (a 2x2 checker, a half-dark disc, a cross cubemap with a black -Y face)
// instead of Bevy's PNGs, there is no faces model, no rotation and no
// mouse-driven editing UI.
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

const capture_dir = 'build/light_textures'

const masked = 'masked'
const unmasked = 'unmasked'

// The room is Bevy's inverted 13 m cube.
const floor_y = f32(-6.5)

struct Probe {
mut:
	clip_from_world math.Mat4
	sun             transform.Transform
	sun_light       ?ecs.Entity
	spot            ?ecs.Entity
	point           ?ecs.Entity
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in [masked, unmasked] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'light_textures'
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
		eprintln('light_textures exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('light_textures: ${err}')
		exit(1)
	}
	println('LIGHT_TEXTURES_PASS: directional, spot and point masks land where projected')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

fn mask_image(width int, height int, f fn (u int, v int) u8) image.Image {
	mut img := image.Image.new(u32(width), u32(height), .rgba8_unorm_srgb)
	for v in 0 .. height {
		for u in 0 .. width {
			r := f(u, v)
			o := (v * width + u) * 4
			img.data[o], img.data[o + 1], img.data[o + 2], img.data[o + 3] = r, r, r, 255
		}
	}
	return img
}

// checker is a 2x2 checker: lit top-left and bottom-right cells.
fn checker(u int, v int) u8 {
	return if (u < 64) == (v < 64) { 255 } else { 0 }
}

// half_disc lights the left half of a disc, black elsewhere (border black,
// as Bevy asks of spot masks).
fn half_disc(u int, v int) u8 {
	dx, dy := u - 64, v - 64
	return if dx * dx + dy * dy < 56 * 56 && u < 64 { 255 } else { 0 }
}

// cross_minus_y is a vertical-cross cubemap (3 x 4 faces of 32 texels),
// white but for the -Y face (column 1, row 2).
fn cross_minus_y(u int, v int) u8 {
	return if u / 32 == 1 && v / 32 == 2 { 0 } else { 255 }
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
	silver := color.srgb(0.75, 0.75, 0.75)
	// The cube onto which the masks are projected, turned a bit (Bevy's).
	cube_tf := transform.Transform{
		rotation: math.quat_from_rotation_y(f32(stdmath.pi / 3))
	}
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{1.5, 1.5, 1.5}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: silver
		})})
		.insert(cube_tf)
	// The room: an inverted cube (Bevy's negative size).
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{-6.5, -6.5, -6.5}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: silver
		})})
		.insert(cube_tf)
	// Directional light with a tiled mask.
	sun := transform.from_xyz(8, 8, 4).looking_at(math.Vec3{}, math.vec3_y)
	s.probe.get_mut().sun = sun
	s.probe.get_mut().sun_light = s.commands.spawn(light.DirectionalLight{
		illuminance: 10000 // Bevy's light_consts::lux::AMBIENT_DAYLIGHT
	})
		.insert(light.DirectionalLightTexture{
			image: s.images.get_mut().add(mask_image(128, 128, checker))
			tiled: true
		})
		.insert(sun).id()
	// Spot light with a mask.
	s.probe.get_mut().spot = s.commands.spawn(light.SpotLight{
		color:               color.srgb(1, 1, 0.8)
		intensity:           10e6
		outer_angle:         0.25
		inner_angle:         0.25
		shadow_maps_enabled: true
	})
		.insert(light.SpotLightTexture{
			image: s.images.get_mut().add(mask_image(128, 128, half_disc))
		})
		.insert(transform.from_xyz(6, 1, 2).looking_at(math.Vec3{}, math.vec3_y)).id()
	// Blue point light with a cubemap mask, and its emissive bulb.
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 0.25 },
		mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			emissive: color.LinearRgba{0, 0, 300, 1}
		})})
		.insert(light.NotShadowCaster{})
		.insert(transform.from_xyz(0, 1.8, 0.01))
	cross := mask_image(96, 128, cross_minus_y)
	s.probe.get_mut().point = s.commands.spawn(light.PointLight{
		color:               color.srgb(0, 0, 1)
		intensity:           1e6
		shadow_maps_enabled: true
	})
		.insert(light.PointLightTexture{
			image:          s.images.get_mut().add(cross)
			cubemap_layout: .cross_vertical
		})
		.insert(transform.from_xyz(0, 1.8, 0.01).with_scale(math.Vec3{0.25, 0.25, 0.25})).id()
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 2.5, 9).looking_at(math.Vec3{}, math.vec3_y))
}

// Cycle captures the scene with the masks, removes them, and captures it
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
			s.commands.spawn(render.Screenshot{ path: capture_path(masked) })
		}
		12 {
			p := s.probe.get()
			if e := p.sun_light {
				s.commands.entity(e).remove[light.DirectionalLightTexture]()
			}
			if e := p.spot {
				s.commands.entity(e).remove[light.SpotLightTexture]()
			}
			if e := p.point {
				s.commands.entity(e).remove[light.PointLightTexture]()
			}
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path(unmasked) })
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

fn pixel(img &image.Image, m math.Mat4, p math.Vec3) ?[4]u8 {
	ndc := m.project_point3(p)
	if ndc.x < -0.98 || ndc.x > 0.98 || ndc.y < -0.98 || ndc.y > 0.98 {
		return none
	}
	x := (ndc.x * 0.5 + 0.5) * f32(img.width)
	y := (0.5 - ndc.y * 0.5) * f32(img.height)
	return img.pixel_rgba8(u32(x), u32(y))
}

// floor_point is where the directional light projects mask uv `uv` of tile
// (i, j) on the floor: Bevy's decal uv is local.xy * (-0.5, 0.5) + 0.5.
fn floor_point(sun transform.Transform, uv math.Vec2, i int, j int) math.Vec3 {
	local := math.Vec3{-(uv.x + f32(i) - 0.5) * 2, (uv.y + f32(j) - 0.5) * 2, 0}
	origin := sun.translation + sun.rotation.mul_vec3(local)
	dir := sun.rotation.mul_vec3(math.Vec3{0, 0, -1})
	t := (floor_y - origin.y) / dir.y
	return origin + dir.mul_scalar(t)
}

fn check(p &Probe) ! {
	m := p.clip_from_world
	with := image.decode(os.read_bytes(capture_path(masked))!, .png, false)!
	without := image.decode(os.read_bytes(capture_path(unmasked))!, .png, false)!
	// Directional: the floor under lit cells keeps its light, under dark
	// cells it loses it. Tile centres near the camera's view of the floor.
	mut lit_checked, mut dark_checked := 0, 0
	for i in -3 .. 4 {
		for j in -3 .. 4 {
			for c in 0 .. 4 {
				uv := [math.Vec2{0.25, 0.25}, math.Vec2{0.75, 0.75}, math.Vec2{0.75, 0.25},
					math.Vec2{0.25, 0.75}]![c]
				pos := floor_point(p.sun, uv, i, j)
				// Inside the turned room, away from its walls.
				room := math.quat_from_rotation_y(f32(-stdmath.pi / 3)).mul_vec3(pos)
				if stdmath.abs(room.x) > 5.5 || stdmath.abs(room.z) > 5.5 {
					continue
				}
				a := pixel(&with, m, pos) or { continue }
				b := pixel(&without, m, pos) or { continue }
				la, lb := luminance(a), luminance(b)
				if c < 2 {
					if la < lb * 0.8 {
						return error('a lit checker cell at ${pos} lost light (${a} against ${b})')
					}
					lit_checked++
				} else {
					if la > lb * 0.6 {
						return error('a dark checker cell at ${pos} is lit (${a} against ${b})')
					}
					dark_checked++
				}
			}
		}
	}
	if lit_checked < 4 || dark_checked < 4 {
		return error('only ${lit_checked} lit and ${dark_checked} dark checker cells visible')
	}
	// Point light: the cube top straight under it (its -Y face, black in
	// the mask) loses the blue it gets without the mask. The other lights
	// are white, so blue minus red is the blue light's share.
	top := math.Vec3{0, 1.5, 0.12}
	ta := pixel(&with, m, top) or { return error('the cube top is not visible') }
	tb := pixel(&without, m, top) or { return error('') }
	if int(tb[2]) - int(tb[0]) < 8 || int(ta[2]) - int(ta[0]) > 4 {
		return error('the point light mask leaves blue on the cube top under it (${ta} against ${tb})')
	}
	// Spot light: rays a little left of its axis (lit half of the mask) keep
	// their light on the cube, rays a little right (dark half) lose it.
	spot := transform.from_xyz(6, 1, 2).looking_at(math.Vec3{}, math.vec3_y)
	for side in [f32(-1), 1] {
		dir := spot.rotation.mul_vec3(math.Vec3{side * 0.12, 0, -1}.normalize())
		t := ray_cube(spot.translation, dir) or { return error('the spot light misses the cube') }
		pos := spot.translation + dir.mul_scalar(t)
		a := pixel(&with, m, pos) or { return error('the spot on the cube is not visible') }
		b := pixel(&without, m, pos) or { return error('') }
		la, lb := luminance(a), luminance(b)
		if side < 0 && la < lb * 0.8 {
			return error('the spot mask darkens its lit half at ${pos} (${a} against ${b})')
		}
		if side > 0 && la > lb - 20 {
			return error('the spot mask leaves its dark half lit at ${pos} (${a} against ${b})')
		}
	}
	mut darker, mut lit := 0, 0
	for y in 0 .. with.height {
		for x in 0 .. with.width {
			a := luminance(with.pixel_rgba8(x, y))
			b := luminance(without.pixel_rgba8(x, y))
			if b - a > 25 {
				darker++
			}
			if a - b > 25 {
				lit++
			}
		}
	}
	if darker < 500 {
		return error('the masks darken only ${darker} pixels')
	}
	if lit > darker / 50 {
		return error('${lit} pixels got brighter with the masks')
	}
	println('checker cells: ${lit_checked} lit, ${dark_checked} dark; ${darker} pixels darker with the masks')
}

// ray_cube intersects a ray with the turned 3 m cube (slab test in the cube's
// frame) and returns the distance to the first hit.
fn ray_cube(origin math.Vec3, dir math.Vec3) ?f32 {
	inv := math.quat_from_rotation_y(f32(-stdmath.pi / 3))
	o := inv.mul_vec3(origin)
	d := inv.mul_vec3(dir)
	mut near, mut far := f32(-1e9), f32(1e9)
	for axis in 0 .. 3 {
		oa := [o.x, o.y, o.z]![axis]
		da := [d.x, d.y, d.z]![axis]
		if stdmath.abs(da) < 1e-6 {
			if stdmath.abs(oa) > 1.5 {
				return none
			}
			continue
		}
		t1 := (-1.5 - oa) / da
		t2 := (1.5 - oa) / da
		near = f32(stdmath.max(near, stdmath.min(t1, t2)))
		far = f32(stdmath.min(far, stdmath.max(t1, t2)))
	}
	if near > far || far < 0 {
		return none
	}
	return near
}
