// mesh2d_arcs: circular sectors and segments with growing angles, textured
// with a mask UV mapping, and the bounds of each drawn with gizmos (Bevy's
// 2d/mesh2d_arcs). Bevy's icon is not in this repository, so the shapes show
// assets/textures/volery_test.png. Top row: sectors from 1/8 to a whole turn,
// growing clockwise from north. Bottom row: segments of the same turns,
// rotated by 90 degrees. Red: each shape's AABB; blue: its bounding circle.
// Bounded run: it captures a frame and checks that each sector covers the
// turn it should and no more, that the whole-turn shapes are discs, and that
// the bounds are drawn where `aabb_2d` and `bounding_circle` put them.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.basic
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.gizmos
import volery.pkg.gizmos_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.sprite_render
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/mesh2d_arcs.png'
const texture = 'textures/volery_test.png'
const win_w = 1280
const win_h = 720
const num_slices = 8
const spacing_x = f32(100)
const offset_x = spacing_x * f32(num_slices - 1) / 2
const radius = f32(40)

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'mesh2d_arcs'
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
	a.add_plugins(sprite_render.ColorMaterialPlugin{})
		.add_plugins(gizmos_render.GizmoRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(DrawBoundsSystem{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('mesh2d_arcs exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('mesh2d_arcs: ${err}')
		exit(1)
	}
	println('MESH2D_ARCS_PASS: sectors and segments cover their turns, bounds drawn around them')
}

type BoundedShape = shape.CircularSector | shape.CircularSegment

// DrawBounds marks a shape whose bounds are drawn (Bevy's generic
// `DrawBounds<Shape>`; one component over both shapes here).
struct DrawBounds {
	shape BoundedShape
}

fn (b DrawBounds) aabb_2d(iso math.Isometry2d) shape.Aabb2d {
	return match b.shape {
		shape.CircularSector { b.shape.aabb_2d(iso) }
		shape.CircularSegment { b.shape.aabb_2d(iso) }
	}
}

fn (b DrawBounds) bounding_circle(iso math.Isometry2d) shape.BoundingCircle {
	return match b.shape {
		shape.CircularSector { b.shape.bounding_circle(iso) }
		shape.CircularSegment { b.shape.bounding_circle(iso) }
	}
}

fn sector_at(i int) (shape.CircularSector, f32, math.Vec2) {
	fraction := f32(i + 1) / num_slices
	sector := shape.circular_sector_from_turns(radius, fraction)
	// We want to rotate the circular sector so that the sectors appear clockwise from north.
	return sector, -sector.half_angle(), math.Vec2{spacing_x * f32(i) - offset_x, 50}
}

fn segment_at(i int) (shape.CircularSegment, f32, math.Vec2) {
	fraction := f32(i + 1) / num_slices
	// For the circular segment, we will draw the texture charging forward,
	// which requires rotating the shape and texture by 90 degrees.
	return shape.circular_segment_from_turns(radius, fraction), -f32(stdmath.pi) / 2, math.Vec2{spacing_x * f32(i) - offset_x, -50}
}

struct Setup {
	server ecs.Res[asset.AssetServer]
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
}

fn (mut s Setup) run() ! {
	material := s.materials.get_mut().add(sprite_render.ColorMaterial.from_texture(s.server.get().load[image.Image](texture)))

	s.commands.spawn(camera.Camera2d{})
		.insert(camera.Camera{ clear_color: camera.clear_custom(color.Color(basic.gray)) })
		.insert(render.Tonemapping.none)

	// This draws num_slices copies of the texture as circular sectors and
	// segments, with successively larger angles up to a complete circle.
	for i in 0 .. num_slices {
		sector, sector_angle, sector_pos := sector_at(i)
		// We must rotate it both in the Transform and in the mesh's UV mappings.
		s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(mesh.circular_sector(sector,
			uv_angle: sector_angle
		))})
			.insert(sprite_render.MeshMaterial2d{material})
			.insert(transform.Transform{
				translation: math.Vec3{sector_pos.x, sector_pos.y, 0}
				rotation:    math.quat_from_rotation_z(sector_angle)
			})
			.insert(DrawBounds{sector})

		segment, segment_angle, segment_pos := segment_at(i)
		// The angle is not the angle of the texture itself, rather it is the
		// angle at which the vertices are mapped onto the texture, so it is
		// the negative of what you might otherwise expect.
		s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(mesh.circular_segment(segment,
			uv_angle: -segment_angle
		))})
			.insert(sprite_render.MeshMaterial2d{material})
			.insert(transform.Transform{
				translation: math.Vec3{segment_pos.x, segment_pos.y, 0}
				rotation:    math.quat_from_rotation_z(segment_angle)
			})
			.insert(DrawBounds{segment})
	}
}

// DrawBoundsSystem draws each shape's AABB in red and bounding circle in
// blue (Bevy's `draw_bounds`). It takes the gizmos from the world, as
// examples/3d/mesh_ray_cast.v does.
struct DrawBoundsSystem {
mut:
	world ecs.WorldAccess
}

