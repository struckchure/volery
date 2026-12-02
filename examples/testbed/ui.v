// ui testbed (Bevy's `examples/testbed/ui.rs`, a subset): scenes switched with
// the space bar, each spawned on entering its state and despawned on leaving.
// Ported: Grid, Borders, BoxShadow, TextWrap and Overflow (Bevy has 27 scenes;
// the plan picked these). EditableText joins with Phase 9 T9g. TextWrap stands
// in for Bevy's long Text scene, which needs font assets this repository lacks.
// `VOLERY_UI_SCENE=<name>` starts at a scene (Bevy's positional argument).
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.log
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.state
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

enum Scene {
	grid
	borders
	box_shadow
	text_wrap
	overflow
}

fn (s Scene) next() Scene {
	return unsafe { Scene((int(s) + 1) % (int(Scene.overflow) + 1)) }
}

fn scene_from_name(name string) ?Scene {
	for i in 0 .. int(Scene.overflow) + 1 {
		sc := unsafe { Scene(i) }
		if sc.str().replace('_', '') == name.to_lower().replace('_', '') {
			return sc
		}
	}
	return none
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				resolution: window.WindowResolution.new(1280, 720)
				resizable:  false
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	initial := scene_from_name(os.getenv('VOLERY_UI_SCENE')) or { Scene.grid }
	state.insert_state(mut a, initial)
	a.add_systems(state.on_enter(Scene.grid), ecs.system(GridSetup{}))
	a.add_systems(state.on_enter(Scene.borders), ecs.system(BordersSetup{}))
	a.add_systems(state.on_enter(Scene.box_shadow), ecs.system(BoxShadowSetup{}))
	a.add_systems(state.on_enter(Scene.text_wrap), ecs.system(TextWrapSetup{}))
	a.add_systems(state.on_enter(Scene.overflow), ecs.system(OverflowSetup{}))
	a.add_systems(app.update, ecs.system(SwitchScene{}))
	a.run()
}

// SwitchScene moves to the next scene on Space (Bevy's `switch_scene`).
struct SwitchScene {
	keyboard ecs.Res[input.ButtonInput[input.KeyCode]]
	scene    ecs.Res[state.State[Scene]]
mut:
	next ecs.ResMut[state.NextState[Scene]]
}

fn (mut s SwitchScene) run() ! {
	if s.keyboard.get().just_pressed(.space) {
		log.info('Switching scene')
		cur := unsafe { &state.State[Scene](s.scene.get()) }
		s.next.get_mut().set(cur.get().next())
	}
}

fn scoped(sc Scene) state.DespawnOnExit[Scene] {
	return state.DespawnOnExit[Scene]{sc}
}

fn c(s color.Srgba) color.Color {
	return color.Color(s)
}

struct GridSetup {
mut:
	commands ecs.Commands
}

fn (mut s GridSetup) run() ! {
	s.commands.spawn(camera.Camera2d{}).insert(scoped(.grid))
	root := s.commands.spawn(ui.Node{
		display:               .grid
		width:                 ui.percent(100)
		height:                ui.percent(100)
		grid_template_columns: [ui.single_track(ui.grid_min_content()),
			ui.single_track(ui.grid_flex(1))]
		grid_template_rows:    [ui.single_track(ui.grid_auto()), ui.single_track(ui.grid_flex(1)),
			ui.single_track(ui.grid_px(40))]
	})
		.insert(ui.BackgroundColor{color.color_white})
		.insert(scoped(.grid))
		.id()
	// Header
	s.commands.spawn(ui.Node{
		display:     .grid
		grid_column: ui.GridPlacement{
			span: 2
		}
		padding:     ui.ui_rect_all(ui.px(40))
	})
		.insert(ui.BackgroundColor{c(css.red)})
		.insert(ecs.ChildOf{root})
	// Main content grid (auto placed in row 2, column 1)
	main_grid := s.commands.spawn(ui.Node{
		height:                ui.percent(100)
		aspect_ratio:          1.0
		display:               .grid
		grid_template_columns: [ui.repeated(3, [ui.grid_flex(1)])]
		grid_template_rows:    [ui.repeated(2, [ui.grid_flex(1)])]
		row_gap:               ui.px(12)
		column_gap:            ui.px(12)
	})
		.insert(ui.BackgroundColor{color.srgb(0.25, 0.25, 0.25)})
		.insert(ecs.ChildOf{root})
		.id()
	for col in [css.orange, css.bisque, css.blue, css.crimson, css.aqua] {
		s.commands.spawn(ui.Node{}).insert(ui.BackgroundColor{c(col)}).insert(ecs.ChildOf{main_grid})
	}
	// Right side bar (auto placed in row 2, column 2)
	s.commands.spawn(ui.Node{}).insert(ui.BackgroundColor{c(css.black)}).insert(ecs.ChildOf{root})
}

