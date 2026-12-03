// extended_material_2d (Volery example; Bevy 0.20 has `ExtendedMaterial2d` but
// no example for it): a red `ColorMaterial` quad extended by a shader,
// assets/shaders/extended_material_2d.glsl, that reuses ColorMaterial's
// fragment steps and paints black vertical stripes. Bounded run: it checks
// that the quad alternates red and black across its width.
import os
import volery
import volery.assets.shaders.gen
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.material
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.sprite_render
import volery.pkg.window

const capture = 'build/extended_material_2d.png'
const stripes = 4

// StripeExtension is the extension's data: its uniform is binding 100.
@[volery.sprite_render.MaterialExtension2d(fragment: 'shaders/extended_material_2d.glsl')]
struct StripeExtension {
	stripes f32 @[material.Uniform: 100]
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'extended_material_2d'
				resolution: window.WindowResolution.new(400, 300)
			}
		})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(render.ShaderVariantsPlugin{
		table: gen.table()
	})
		.add_plugins(sprite_render.ExtendedMaterial2dPlugin[StripeExtension]{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('extended_material_2d exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('extended_material_2d: ${err}')
		exit(1)
	}
	println('EXTENDED_MATERIAL_2D_PASS: red quad with black stripes')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[sprite_render.ExtendedMaterial2d[sprite_render.ColorMaterial, StripeExtension]]]
}

fn (mut s Setup) run() ! {
	quad := s.meshes.get_mut().add(mesh.rectangle(shape.Rectangle{}))
	mat := s.materials.get_mut().add(sprite_render.ExtendedMaterial2d[sprite_render.ColorMaterial, StripeExtension]{
		base:      sprite_render.ColorMaterial{
			color: color.linear_rgba(1, 0, 0, 1)
		}
		extension: StripeExtension{
			stripes: stripes
		}
	})
	s.commands.spawn(mesh.Mesh2d{quad}).insert(sprite_render.CustomMeshMaterial2d[sprite_render.ExtendedMaterial2d[sprite_render.ColorMaterial, StripeExtension]]{mat})
	// A 2 x 1.5 world view: the unit quad covers the middle half.
	cam := s.commands.spawn(camera.Camera2d{})
	cam.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{
		near:         -1000
		scaling_mode: camera.ScalingMode{
			kind: .fixed
			a:    2
			b:    1.5
		}
	}))
	cam.insert(camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0.2)) })
	cam.insert(render.Tonemapping.none)
	cam.insert(render.Msaa.off)
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	if n == 8 {
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 14 {
		s.exit.write(app.AppExit.success())
	}
}

// check samples the middle row: inside each stripe period the first half
// is red and the second black; outside the quad is the blue clear colour.
fn check() ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	y := img.height / 2
	px_at := fn [img, y] (u f32) [4]u8 {
		// u across the quad (0..1) to the window: the quad spans x in [-0.5, 0.5]
		// of a 2-wide view, so the middle half of the image.
		x := (0.25 + 0.5 * u) * f32(img.width)
		return img.pixel_rgba8(u32(x), y)
	}
	for k in 0 .. stripes {
		red := px_at((f32(k) + 0.25) / f32(stripes))
		black := px_at((f32(k) + 0.75) / f32(stripes))
		if red[0] < 200 || red[1] > 30 || red[2] > 30 {
			return error('stripe ${k}: ${red} is not red')
		}
		if black[0] > 30 || black[1] > 30 || black[2] > 30 {
			return error('stripe ${k}: ${black} is not black')
		}
	}
	outside := img.pixel_rgba8(u32(img.width / 10), y)
	if outside[2] < 40 || outside[0] > 30 {
		return error('outside the quad ${outside} is not the clear colour')
	}
}
