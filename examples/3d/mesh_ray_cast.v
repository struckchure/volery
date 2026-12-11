// mesh_ray_cast: a laser trapped in a box of six faint planes: a ray is cast
// against the meshes, reflected where it hits and cast again, up to 64
// times, and the path is drawn with gizmos under bloom (Bevy's
// 3d/mesh_ray_cast). The red laser moves by itself; a green one follows the
// cursor.
// Differences from Bevy: `picking.mesh_ray_cast` is a function over the
// world, not a system parameter, so the system takes the whole world, and Volery's gizmos have no
// `linestrip_gradient`, so each stretch of the path is one line in the
// colour of the hit it ends at. Volery's `Bloom` is off unless `enabled` is
// set and needs an `Hdr` camera.
// Bounded run: time moves 0.1 s a frame. Two captures, before and after the
// laser starts to move, must each show the red path where the ray casts put
// it, the second with its glow; every bounce must lie on a face of the box.
import os
import math as stdmath
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.gizmos
import volery.pkg.gizmos_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.picking
import volery.pkg.post_process
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const max_bounces = 64

const laser_speed = f32(0.03)

const window_width = 1280

const window_height = 720

const captures = ['build/mesh_ray_cast-a.png', 'build/mesh_ray_cast-b.png']

// 3 s in the laser still rests; 13 s in it has moved.
const capture_frames = [30, 130]