struct BordersSetup {
mut:
	commands ecs.Commands
}

fn non_zero(x ui.Val, y ui.Val) bool {
	return x != ui.px(0) && y != ui.px(0)
}

fn border_size(x ui.Val, y ui.Val) ui.Val {
	return if non_zero(x, y) { ui.val_max } else { ui.px(0) }
}

fn corner(v ui.Val) ui.CornerRadius {
	return ui.CornerRadius{v, ui.val_auto}
}

fn (mut s BordersSetup) run() ! {
	s.commands.spawn(camera.Camera2d{}).insert(scoped(.borders))
	root := s.commands.spawn(ui.Node{
		flex_wrap: .wrap
	})
		.insert(scoped(.borders))
		.id()
	borders := [ui.UiRect{}, ui.ui_rect_all(ui.px(20)), ui.UiRect{
		left: ui.px(20)
	}, ui.ui_rect_vertical(ui.px(20)), ui.UiRect{
		left: ui.px(40)
		top:  ui.px(20)
	}, ui.UiRect{
		right:  ui.px(20)
		bottom: ui.px(30)
	}, ui.UiRect{
		right:  ui.px(20)
		top:    ui.px(40)
		bottom: ui.px(20)
	}, ui.UiRect{
		left:   ui.px(20)
		top:    ui.px(20)
		bottom: ui.px(20)
	}, ui.UiRect{
		left:   ui.px(20)
		right:  ui.px(20)
		bottom: ui.px(40)
	}]
	for b in borders {
		for rounded in [true, false] {
			radius := if rounded {
				ui.BorderRadius{
					top_left:     corner(border_size(b.left, b.top))
					top_right:    corner(border_size(b.right, b.top))
					bottom_right: corner(border_size(b.right, b.bottom))
					bottom_left:  corner(border_size(b.left, b.bottom))
				}
			} else {
				ui.BorderRadius{}
			}
			s.commands.spawn(ui.Node{
				width:           ui.px(100)
				height:          ui.px(100)
				border:          b
				margin:          ui.ui_rect_all(ui.px(30))
				align_items:     .center
				justify_content: .center
				border_radius:   radius
			})
				.insert(ui.BackgroundColor{c(css.maroon)})
				.insert(ui.border_color_all(c(css.red)))
				.insert(ui.Outline{
					width:  ui.px(10)
					offset: ui.px(10)
					color:  color.color_white
				})
				.insert(ecs.ChildOf{root})
		}
	}
}

struct BoxShadowSetup {
mut:
	commands ecs.Commands
}

struct ShadowSpec {
	w      f32
	h      f32
	offset f32
	spread f32
	blur   f32
	radius ui.BorderRadius
}

