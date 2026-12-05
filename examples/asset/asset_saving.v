// asset_saving (Bevy's `examples/asset/asset_saving.rs`): draw on a
// 100×100 image with the mouse, pick colours from the palette at the
// bottom, and press F5 to save the image with `ImageSaver`; on the next run
// it loads back, with the nearest sampler.
//
// Not in Bevy: the image is saved under the temporary directory
// (`volery_saved_assets/art_project.png`) instead of the examples folder;
// drags plot through a shared function instead of a custom `TryPlot` event.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.tailwind
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.text
import volery.pkg.transform
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const log = vlog.target('asset_saving')

const asset_path = 'art_project.png'

const normal_color = color.color_black
const highlight_color = color.Color(tailwind.neutral_500)
const selected_color = color.Color(tailwind.red_600)

fn main() {
	saved := os.join_path(os.temp_dir(), 'volery_saved_assets')
	os.mkdir_all(saved) or { panic(err) }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{
		file_path: saved
	})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(sprite.SpritePickingPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.init_resource[DrawColor]()
	a.add_systems(app.pre_update, ecs.system(PerformSave{}))
	a.add_systems(app.startup, ecs.system(Setup{}))
	a.add_observer(ecs.observer(OnDragStart{}))
	a.add_observer(ecs.observer(OnDrag{}))
	a.add_observer(ecs.observer(OnEnterSelectable{}))
	a.add_observer(ecs.observer(OnLeaveSelectable{}))
	a.add_observer(ecs.observer(OnPressSelectable{}))
	a.run()
}

// ImageToSave is the drawn image (Bevy's resource).
struct ImageToSave {
	handle asset.Handle[image.Image]
}

// SpriteToSave marks the sprite showing it.
struct SpriteToSave {}

// DrawColor is the selected colour.
struct DrawColor {
mut:
	color color.Color = color.color_white
}

// SelectableColor marks a palette entry; Selected the chosen one.
struct SelectableColor {}

struct Selected {}

struct PerformSave {
	keys   ecs.Res[input.ButtonInput[input.KeyCode]]
	images ecs.Res[asset.Assets[image.Image]]
	server ecs.Res[asset.AssetServer]
	target ecs.Res[ImageToSave] @[optional]
}

fn (mut s PerformSave) run() ! {
	if !s.keys.get().just_pressed(.f5) {
		return
	}
	target := s.target.opt() or { return }
	img := s.images.get().get_handle(target.handle) or { return }
	asset.save_using_saver[image.ImageSaver, image.Image, image.ImageSaverSettings](s.server.get(),
		&image.ImageSaver{}, asset_path, img, &image.ImageSaverSettings{}) or {
		log.error('Failed to save asset: ${err.msg()}')
		return
	}
	log.info('Completed save of ${asset_path}')
}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
	images   ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
		.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{
			near:         -1000
			far:          1000
			scaling_mode: camera.ScalingMode{
				kind: .fixed_vertical
				a:    125
			}
		}))
	s.commands.spawn(ui.Text{'Select a color from the palette at the bottom\nLMB - Draw with selected color\nF5 - Save image'})
	// Load the saved image if there is one; until it loads (or when there is
	// none) a black image stands in.
	server := s.server.get()
	handle := server.load_with_settings[image.Image, image.ImageLoaderSettings](asset_path,
		fn (mut settings image.ImageLoaderSettings) {
			settings.sampler = image.ImageSampler{
				is_default: false
			}
		})
	s.commands.spawn(sprite.Sprite{
		image: handle
	})
		.insert(SpriteToSave{})
		.insert(picking.Pickable{})
	mut img := image.Image.new_fill(100, 100, [u8(0), 0, 0, 255], .rgba8_unorm)
	img.sampler = image.ImageSampler{
		is_default: false
	}
	mut images := s.images.get_mut()
	images.insert(handle.id, img)
	s.commands.insert_resource(ImageToSave{handle})
	container := s.commands.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		align_items:     .end
		justify_content: .center
	})
		.insert(picking.pickable_ignore)
		.id()
	colors := [color.color_white, color.Color(tailwind.red_500), color.Color(tailwind.orange_500),
		color.Color(tailwind.yellow_500), color.Color(tailwind.green_500),
		color.Color(tailwind.blue_500), color.Color(tailwind.indigo_500),
		color.Color(tailwind.violet_500), color.color_black]
	for c in colors {
		mut e := s.commands.spawn(ui.Node{
			width:  ui.vw(5)
			height: ui.vh(5)
			border: ui.ui_rect_all(ui.px(5))
		})
			.insert(SelectableColor{})
			.insert(ui.BackgroundColor{c})
			.insert(ui.border_color_all(normal_color))
			.insert(ecs.ChildOf{container})
		if c == color.color_white {
			e.insert(Selected{}).insert(ui.border_color_all(selected_color))
		}
	}
}

