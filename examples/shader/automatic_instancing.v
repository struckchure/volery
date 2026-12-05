// automatic_instancing (Bevy's `examples/shader/automatic_instancing.rs`):
// a grid of cubes with one mesh and one material is drawn as one instanced
// draw, and each cube takes its colour from the texel of an image its
// `MeshTag` names, read in the vertex stage through
// assets/shaders/automatic_instancing.glsl. The cubes wave in a spiral.
// Where the backend has compute (Metal, D3D11, GL 4.3) the per-instance
// data is built on the GPU (Bevy's `PreprocessingOnly`); with
// `--cpu-instancing` (or on GL 4.1) the CPU builds it.
//
// Bounded run: it captures frame 30 and checks the image's four coloured
// quadrants reach the cubes, and that the GPU path was in use where the
// backend has compute. Simplified from Bevy: a generated 128 x 128 image
// (four coloured quadrants and a white disc) instead of the 256 x 256 Bevy
// icon, so 16 384 cubes twice Bevy's size and spacing, over the same area.
import math as stdmath
import os
import volery
import volery.assets.shaders.gen
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const capture_dir = 'build/automatic_instancing'

// We're hardcoding the image dimensions for simplicity.
const image_size = 128

// CustomMaterial is the data passed to the shader: an image sampled in the
// vertex stage.
@[volery.pbr.Material(fragment: 'shaders/automatic_instancing.glsl')]
struct CustomMaterial {
	image ?asset.Handle[image.Image] @[material.Texture: 0; material.Sampler: 1]
}

// specialize reads only the position, at shader location 0.
fn (m &CustomMaterial) specialize(mut d pbr.MaterialSpecialization) {
	d.vertex_attributes = [mesh.attribute_position.at_shader_location(0)]
}

struct Probe {
mut:
	clip_from_world math.Mat4
	gpu_built       bool
	compute         bool
}

fn main() {
	cpu := '--cpu-instancing' in os.args
	os.mkdir_all(capture_dir) or { panic(err) }
	os.rm(capture_path(cpu)) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'automatic_instancing'
				resolution: window.WindowResolution.new(640, 480)
			}
		})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	// Two chains: one longer chain of generic calls exhausts the pinned V's
	// memory (spikes/v_capabilities).
	a.add_plugins(render.ShaderVariantsPlugin{
		table: gen.table()
	})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.add_plugins(pbr.MeshMaterialPlugin{
			use_gpu_instance_buffer_builder: !cpu
		})
		.add_plugins(pbr.MaterialPlugin[CustomMaterial]{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Update{}))
		.add_systems(app.update, ecs.system(Script{
			cpu: cpu
		}))
	if a.run().is_error() {
		eprintln('automatic_instancing exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe](), cpu) or {
		eprintln('automatic_instancing: ${err}')
		exit(1)
	}
	println('AUTOMATIC_INSTANCING_PASS: the tags colour the cubes (instance data built on the ${if a.world().resource[Probe]().gpu_built {
		'GPU'
	} else {
		'CPU'
	}})')
}

fn capture_path(cpu bool) string {
	return os.join_path(capture_dir, if cpu { 'cpu.png' } else { 'gpu.png' })
}

// quadrant_colors are the image's quadrants: top left, top right, bottom
// left, bottom right.
const quadrant_colors = [[u8(230), 40, 40]!, [u8(40), 200, 40]!, [u8(40), 70, 230]!,
	[u8(230), 210, 40]!]

// external_image stands in for Bevy's icon: four coloured quadrants and a
// white disc in the middle.
fn external_image() image.Image {
	mut img := image.Image.new(u32(image_size), u32(image_size), .rgba8_unorm_srgb)
	half := image_size / 2
	for y in 0 .. image_size {
		for x in 0 .. image_size {
			dx, dy := x - half, y - half
			c := if dx * dx + dy * dy < 18 * 18 {
				[u8(255), 255, 255]!
			} else {
				quadrant_colors[(if y < half { 0 } else { 2 }) + (if x < half { 0 } else { 1 })]
			}
			o := (y * image_size + x) * 4
			img.data[o] = c[0]
			img.data[o + 1] = c[1]
			img.data[o + 2] = c[2]
			img.data[o + 3] = 255
		}
	}
	return img
}

