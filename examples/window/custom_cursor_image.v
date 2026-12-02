// custom_cursor_image (Bevy's `examples/window/custom_cursor_image.rs`): an
// animated cursor from a texture atlas, with keys to toggle the atlas (T),
// flip it (X, Y) and cycle through sections of the image with `rect` (C).
// Bevy's Kenney crosshair sheet is not in this repository, so a sheet of
// generated crosshairs is used: 8 by 4 cells of 64 pixels, 5 pixels apart.
import math as stdmath
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const cell = 64
const gap = 5
const columns = 8
const rows = 4

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.group([ecs.system(SetupCursorIcon{}), ecs.system(SetupCamera{}),
		ecs.system(SetupInstructions{})]))
	a.add_systems(app.update, ecs.group([ecs.system(ExecuteAnimation{}), ecs.system(ToggleCursor{})]))
	a.run()
}

// crosshair_sheet draws a white crosshair turned a little more in each cell.
fn crosshair_sheet() image.Image {
	w := columns * cell + (columns - 1) * gap
	h := rows * cell + (rows - 1) * gap
	mut img := image.Image.new(u32(w), u32(h), .rgba8_unorm_srgb)
	for i in 0 .. columns * rows {
		ox := (i % columns) * (cell + gap)
		oy := (i / columns) * (cell + gap)
		angle := f64(i) / f64(columns * rows) * stdmath.pi / 2
		for t in -28 .. 29 {
			for k in -1 .. 2 {
				for arm in 0 .. 2 {
					a := angle + f64(arm) * stdmath.pi / 2
					x := int(f64(cell / 2) + f64(t) * stdmath.cos(a) - f64(k) * stdmath.sin(a))
					y := int(f64(cell / 2) + f64(t) * stdmath.sin(a) + f64(k) * stdmath.cos(a))
					if x >= 0 && x < cell && y >= 0 && y < cell {
						o := ((oy + y) * w + ox + x) * 4
						img.data[o] = 255
						img.data[o + 1] = 255
						img.data[o + 2] = 255
						img.data[o + 3] = 255
					}
				}
			}
		}
	}
	return img
}

// AnimationConfig steps through atlas cells (Bevy's `AnimationConfig`).
struct AnimationConfig {
	first_sprite_index int
	last_sprite_index  int
	increment          int
mut:
	frame_timer vtime.Timer
}

fn animation_config(first int, last int, increment int, fps int) AnimationConfig {
	return AnimationConfig{
		first_sprite_index: first
		last_sprite_index:  last
		increment:          increment
		frame_timer:        vtime.new_timer(time.second / fps, .once)
	}
}

struct WindowEntity {
	entity ecs.Entity
	_      ecs.With[window.Window]
}

struct SetupCursorIcon {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
	layouts  ecs.ResMut[asset.Assets[image.TextureAtlasLayout]]
	windows  ecs.Query[WindowEntity]
}

fn (mut s SetupCursorIcon) run() ! {
	win := s.windows.single() or { return }
	layout := s.layouts.get_mut().add(image.TextureAtlasLayout.from_grid([u32(cell), u32(cell)]!,
		columns, rows, [u32(gap), u32(gap)]!, none))
	cfg := animation_config(0, columns * rows - 1, 1, 4)
	s.commands.entity(win.entity)
		.insert(window.CursorIcon(window.CustomCursorImage{
			handle:        s.images.get_mut().add(crosshair_sheet())
			texture_atlas: image.TextureAtlas{
				layout: layout
				index:  cfg.first_sprite_index
			}
		}))
		.insert(cfg)
}

struct SetupCamera {
mut:
	commands ecs.Commands
}

fn (mut s SetupCamera) run() ! {
	s.commands.spawn(camera.Camera3d{})
}

struct SetupInstructions {
mut:
	commands ecs.Commands
}

fn (mut s SetupInstructions) run() ! {
	s.commands.spawn(ui.Text{"Press T to toggle the cursor's `texture_atlas`.\n\nPress X to toggle the cursor's `flip_x` setting.\n\nPress Y to toggle the cursor's `flip_y` setting.\n\nPress C to cycle through the sections of the cursor's image using `rect`."})
		.insert(ui.Node{
			position_type: .absolute
			bottom:        ui.px(12)
			left:          ui.px(12)
		})
}

struct AnimatedCursor {
mut:
	cfg  &AnimationConfig
	icon &window.CursorIcon
}

// ExecuteAnimation advances the atlas index at the configured rate (Bevy's
// `execute_animation`).
struct ExecuteAnimation {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[AnimatedCursor]
}

fn (mut s ExecuteAnimation) run() ! {
	for mut item in s.q.iter_mut() {
		mut icon := *item.icon
		if mut icon is window.CustomCursorImage {
			mut atlas := icon.texture_atlas or { continue }
			item.cfg.frame_timer.tick(s.clock.get().delta())
			if item.cfg.frame_timer.is_finished() {
				atlas.index = if atlas.index >= item.cfg.last_sprite_index {
					item.cfg.first_sprite_index
				} else {
					atlas.index + item.cfg.increment
				}
				item.cfg.frame_timer = vtime.new_timer(item.cfg.frame_timer.duration(),
					.once)
				icon.texture_atlas = atlas
				unsafe {
					*item.icon = window.CursorIcon(icon)
				}
			}
		}
	}
}

struct IconItem {
mut:
	icon &window.CursorIcon
	_    ecs.With[window.Window]
}

// ToggleCursor is Bevy's `toggle_texture_atlas`, `toggle_flip_x`,
// `toggle_flip_y` and `cycle_rect` in one system.
struct ToggleCursor {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	q          ecs.Query[IconItem]
	saved      ?image.TextureAtlas
	rect_index int
}

const section_rects = [math.URect{math.UVec2{0, 0}, math.UVec2{32, 32}},
	math.URect{math.UVec2{32, 0}, math.UVec2{64, 32}},
	math.URect{math.UVec2{0, 32}, math.UVec2{32, 64}},
	math.URect{math.UVec2{32, 32}, math.UVec2{64, 64}}]

fn (mut s ToggleCursor) run() ! {
	k := s.keys.get()
	if !(k.just_pressed(.key_t) || k.just_pressed(.key_x) || k.just_pressed(.key_y)
		|| k.just_pressed(.key_c)) {
		return
	}
	for mut item in s.q.iter_mut() {
		mut icon := *item.icon
		if mut icon is window.CustomCursorImage {
			if k.just_pressed(.key_t) {
				if a := icon.texture_atlas {
					s.saved = a
					icon.texture_atlas = none
				} else {
					icon.texture_atlas = s.saved
				}
			}
			if k.just_pressed(.key_x) {
				icon.flip_x = !icon.flip_x
			}
			if k.just_pressed(.key_y) {
				icon.flip_y = !icon.flip_y
			}
			if k.just_pressed(.key_c) {
				s.rect_index = (s.rect_index + 1) % (section_rects.len + 1)
				icon.rect = if s.rect_index == 0 { none } else { section_rects[s.rect_index - 1] }
			}
			unsafe {
				*item.icon = window.CursorIcon(icon)
			}
		}
	}
}