struct SpriteRow {
	sp &sprite.Sprite
	gt &transform.GlobalTransform
	_  ecs.With[SpriteToSave]
}

struct CameraRow {
	cam &camera.Camera
	gt  &transform.GlobalTransform
}

// try_plot paints the pixel under `position` (a viewport position) on the
// sprite `e` (Bevy's `try_plot` observer).
fn try_plot(e ecs.Entity, position math.Vec2, mut sprites ecs.Query[SpriteRow], mut cameras ecs.Query[CameraRow], draw &DrawColor, mut images asset.Assets[image.Image]) {
	row := sprites.get(e) or { return }
	cam := cameras.single() or { return }
	world := cam.cam.viewport_to_world_2d(cam.gt, position) or { return }
	local := row.gt.affine.inverse().transform_point3(math.vec3(world.x, world.y, 0))
	img := images.get_handle(row.sp.image)
	pixel, ok := row.sp.compute_pixel_space_point(math.vec2(local.x, local.y), img, none)
	if !ok {
		return
	}
	mut target := images.get_mut(row.sp.image.id) or { return }
	target.set_color_at(u32(pixel.x), u32(pixel.y), draw.color) or {}
}

struct OnDragStart {
mut:
	ev      ecs.On[picking.PointerDragStart]
	sprites ecs.Query[SpriteRow]
	cameras ecs.Query[CameraRow]
	draw    ecs.Res[DrawColor]
	images  ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut o OnDragStart) run() ! {
	try_plot(o.ev.entity(), o.ev.event().pointer.position, mut o.sprites, mut o.cameras,
		o.draw.get(), mut o.images.get_mut())
}

struct OnDrag {
mut:
	ev      ecs.On[picking.PointerDrag]
	sprites ecs.Query[SpriteRow]
	cameras ecs.Query[CameraRow]
	draw    ecs.Res[DrawColor]
	images  ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut o OnDrag) run() ! {
	try_plot(o.ev.entity(), o.ev.event().pointer.position, mut o.sprites, mut o.cameras,
		o.draw.get(), mut o.images.get_mut())
}

struct UnselectedBorder {
	border ecs.Mut[ui.BorderColor]
	_      ecs.With[SelectableColor]
	not_s  ecs.Without[Selected]
}

struct OnEnterSelectable {
mut:
	ev      ecs.On[picking.PointerEnter]
	borders ecs.Query[UnselectedBorder]
}

fn (mut o OnEnterSelectable) run() ! {
	mut b := o.borders.get_mut(o.ev.entity()) or { return }
	mut bc := b.border.get_mut()
	unsafe {
		*bc = ui.border_color_all(highlight_color)
	}
}

struct OnLeaveSelectable {
mut:
	ev      ecs.On[picking.PointerLeave]
	borders ecs.Query[UnselectedBorder]
}

fn (mut o OnLeaveSelectable) run() ! {
	mut b := o.borders.get_mut(o.ev.entity()) or { return }
	mut bc := b.border.get_mut()
	unsafe {
		*bc = ui.border_color_all(normal_color)
	}
}

struct PaletteEntry {
	e      ecs.Entity
	border ecs.Mut[ui.BorderColor]
	bg     &ui.BackgroundColor
	_      ecs.With[SelectableColor]
}

struct OnPressSelectable {
mut:
	ev       ecs.On[picking.PointerPress]
	entries  ecs.Query[PaletteEntry]
	draw     ecs.ResMut[DrawColor]
	commands ecs.Commands
}

fn (mut o OnPressSelectable) run() ! {
	if !o.entries.contains(o.ev.entity()) {
		return
	}
	for mut p in o.entries.iter_mut() {
		o.commands.entity(p.e).remove[Selected]()
		mut bc := p.border.get_mut()
		unsafe {
			*bc = ui.border_color_all(normal_color)
		}
	}
	mut chosen := o.entries.get_mut(o.ev.entity()) or { return }
	mut bc := chosen.border.get_mut()
	unsafe {
		*bc = ui.border_color_all(selected_color)
	}
	o.commands.entity(o.ev.entity()).insert(Selected{})
	o.draw.get_mut().color = chosen.bg.color
}
