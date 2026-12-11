// texture_atlas: four texture atlases (sprite sheets) built at run time from
// a folder of separate sprites (Bevy's 2d/texture_atlas), with and without
// padding and with linear and nearest sampling, to show how padding stops
// neighbouring sprites bleeding into each other. The unpadded and padded
// linear atlases are drawn below; one sprite (the vendor) is drawn large
// from each of the four.
// Bevy's RPG sprites are not in this repository; assets/textures/sprite_parts
// holds a few generated ones (a vendor figure, props, tiles and a gem). The
// atlases are drawn at twice their size rather than half, as these are
// smaller, and the labels are printed instead of drawn as `Text2d`.
// Volery has no `TextureAtlasSources`: the builder keeps the input order,
// so the vendor's atlas index is its place among the folder's images.
// Bounded run: once the folder has loaded and the atlases are drawn it
// captures them and checks the layouts, that the nearest sprites show the
// vendor's pixels, and that without padding the linear sprite takes colour
// from its neighbour at its right edge while the padded one does not.
import math as stdmath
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
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.state
import volery.pkg.transform
import volery.pkg.window

const win_w = 1280
const win_h = 720
const folder_path = 'textures/sprite_parts'
const vendor_path = 'textures/sprite_parts/chars/vendor.png'
const capture = 'build/texture_atlas.png'
const base_y = f32(80) // y position of the large sprites
const sprite_scale = f32(3)
const atlas_scale = f32(2)

enum AppState {
	setup
	finished
}

// RpgSpriteFolder holds the folder's handle while it loads.
struct RpgSpriteFolder {
	handle asset.Handle[asset.LoadedFolder]
}

// Config is one of the four atlases, as the check needs it.
struct Config {
	label   string
	x       f32
	padded  bool
	linear  bool
	layout  image.TextureAtlasLayout
	vendor  int // the vendor's index in the atlas
	texture asset.Handle[image.Image]
}

