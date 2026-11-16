// sprites: sprite features in one scene: texture atlas, flips, 9-slicing,
// tiling, instancing and wireframe. Writes build/phase6-sprites.png.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.material
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shader
import volery.pkg.shape
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.transform
import volery.pkg.window

fn main() {
	os.mkdir_all('build') or { panic(err) }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'Phase 6 canonical sprites'
				resolution:   window.WindowResolution.new(640, 480)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
	// Bound generic-chain expansion on the pinned compiler.
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(sprite_render.Material2dPlugin[PatternMaterial]{
			shader_module: 'sprite_render::custom_material2d'
		})
		.add_plugins(sprite_render.Wireframe2dPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('canonical sprite probe exited with an application error')
		exit(1)
	}
}

struct Setup {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
	layouts  ecs.ResMut[asset.Assets[image.TextureAtlasLayout]]
	meshes   ecs.ResMut[asset.Assets[mesh.Mesh]]
	patterns ecs.ResMut[asset.Assets[PatternMaterial]]
}

@[volery.sprite_render.Material2d(fragment: '', alpha: .blend)]
struct PatternMaterial {
	tint      math.Vec4 @[material.Uniform: 0]
	checkered bool      @[material.Key]
}

fn (m PatternMaterial) specialize(mut s pbr.MaterialSpecialization) {
	if m.checkered {
		s.shader_defs << shader.def('CHECKERED')
	}
}

fn (mut s Setup) run() ! {
	mut pixels := image.Image.new(32, 16, .rgba8_unorm_srgb)
	for y in 0 .. 16 {
		for x in 0 .. 32 {
			offset := (y * 32 + x) * 4
			pixels.data[offset] = if x < 16 { u8(240) } else { u8(40) }
			pixels.data[offset + 1] = if y < 8 { u8(220) } else { u8(60) }
			pixels.data[offset + 2] = if (x / 4 + y / 4) % 2 == 0 { u8(240) } else { u8(40) }
			pixels.data[offset + 3] = 255
		}
	}
	texture := s.images.get_mut().add(pixels)
	layout := s.layouts.get_mut().add(image.TextureAtlasLayout.from_grid([u32(16), 16]!, 2, 1, none, none))
	for i in 0 .. 4 {
		mode := match i {
			2 {
				sprite.SpriteImageMode(sprite.Sliced{
					slicer: sprite.TextureSlicer{
						border:            sprite.BorderRect{ left: 4, right: 4, top: 4, bottom: 4 }
						center_scale_mode: sprite.Tile{}
					}
				})
			}
			3 { sprite.SpriteImageMode(sprite.Tiled{ tile_x: true, tile_y: true }) }
			else { sprite.SpriteImageMode(sprite.Auto{}) }
		}
		e := s.commands.spawn(sprite.Sprite{
			image:         texture
			texture_atlas: sprite.TextureAtlas{ layout: layout, index: i % 2 }
			custom_size:   math.Vec2{100, 72}
			flip_x:        i == 1
			image_mode:    mode
		})
		e.insert(transform.Transform{ translation: math.Vec3{-180 + f32(i) * 120, 90, 0} })
		if i == 0 {
			e.insert(sprite_render.Wireframe2d{})
		}
	}
	mut chunk := sprite_render.TilemapChunk.new(texture, 8, 2, math.Vec2{32, 32})!
	for y in 0 .. 2 {
		for x in 0 .. 8 {
			if x == 3 {
				continue
			}
			offset := f32((x + y) % 2) * 16
			chunk.set(x, y, sprite_render.Tile{ source: math.rect(offset, 0, offset + 16, 16) })!
		}
	}
	e := s.commands.spawn(chunk)
	e.insert(transform.Transform{ translation: math.Vec3{-112, -40, 0} })
	mut batch := sprite_render.InstanceSprites.new(texture)
	mut items := []sprite_render.QuadInstance{}
	for i in 0 .. 8 {
		items << sprite_render.QuadInstance{
			local_from_instance: math.mat4_from_scale_rotation_translation(math.Vec3{16, 16, 1}, math.quat_identity,
				math.Vec3{-240 + f32(i) * 20, -100, 0})
		}
	}
	batch.replace(items)!
	s.commands.spawn(batch)
	quad := s.meshes.get_mut().add(mesh.rectangle(shape.Rectangle{}))
	for i in 0 .. 2 {
		pattern := s.patterns.get_mut().add(PatternMaterial{
			tint:      math.Vec4{0.3, 0.8, 0.5, 1}
			checkered: i == 1
		})
		s.commands.spawn(mesh.Mesh2d{quad})
			.insert(sprite_render.CustomMeshMaterial2d[PatternMaterial]{pattern})
			.insert(transform.Transform{
				translation: math.Vec3{-60 + f32(i) * 120, -150, 0}
				scale:       math.Vec3{80, 48, 1}
			})
	}
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if s.frames.get().count == 12 {
		// Actual canonical sorted-phase batching, not an assumed instance API.
		ctx := render.context()
		assert ctx.views.len == 1
		state := pbr.mesh_material_state()
		key := render.ViewKey(ctx.views[0].entity.to_bits())
		phase := render.render_phases().sorted_phase(state.transparent_2d_id).get(key) or {
			return error('missing canonical transparent 2D phase')
		}
		mut instanced := false
		for item in phase.items {
			if item.batch_len() >= 8 {
				instanced = true
			}
		}
		assert instanced, 'identical retained quads must produce an actual instanced phase draw'
		s.commands.spawn(render.Screenshot{ path: 'build/phase6-sprites.png' })
	}
	if s.frames.get().count >= 20 {
		s.exit.write(app.AppExit.success())
	}
}