// Setup spawns an instanced grid of cubes, each coloured by the texel its
// `MeshTag` names, and a camera (Bevy's `setup`).
struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[CustomMaterial]]
	images    ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut s Setup) run() ! {
	// The image is the external data the material samples in the vertex
	// shader.
	img := s.images.get_mut().add(external_image())
	// Our single mesh handle that will be instanced.
	mesh_handle := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.01, 0.01, 0.01}
	}))
	// For automatic instancing to take effect, every instance uses the same
	// mesh handle and material handle. It works with any material,
	// `StandardMaterial` included; this custom one shows `MeshTag`.
	material_handle := s.materials.get_mut().add(CustomMaterial{
		image: img
	})
	total_pixels := image_size * image_size
	for index in 0 .. total_pixels {
		// x goes left to right, y goes top to bottom.
		x := index % image_size
		y := index / image_size
		// Centred world coordinates.
		world_x := (f32(x) - f32(image_size) / 2) / 25
		world_y := -((f32(y) - f32(image_size) / 2) / 25)
		s.commands.spawn(mesh.Mesh3d{mesh_handle})
			.insert(pbr.MeshMaterial3d[CustomMaterial]{material_handle})
			.insert(mesh.MeshTag{u32(index)})
			.insert(transform.from_xyz(world_x, world_y, 0))
	}
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 0, 5).looking_at(math.Vec3{}, math.vec3_y))
}

struct CubeItem {
	tag &mesh.MeshTag
mut:
	tf &transform.Transform
}

// Update animates the z positions in a spiral (Bevy's `update`). Bounded
// runs use the frame count for the time, so captures are repeatable.
struct Update {
mut:
	clock  ecs.Res[vtime.Time[vtime.Empty]]
	frames ecs.Res[app.FrameCount]
	cubes  ecs.Query[CubeItem]
}

fn (mut s Update) run() ! {
	t := if sdl.interactive() {
		s.clock.get().elapsed_secs()
	} else {
		f32(s.frames.get().count) / 60
	}
	for mut item in s.cubes.iter_mut() {
		item.tf.translation.z = f32(stdmath.sin(t + f32(item.tag.value) * 0.01))
	}
}

// Script captures frame 30 and exits.
struct Script {
	cpu bool
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Script) run() ! {
	if sdl.interactive() {
		return
	}
	match s.frames.get().count {
		30 {
			ctx := render.context()
			v := ctx.views[0]
			mut p := s.probe.get_mut()
			p.clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
			p.gpu_built = pbr.mesh_material_state().instances_built_on_gpu()
			p.compute = render.storage_buffers_supported()
			s.commands.spawn(render.Screenshot{ path: capture_path(s.cpu) })
		}
		36 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

// check finds each quadrant's colour around a point inside it, and the
// white disc in the middle; it also checks which path built the instances.
fn check(p &Probe, cpu bool) ! {
	img := image.decode(os.read_bytes(capture_path(cpu))!, .png, false)!
	if cpu && p.gpu_built {
		return error('--cpu-instancing still built the instances on the GPU')
	}
	if !cpu && p.gpu_built != p.compute {
		return error('instances built on the GPU: ${p.gpu_built}, compute available: ${p.compute}')
	}
	mut points := [][2]f32{}
	for i in 0 .. 4 {
		points << [if i % 2 == 0 { f32(-1.3) } else { f32(1.3) },
			if i < 2 { f32(1.3) } else { f32(-1.3) }]!
	}
	points << [f32(0), 0]!
	for i, pt in points {
		ndc := p.clip_from_world.project_point3(math.Vec3{pt[0], pt[1], 0})
		cx := int((ndc.x * 0.5 + 0.5) * f32(img.width))
		cy := int((0.5 - ndc.y * 0.5) * f32(img.height))
		mut lit, mut matching := 0, 0
		for y in cy - 30 .. cy + 30 {
			for x in cx - 30 .. cx + 30 {
				px := img.pixel_rgba8(u32(x), u32(y))
				r, g, b := int(px[0]), int(px[1]), int(px[2])
				if r + g + b < 250 {
					continue // background between the cubes
				}
				lit++
				ok := match i {
					0 { r > 2 * g && r > 2 * b }
					1 { g > 2 * r && g > 2 * b }
					2 { b > 2 * r && b > g }
					3 { r > 2 * b && g > 2 * b }
					// White, or white over the background at a cube's edge.
					else { b > 100 && r * 10 > b * 8 && g * 10 > b * 8 && b * 10 > r * 8 }
				}
				if ok {
					matching++
				}
			}
		}
		// The wave moves quadrant cubes over the disc's edge (about a fifth
		// of its window); the quadrants' windows stay inside them.
		share := if i == 4 { 75 } else { 90 }
		if lit < 300 || matching * 100 < lit * share {
			return error('region ${i} at (${cx}, ${cy}): ${matching} of ${lit} lit pixels have the tag colour')
		}
	}
}