struct Probe {
mut:
	configs     []Config
	vendor      image.Image
	ready_frame int = -1
	captured    bool
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'texture_atlas'
				resolution: window.WindowResolution.new(win_w, win_h)
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(
		// fall back to nearest sampling
		image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	state.insert_state(mut a, AppState.setup)
	a.add_systems(state.on_enter(AppState.setup), ecs.system(LoadTextures{}))
		.add_systems(app.update, ecs.system(CheckTextures{}).run_if(state.in_state(AppState.setup)))
		.add_systems(state.on_enter(AppState.finished), ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('texture_atlas exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('texture_atlas: ${err}')
		exit(1)
	}
	println('TEXTURE_ATLAS_PASS: atlases built from a loaded folder; padding stops the linear bleed')
}

struct LoadTextures {
	server ecs.Res[asset.AssetServer]
mut:
	commands ecs.Commands
}

fn (mut s LoadTextures) run() ! {
	// Load multiple, individual sprites from a folder
	s.commands.insert_resource(RpgSpriteFolder{s.server.get().load_folder(folder_path)})
}

struct CheckTextures {
	folder ecs.Res[RpgSpriteFolder]
mut:
	next   ecs.ResMut[state.NextState[AppState]]
	events ecs.MessageReader[asset.AssetEvent[asset.LoadedFolder]]
}

fn (mut s CheckTextures) run() ! {
	// Advance the `AppState` once all sprite handles have been loaded by the `AssetServer`
	for event in s.events.read() {
		if event.kind == .loaded_with_dependencies && event.id == s.folder.get().handle.id {
			s.next.get_mut().set(AppState.finished)
		}
	}
}

struct Setup {
	folder  ecs.Res[RpgSpriteFolder]
	server  ecs.Res[asset.AssetServer]
	folders ecs.Res[asset.Assets[asset.LoadedFolder]]
mut:
	commands        ecs.Commands
	texture_atlases ecs.ResMut[asset.Assets[image.TextureAtlasLayout]]
	textures        ecs.ResMut[asset.Assets[image.Image]]
	probe           ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	loaded_folder := s.folders.get().get_handle(s.folder.get().handle) or {
		return error('the sprite folder is not loaded')
	}
	// Get handle to a sprite to render
	vendor_handle := s.server.get().get_handle[image.Image](vendor_path) or {
		return error('no handle for ${vendor_path}')
	}
	mut textures := s.textures.get_mut()
	mut probe := s.probe.get_mut()
	probe.vendor = *(textures.get_handle(vendor_handle) or { return error('no vendor image') })

	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)

	// Create texture atlases with different padding and sampling, the
	// padded ones to the right.
	for cfg in [
		Config{
			label:  'Linear'
			x:      -350
			linear: true
		},
		Config{
			label: 'Nearest'
			x:     -150
		},
		Config{
			label:  'Linear'
			x:      150
			padded: true
			linear: true
		},
		Config{
			label:  'Nearest'
			x:      350
			padded: true
		},
	] {
		padding := if cfg.padded { u32(6) } else { u32(0) }
		layout, vendor, texture := create_texture_atlas(loaded_folder, vendor_handle,
			padding, cfg.linear, mut textures)!
		atlas_handle := s.texture_atlases.get_mut().add(layout)
		// Render a sprite from the texture atlas
		s.commands.spawn(sprite.Sprite.from_atlas_image(texture, sprite.TextureAtlas{
			layout: atlas_handle
			index:  vendor
		}))
			.insert(transform.Transform{
				translation: math.Vec3{cfg.x, base_y, 0}
				scale:       math.Vec3{sprite_scale, sprite_scale, sprite_scale}
			})
		// Label the sampling setting (Bevy draws it above the sprite)
		println('${cfg.label} sampling at x = ${cfg.x}')
		probe.configs << Config{
			...cfg
			layout:  layout
			vendor:  vendor
			texture: texture
		}
	}

	// Draw the unpadded and the padded linear atlases
	for k, x in [f32(-250), 250] {
		s.commands.spawn(sprite.Sprite.from_image(probe.configs[k * 2].texture))
			.insert(transform.Transform{
				translation: math.Vec3{x, -160, 0}
				scale:       math.Vec3{atlas_scale, atlas_scale, atlas_scale}
			})
	}
	// Labels to indicate padding
	println('No padding at x = -250, padding at x = 250')
}

// create_texture_atlas builds a texture atlas from the folder's images with
// the given padding and sampling, adds its image, and returns the layout,
// the vendor's index in it and the image's handle.
fn create_texture_atlas(folder &asset.LoadedFolder, vendor_handle asset.Handle[image.Image], padding u32, linear bool, mut textures asset.Assets[image.Image]) !(image.TextureAtlasLayout, int, asset.Handle[image.Image]) {
	// Build a texture atlas using the individual sprites
	mut images := []image.Image{}
	mut vendor := -1
	for untyped in folder.handles {
		handle := untyped.typed[image.Image]() or {
			eprintln('${untyped.path} did not resolve to an `Image` asset.')
			continue
		}
		texture := textures.get_handle(handle) or { continue }
		if handle == vendor_handle {
			vendor = images.len
		}
		images << *texture
	}
	builder := image.TextureAtlasBuilder{
		padding: [padding, padding]!
	}
	mut texture, layout := builder.build(images)!
	// Update the sampling settings of the texture atlas
	filter := if linear { image.FilterMode.linear } else { image.FilterMode.nearest }
	texture.sampler = image.ImageSampler{
		is_default: false
		descriptor: image.ImageSamplerDescriptor{
			mag_filter:    filter
			min_filter:    filter
			mipmap_filter: filter
		}
	}
	return layout, vendor, textures.add(texture)
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands ecs.Commands
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	mut probe := s.probe.get_mut()
	if probe.configs.len > 0 && probe.ready_frame < 0 {
		probe.ready_frame = n
	}
	if probe.ready_frame >= 0 && n == probe.ready_frame + 10 {
		s.commands.spawn(render.Screenshot{ path: capture })
		probe.captured = true
	}
	if (probe.captured && n >= probe.ready_frame + 16) || n > 600 {
		s.exit.write(app.AppExit.success())
	}
}

fn distance(a [4]u8, b [4]u8) int {
	mut d := 0
	for k in 0 .. 3 {
		d += stdmath.abs(int(a[k]) - int(b[k]))
	}
	return d
}

// uniform_around reports whether texel (i, j) and its eight neighbours are
// inside the image and of one colour.
fn uniform_around(img &image.Image, i int, j int) bool {
	if i < 1 || j < 1 || i >= int(img.width) - 1 || j >= int(img.height) - 1 {
		return false
	}
	c := img.pixel_rgba8(u32(i), u32(j))
	for dj in -1 .. 2 {
		for di in -1 .. 2 {
			if img.pixel_rgba8(u32(i + di), u32(j + dj)) != c {
				return false
			}
		}
	}
	return true
}

fn check(p &Probe) ! {
	if p.configs.len != 4 {
		return error('${p.configs.len} atlases, want 4: the folder never finished loading')
	}
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	sf := f32(img.width) / win_w
	// The pixel at a logical window position, y up from the centre.
	at := fn [img, sf] (x f32, y f32) [4]u8 {
		return img.pixel_rgba8(u32((f32(win_w) / 2 + x) * sf), u32((f32(win_h) / 2 - y) * sf))
	}
	vendor := p.vendor
	vw, vh := int(vendor.width), int(vendor.height)
	// The seven sprites, one row each way: unpadded the atlas is exactly
	// their widths wide; padded, 12 more per sprite.
	widths := [16, 12, 14, 16, 16, 16, 10]
	for cfg in p.configs {
		pad := if cfg.padded { 6 } else { 0 }
		mut want_w := u32(0)
		for w in widths {
			want_w += u32(w + 2 * pad)
		}
		if cfg.layout.textures.len != widths.len || cfg.layout.size[0] != want_w {
			return error('${cfg.label} (padding ${pad}): layout ${cfg.layout.size} with ${cfg.layout.textures.len} sprites, want ${want_w} wide with ${widths.len}')
		}
		r := cfg.layout.textures[cfg.vendor]
		if r[2] - r[0] != u32(vw) || r[3] - r[1] != u32(vh) || r[0] != u32(pad) {
			return error('${cfg.label} (padding ${pad}): the vendor is at ${r}')
		}
		// At every texel's centre each sprite shows the vendor's pixel. A
		// screen pixel's centre is a twelfth of a texel off a texel's, so a
		// linear sprite is checked only where the neighbouring texels are
		// the same colour.
		for j in 0 .. vh {
			for i in 0 .. vw {
				if cfg.linear && !uniform_around(vendor, i, j) {
					continue
				}
				x := cfg.x + (f32(i) + 0.5 - f32(vw) / 2) * sprite_scale
				y := base_y + (f32(vh) / 2 - f32(j) - 0.5) * sprite_scale
				got := at(x, y)
				want := vendor.pixel_rgba8(u32(i), u32(j))
				if distance(got, want) > 12 {
					return error('${cfg.label} (padding ${pad}): texel (${i}, ${j}) drew ${got}, want ${want}')
				}
			}
		}
	}
	// In the last screen column of each sprite's right edge: the unpadded
	// linear sprite mixes in its atlas neighbour (the barrel's orange), the
	// padded one and the nearest ones keep the vendor's dark border.
	border := vendor.pixel_rgba8(u32(vw - 1), u32(vh / 2))
	mut edge := []int{}
	for cfg in p.configs {
		x := cfg.x + f32(vw) / 2 * sprite_scale - 0.5 / sf
		edge << int(at(x, base_y)[0])
	}
	if edge[0] < int(border[0]) + 25 {
		return error("the unpadded linear sprite's right edge has red ${edge[0]}, want the neighbour's orange mixed into the border ${border}")
	}
	for k in [1, 2, 3] {
		if edge[k] > int(border[0]) + 12 {
			return error('${p.configs[k].label} (padded: ${p.configs[k].padded}): the right edge has red ${edge[k]}, want the border ${border}')
		}
	}
	// The two atlases drawn below show their sprites.
	for k, x in [f32(-250), 250] {
		cfg := p.configs[k * 2]
		r := cfg.layout.textures[cfg.vendor]
		// The vendor's face, a texel inside its top-left corner region.
		ax := x + (f32(r[0]) + 7.5 - f32(cfg.layout.size[0]) / 2) * atlas_scale
		ay := -160 + (f32(cfg.layout.size[1]) / 2 - f32(r[1]) - 5.5) * atlas_scale
		got := at(ax, ay)
		want := vendor.pixel_rgba8(7, 5)
		if distance(got, want) > 24 {
			return error("atlas ${k}: ${got} at the vendor's face, want ${want}")
		}
	}
}