struct Probe {
mut:
	// The automatic laser's path this frame: its origin, then every hit.
	path            []math.Vec3
	paths           [][]math.Vec3 // the path at each capture
	clip_from_world math.Mat4
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for path in captures {
		os.rm(path) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'mesh_ray_cast'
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
		.add_plugins(gizmos_render.GizmoRenderPlugin{})
	a.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(camera.ClearColor{color.color_black})
		.insert_resource(Probe{})
	if !sdl.interactive() {
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 10}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.chain([ecs.system(BouncingRaycast{}), ecs.system(Capture{})]))
	if a.run().is_error() {
		eprintln('mesh_ray_cast exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('mesh_ray_cast: ${err}')
		exit(1)
	}
	println('MESH_RAY_CAST_PASS: the laser bounces ${max_bounces} times inside the box, is drawn where the ray casts put it, glows, and moves')
}

// BouncingRaycast has the whole world: the ray casts read every mesh, and
// the gizmos, the time, the cursor rays and the probe are taken from it.
struct BouncingRaycast {
mut:
	world ecs.WorldAccess
}

fn (mut s BouncingRaycast) run() ! {
	mut w := s.world.get_mut()
	elapsed := w.resource[vtime.Time[vtime.Empty]]().elapsed_secs()
	mut frame_access := w.resource_mut[gizmos.GizmoFrame]()
	mut frame := frame_access.get_mut()
	mut g := gizmos.new(mut frame, w.resource[gizmos.GizmoConfigStore]())

	// Cast an automatically moving ray and bounce it off of surfaces.
	t := f32(math.cos(math.max(elapsed - 4, 0) * laser_speed)) * f32(stdmath.pi)
	ray_pos := math.Vec3{f32(math.sin(t)), f32(math.cos(3 * t)) * 0.5, f32(math.cos(t))}.mul_scalar(0.5)
	ray_dir := math.dir3(ray_pos.mul_scalar(-1))!
	g.sphere(ray_pos, shape.Sphere{ radius: 0.1 }, color.color_white, gizmos.CurveOptions{})
	path := bounce_ray(shape.ray3d(ray_pos, ray_dir), w, mut g, color.Color(css.red))
	mut probe := w.resource_mut[Probe]()
	probe.get_mut().path = path

	// Cast a ray from the cursor and bounce it off of surfaces. The ray map
	// stores rays cast by the cursor.
	if ray_map := w.get_resource[picking.RayMap]() {
		for entry in ray_map.map.clone() {
			bounce_ray(entry.ray, w, mut g, color.Color(css.green))
		}
	}
}

// bounce_ray bounces a ray off of surfaces `max_bounces` times, draws its
// path and returns it.
fn bounce_ray(start shape.Ray3d, w &ecs.World, mut g gizmos.Gizmos, tint color.Color) []math.Vec3 {
	mut ray := start
	mut points := [ray.origin]
	mut colors := [color.srgb(30, 0, 0)]
	for i in 0 .. max_bounces {
		// Cast the ray and get the first hit.
		hits := picking.mesh_ray_cast(w, ray, picking.MeshRayCastSettings{})
		if hits.len == 0 {
			break
		}
		hit := hits[0].hit
		// Draw the point of intersection and add it to the list.
		brightness := 1 + 10 * (1 - f32(i) / f32(max_bounces))
		points << hit.point
		colors << color.color_black.mix(tint, brightness)
		g.sphere(hit.point, shape.Sphere{ radius: 0.005 }, color.color_black.mix(tint,
			brightness * 2), gizmos.CurveOptions{})
		// Reflect the ray off of the surface.
		ray.direction = math.dir3(ray.direction.as_vec3().reflect(hit.normal)) or { break }
		ray.origin = hit.point + ray.direction.as_vec3().mul_scalar(1e-6)
	}
	for i in 1 .. points.len {
		g.line(points[i - 1], points[i], colors[i])
	}
	return points
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

// run sets up the scene.
fn (mut s Setup) run() ! {
	// Make a box of planes facing inward so the laser gets trapped inside.
	plane_mesh := s.meshes.get_mut().add(mesh.plane(shape.Plane3d{}, mesh.PlaneMeshOptions{}))
	plane_material := s.materials.get_mut().add(pbr.StandardMaterial.from_color(color.Color(css.gray).with_alpha(0.01)))
	pi := f32(stdmath.pi)
	planes := [
		[math.Vec3{0, 0.5, 0}, math.vec3_x.mul_scalar(pi)],
		[math.Vec3{0, -0.5, 0}, math.Vec3{}],
		[math.Vec3{0.5, 0, 0}, math.vec3_z.mul_scalar(pi / 2)],
		[math.Vec3{-0.5, 0, 0}, math.vec3_z.mul_scalar(-pi / 2)],
		[math.Vec3{0, 0, 0.5}, math.vec3_x.mul_scalar(-pi / 2)],
		[math.Vec3{0, 0, -0.5}, math.vec3_x.mul_scalar(pi / 2)],
	]
	for plane in planes {
		s.commands.spawn(mesh.Mesh3d{plane_mesh})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{plane_material})
			.insert(transform.from_translation(plane[0]).with_rotation(math.quat_from_scaled_axis(plane[1])))
	}

	// Light
	s.commands.spawn(light.DirectionalLight{})
		.insert(transform.from_rotation(math.quat_from_euler(.xyz, -0.1, 0.2, 0)))

	// Camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(1.5, 1.5, 1.5).looking_at(math.Vec3{}, math.vec3_y))
		.insert(render.Hdr{})
		.insert(render.Tonemapping.tony_mc_mapface)
		.insert(post_process.Bloom{ enabled: true })
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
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
		p.paths << p.path.clone()
		v := render.context().views[0]
		p.clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
		s.commands.spawn(render.Screenshot{ path: captures[i] })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// captured is the pixel of a capture where a world point lands, moved by
// (dx, dy) window pixels.
fn captured(img &image.Image, m math.Mat4, p math.Vec3, dx f32, dy f32) []int {
	ndc := m.project_point3(p)
	fx := ndc.x * 0.5 + 0.5 + dx / window_width
	fy := 0.5 - ndc.y * 0.5 + dy / window_height
	q := img.pixel_rgba8(u32(fx * f32(img.width)), u32(fy * f32(img.height)))
	return [int(q[0]), int(q[1]), int(q[2])]
}

fn check(p &Probe) ! {
	if p.paths.len != captures.len {
		return error('${p.paths.len} captures, want ${captures.len}')
	}
	m := p.clip_from_world
	for i, path in p.paths {
		name := captures[i]
		// The box is closed: the ray never escapes, and every hit is on a face.
		if path.len != max_bounces + 1 {
			return error('${name}: the laser bounced ${path.len - 1} times, want ${max_bounces}')
		}
		for k in 1 .. path.len {
			hit := path[k]
			biggest := math.max(math.abs(hit.x), math.max(math.abs(hit.y), math.abs(hit.z)))
			if math.abs(biggest - 0.5) > 1e-3 {
				return error('${name}: bounce ${k} at ${hit} is not on a face of the box')
			}
			if path[k].distance(path[k - 1]) < 1e-3 {
				return error('${name}: bounce ${k} at ${hit} is where the ray started')
			}
		}
		img := image.decode(os.read_bytes(name)!, .png, false)!
		// The first stretches of the path are drawn in red.
		for k in 1 .. 4 {
			at := path[k - 1].lerp(path[k], 0.3)
			line := captured(&img, m, at, 0, 0)
			if line[0] < 150 || line[0] < line[1] + 30 || line[0] < line[2] + 30 {
				return error('${name}: pixel on stretch ${k} of the path is ${line}, want bright red')
			}
			if i == 0 {
				// At rest the path folds back onto itself, and its dim late
				// stretches are drawn over the bright first ones: no glow.
				continue
			}
			// Bloom spreads the bright stretches: the pixels a little to
			// either side of one are redder than the grey planes behind
			// (other stretches that happen to pass there are left out).
			a0 := m.project_point3(path[k - 1])
			a1 := m.project_point3(path[k])
			mut across := math.Vec2{(a1.y - a0.y) * window_height, (a1.x - a0.x) * window_width}
			across = across.normalize()
			mut redness := 0
			mut samples := 0
			for d in [f32(-6), -5, -4, -3, 3, 4, 5, 6] {
				beside := captured(&img, m, at, across.x * d, across.y * d)
				if beside[0] < 150 {
					redness += beside[0] - beside[1]
					samples++
				}
			}
			if samples < 4 || redness < samples * 3 {
				return error('${name}: the ${samples} pixels beside stretch ${k} are ${redness} redder than grey in all, want a red glow')
			}
		}
	}
	if p.paths[0][0].distance(p.paths[1][0]) < 0.02 {
		return error('the laser did not move: it starts at ${p.paths[0][0]} then ${p.paths[1][0]}')
	}
}