fn (mut s DrawBoundsSystem) run() ! {
	mut w := s.world.get_mut()
	mut frame_access := w.resource_mut[gizmos.GizmoFrame]()
	mut frame := frame_access.get_mut()
	mut g := gizmos.new(mut frame, w.resource[gizmos.GizmoConfigStore]())
	id := w.register_component[DrawBounds]()
	for e in w.entities_with_id(id) {
		bounds := w.get[DrawBounds](e) or { continue }
		tr := w.get[transform.Transform](e) or { continue }
		_, _, angle := tr.rotation.to_euler(.xyz)
		iso := math.isometry2d(math.Vec2{tr.translation.x, tr.translation.y}, math.rot2_radians(angle))
		aabb := bounds.aabb_2d(iso)
		size := aabb.half_size().mul_scalar(2)
		g.rect_2d(aabb.center(), shape.rectangle(size.x, size.y), color.Color(basic.red))
		circle := bounds.bounding_circle(iso)
		g.circle_2d(circle.center, circle.radius(), color.Color(basic.blue), gizmos.CurveOptions{})
	}
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands ecs.Commands
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	if n == 30 {
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 36 {
		s.exit.write(app.AppExit.success())
	}
}

// sample returns the captured pixel at a world position (Camera2d at the
// origin; the capture may be larger than the window on a high-density display).
fn sample(img &image.Image, p math.Vec2) [4]u8 {
	px := u32(f32(img.width) / 2 + p.x * f32(img.width) / win_w)
	py := u32(f32(img.height) / 2 - p.y * f32(img.height) / win_h)
	return img.pixel_rgba8(px, py)
}

fn is_background(p [4]u8) bool {
	return p[0] >= 124 && p[0] <= 132 && p[1] >= 124 && p[1] <= 132 && p[2] >= 124 && p[2] <= 132
}

// Lines is the gizmo outlines of one shape, to keep sample points off them.
struct Lines {
	aabb   shape.Aabb2d
	circle shape.BoundingCircle
}

fn (l Lines) near(p math.Vec2) bool {
	margin := f32(4)
	min := l.aabb.min
	max := l.aabb.max
	inside_x := p.x > min.x - margin && p.x < max.x + margin
	inside_y := p.y > min.y - margin && p.y < max.y + margin
	near_rect := (inside_y && (abs(p.x - min.x) < margin || abs(p.x - max.x) < margin))
		|| (inside_x && (abs(p.y - min.y) < margin || abs(p.y - max.y) < margin))
	d := (p - l.circle.center).length()
	return near_rect || abs(d - l.circle.radius()) < margin
}

fn abs(v f32) f32 {
	return if v < 0 { -v } else { v }
}

fn check() ! {
	shot := image.decode(os.read_bytes(capture)!, .png, false)!
	for i in 0 .. num_slices {
		sector, angle, pos := sector_at(i)
		b := DrawBounds{sector}
		iso := math.isometry2d(pos, math.rot2_radians(angle))
		lines := Lines{b.aabb_2d(iso), b.bounding_circle(iso)}
		turn := f32(i + 1) / num_slices
		// Points at 3/4 of the radius, every 1/32 turn clockwise from north,
		// skipping those near a wedge edge or a gizmo line.
		mut drawn := 0
		mut empty := 0
		for k in 0 .. 32 {
			t := (f32(k) + 0.5) / 32
			if abs(t - turn) < 0.03 || t < 0.03 || t > 0.97 {
				continue
			}
			a := f32(2 * stdmath.pi) * t
			p := pos + math.Vec2{f32(stdmath.sin(a)), f32(stdmath.cos(a))}.mul_scalar(radius * 0.75)
			if lines.near(p) {
				continue
			}
			bg := is_background(sample(shot, p))
			if t < turn && bg {
				return error('sector ${i + 1}/8 is missing at ${t:.3} of a turn from north')
			}
			if t > turn && !bg {
				return error('sector ${i + 1}/8 covers ${t:.3} of a turn from north')
			}
			if t < turn {
				drawn++
			} else {
				empty++
			}
		}
		if drawn == 0 || (i < num_slices - 1 && empty == 0) {
			return error('sector ${i + 1}/8: only ${drawn} drawn and ${empty} empty points checked')
		}
	}
	// The whole-turn segment is a disc; the 1/8 segment is a thin sliver,
	// so the middle of its circle stays empty.
	_, _, full_pos := segment_at(num_slices - 1)
	if is_background(sample(shot, full_pos)) {
		return error('the whole-turn segment has a hole at its centre')
	}
	_, _, thin_pos := segment_at(0)
	if !is_background(sample(shot, thin_pos + math.Vec2{0, 12})) {
		return error('the 1/8 segment covers the middle of its circle')
	}
	// The gizmos: red and blue pixels around the shapes.
	mut red := 0
	mut blue := 0
	for y := -100; y <= 100; y += 1 {
		for x := -400; x <= 400; x += 1 {
			p := sample(shot, math.Vec2{f32(x), f32(y)})
			if p[0] > 180 && p[1] < 80 && p[2] < 80 {
				red++
			}
			if p[2] > 180 && p[0] < 80 && p[1] < 80 {
				blue++
			}
		}
	}
	if red < 200 || blue < 200 {
		return error('the bounds are not drawn: ${red} red and ${blue} blue pixels')
	}
}