fn (mut s BoxShadowSetup) run() ! {
	s.commands.spawn(camera.Camera2d{}).insert(scoped(.box_shadow))
	root := s.commands.spawn(ui.Node{
		width:      ui.percent(100)
		height:     ui.percent(100)
		padding:    ui.ui_rect_all(ui.px(30))
		column_gap: ui.px(200)
		flex_wrap:  .wrap
	})
		.insert(ui.BackgroundColor{c(css.green)})
		.insert(scoped(.box_shadow))
		.id()
	bottom_right := ui.BorderRadius{
		bottom_right: corner(ui.px(10))
	}
	specs := [ShadowSpec{100, 100, 0, 10, 0, bottom_right},
		ShadowSpec{200, 50, 0, 10, 0, ui.border_radius_all(ui.val_max)},
		ShadowSpec{100, 50, 0, 10, 10, ui.BorderRadius{}},
		ShadowSpec{100, 100, 20, 10, 10, bottom_right},
		ShadowSpec{100, 100, 50, 0, 10, ui.BorderRadius{}},
		ShadowSpec{50, 100, 10, 0, 10, ui.border_radius_all(ui.val_max)}]
	for sp in specs {
		s.commands.spawn(ui.Node{
			width:         ui.px(sp.w)
			height:        ui.px(sp.h)
			border:        ui.ui_rect_all(ui.px(2))
			border_radius: sp.radius
		})
			.insert(ui.border_color_all(c(css.white)))
			.insert(ui.BackgroundColor{c(css.blue)})
			.insert(ui.BoxShadow{[
				ui.ShadowStyle{
					color:         color.color_black.with_alpha(0.9)
					x_offset:      ui.percent(sp.offset)
					y_offset:      ui.percent(sp.offset)
					spread_radius: ui.percent(sp.spread)
					blur_radius:   ui.px(sp.blur)
				},
			]})
			.insert(ecs.ChildOf{root})
	}
}

struct TextWrapSetup {
mut:
	commands ecs.Commands
}

fn (mut s TextWrapSetup) run() ! {
	s.commands.spawn(camera.Camera2d{}).insert(scoped(.text_wrap))
	root := s.commands.spawn(ui.Node{
		flex_direction: .column
		width:          ui.px(200)
		height:         ui.percent(100)
		overflow:       ui.Overflow{.clip, .visible}
	})
		.insert(ui.BackgroundColor{color.color_black})
		.insert(scoped(.text_wrap))
		.id()
	for lb in [text.LineBreak.any_character, .word_boundary, .word_or_character, .no_wrap] {
		for j, message in ['Lorem ipsum dolor sit amet, consectetur adipiscing elit.',
			'pneumonoultramicroscopicsilicovolcanoconiosis'] {
			s.commands.spawn(ui.Text{message})
				.insert(text.TextLayout{
					justify:   .left
					linebreak: lb
				})
				.insert(ui.BackgroundColor{color.srgb(0.8 - f32(j) * 0.3, 0, 0)})
				.insert(ecs.ChildOf{root})
		}
	}
}

struct OverflowSetup {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
}

// icon stands in for Bevy's `branding/icon.png`: a 128x128 disc and ring.
fn icon() image.Image {
	mut img := image.Image.new(128, 128, .rgba8_unorm_srgb)
	for y in 0 .. 128 {
		for x in 0 .. 128 {
			dx := f32(x) - 63.5
			dy := f32(y) - 63.5
			d := dx * dx + dy * dy
			o := (y * 128 + x) * 4
			if d < 40 * 40 || (d > 52 * 52 && d < 62 * 62) {
				img.data[o] = 40
				img.data[o + 1] = 40
				img.data[o + 2] = 40
				img.data[o + 3] = 255
			}
		}
	}
	return img
}

fn (mut s OverflowSetup) run() ! {
	s.commands.spawn(camera.Camera2d{}).insert(scoped(.overflow))
	img := s.images.get_mut().add(icon())
	root := s.commands.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		align_items:     .center
		justify_content: .space_around
	})
		.insert(ui.BackgroundColor{c(css.blue)})
		.insert(scoped(.overflow))
		.id()
	for overflow in [ui.Overflow{}, ui.Overflow{.clip, .visible}, ui.Overflow{.visible, .clip},
		ui.overflow_clip()] {
		holder := s.commands.spawn(ui.Node{
			width:    ui.px(100)
			height:   ui.px(100)
			padding:  ui.UiRect{
				left: ui.px(25)
				top:  ui.px(25)
			}
			border:   ui.ui_rect_all(ui.px(5))
			overflow: overflow
		})
			.insert(ui.border_color_all(c(css.red)))
			.insert(ui.BackgroundColor{color.color_white})
			.insert(ecs.ChildOf{root})
			.id()
		s.commands.spawn(ui.ImageNode{
			image: img
		})
			.insert(ui.Node{
				min_width:  ui.px(100)
				min_height: ui.px(100)
			})
			.insert(ui.Outline{
				width:  ui.px(2)
				offset: ui.px(2)
				color:  color.color_none
			})
			.insert(ecs.ChildOf{holder})
	}
}
