// texture: ways to set up a textured material in 3D (Bevy's 3d/texture):
// three quads with the same texture, alpha blended and unlit. The first
// shows the texture as it is, the second modulates it with a half
// transparent red base colour, the third with blue.
// Bevy's logo image is not in the repo: a generated 4:1 image with a
// transparent background (a white disc and three white bars) stands in.
// Bounded run: on each quad it checks a texel inside the disc (white, red,
// blue) and that the transparent texels let what is behind show through.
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
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/texture.png'
const quad_width = f32(8)
const aspect = f32(0.25)
const tex_w = 256
const tex_h = 64
// z of the plain, the red and the blue quad
const quad_z = [f32(1.5), 0, -1.5]

struct Probe {
mut:
	clip_from_world math.Mat4
	captured        bool
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'texture'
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
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('texture exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('texture: ${err}')
		exit(1)
	}
	println('TEXTURE_PASS: plain, red and blue quads show the texture; transparent texels show through')
}

// logo_stand_in is the image used in place of Bevy's logo: 256 x 64, a
// transparent background with an opaque white disc on the left and three
// opaque white bars.
fn logo_stand_in() image.Image {
	mut img := image.Image.new(tex_w, tex_h, .rgba8_unorm_srgb)
	for y in 0 .. tex_h {
		for x in 0 .. tex_w {
			dx := x - 32
			dy := y - 32
			in_disc := dx * dx + dy * dy <= 24 * 24
			in_bar := x >= 80 && (x - 80) % 64 < 32 && y >= 8 && y < 56
			if in_disc || in_bar {
				o := (y * tex_w + x) * 4
				img.data[o] = 255
				img.data[o + 1] = 255
				img.data[o + 2] = 255
				img.data[o + 3] = 255
			}
		}
	}
	return img
}

// quad_transform places the quad at depth `z`, leaning back.
fn quad_transform(z f32) transform.Transform {
	return transform.from_xyz(0, 0, z).with_rotation(math.quat_from_rotation_x(-f32(stdmath.pi) / 5))
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	images    ecs.ResMut[asset.Assets[image.Image]]
}

// run sets up a scene with textured entities.
fn (mut s Setup) run() ! {
	// The texture (Bevy loads its logo through the asset server).
	texture_handle := s.images.get_mut().add(logo_stand_in())
	// create a new quad mesh. this is what we will apply the texture to
	quad_handle := s.meshes.get_mut().add(mesh.rectangle(shape.Rectangle{
		half_size: math.Vec2{quad_width / 2, quad_width * aspect / 2}
	}))
	mut materials := s.materials.get_mut()
	// this material renders the texture normally
	material_handle := materials.add(pbr.StandardMaterial{
		base_color_texture: pbr.MaterialTexture{
			handle: texture_handle
		}
		alpha_mode:         .blend
		unlit:              true
	})
	// this material modulates the texture to make it red (and slightly transparent)
	red_material_handle := materials.add(pbr.StandardMaterial{
		base_color:         color.srgba(1, 0, 0, 0.5)
		base_color_texture: pbr.MaterialTexture{
			handle: texture_handle
		}
		alpha_mode:         .blend
		unlit:              true
	})
	// and lets make this one blue! (and also slightly transparent)
	blue_material_handle := materials.add(pbr.StandardMaterial{
		base_color:         color.srgba(0, 0, 1, 0.5)
		base_color_texture: pbr.MaterialTexture{
			handle: texture_handle
		}
		alpha_mode:         .blend
		unlit:              true
	})
	// textured quad - normal, then the two modulated ones
	for i, m in [material_handle, red_material_handle, blue_material_handle] {
		s.commands.spawn(mesh.Mesh3d{quad_handle})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{m})
			.insert(quad_transform(quad_z[i]))
	}
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(3, 5, 8).looking_at(math.Vec3{}, math.vec3_y))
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
	n := s.frames.get().count
	if n == 10 {
		ctx := render.context()
		if ctx.views.len != 1 {
			return error('expected one view, got ${ctx.views.len}')
		}
		v := ctx.views[0]
		mut p := s.probe.get_mut()
		p.clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
		p.captured = true
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 16 {
		s.exit.write(app.AppExit.success())
	}
}

// pixel returns the capture's pixel where world point `p` projects.
fn pixel(img &image.Image, m math.Mat4, p math.Vec3) [4]u8 {
	ndc := m.project_point3(p)
	x := (ndc.x * 0.5 + 0.5) * f32(img.width)
	y := (0.5 - ndc.y * 0.5) * f32(img.height)
	return img.pixel_rgba8(u32(x), u32(y))
}

// texel_at is the world position of texel (x, y) of the quad at depth `z`.
fn texel_at(z f32, x f32, y f32) math.Vec3 {
	u := x / tex_w
	v := y / tex_h
	return quad_transform(z).transform_point(math.Vec3{(u - 0.5) * quad_width, (0.5 - v) * quad_width * aspect, 0})
}

fn check(p &Probe) ! {
	if !p.captured {
		return error('no capture')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	m := p.clip_from_world
	// Texel (32, 32) is the middle of the disc.
	plain := pixel(&img, m, texel_at(quad_z[0], 32, 32))
	if plain[0] < 150 || stdmath.abs(int(plain[0]) - int(plain[1])) > 8
		|| stdmath.abs(int(plain[0]) - int(plain[2])) > 8 {
		return error('disc on the plain quad is ${plain}, want white')
	}
	red := pixel(&img, m, texel_at(quad_z[1], 32, 32))
	if int(red[0]) < int(red[1]) + 80 || int(red[0]) < int(red[2]) + 80 {
		return error('disc on the red quad is ${red}, want red')
	}
	blue := pixel(&img, m, texel_at(quad_z[2], 32, 32))
	if int(blue[2]) < int(blue[0]) + 80 || int(blue[2]) < int(blue[1]) + 80 {
		return error('disc on the blue quad is ${blue}, want blue')
	}
	// Texel (128, 32) is between two bars: transparent, and nothing is
	// behind it but the clear colour.
	for i, z in quad_z {
		gap := pixel(&img, m, texel_at(z, 128, 32))
		if gap[0] > 70 || gap[1] > 70 || gap[2] > 70 {
			return error('transparent texel of quad ${i} is ${gap}, want the clear colour behind it')
		}
	}
	// The blue quad's first bar is behind a bar of the red quad: the half
	// transparent red blends over the blue.
	both := pixel(&img, m, texel_at(quad_z[2], 96, 32))
	if both[0] < 100 || both[2] < 90 || both[1] > 80 {
		return error('blue bar seen through the red quad is ${both}, want purple')
	}
}
