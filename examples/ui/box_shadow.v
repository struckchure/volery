// box_shadow (Bevy's `examples/ui/styling/box_shadow.rs`): a node with one to three
// box shadows whose shape, offset, blur, spread and count can be changed. Bevy's
// settings panel uses Feathers widgets, which Volery does not have yet, so the
// settings are shown as text and changed with the keyboard: 1–5 shape, arrows the
// offset, B / Shift+B blur, S / Shift+S spread, C count, R reset.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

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
	a.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.insert_resource(AppSettings{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Controls{}))
		.run()
}

// Shape is the shape of the shadowed node.
enum Shape {
	square
	rounded_square
	circle
	long_rectangle
	tall_rectangle
}

fn (s Shape) label() string {
	return match s {
		.square { 'Square' }
		.rounded_square { 'Rounded Square' }
		.circle { 'Circle' }
		.long_rectangle { 'Long Rectangle' }
		.tall_rectangle { 'Tall Rectangle' }
	}
}

// change_node gives `node` the shape's size and corner radius.
fn (s Shape) change_node(mut node ui.Node) {
	match s {
		.square {
			node.width = ui.px(164)
			node.height = ui.px(164)
			node.border_radius = ui.BorderRadius{}
		}
		.rounded_square {
			node.width = ui.px(164)
			node.height = ui.px(164)
			node.border_radius = ui.border_radius_all(ui.px(41))
		}
		.circle {
			node.width = ui.px(164)
			node.height = ui.px(164)
			node.border_radius = ui.border_radius_all(ui.val_max)
		}
		.long_rectangle {
			node.width = ui.px(240)
			node.height = ui.px(80)
			node.border_radius = ui.border_radius_all(ui.px(32))
		}
		.tall_rectangle {
			node.width = ui.px(80)
			node.height = ui.px(240)
			node.border_radius = ui.border_radius_all(ui.px(32))
		}
	}
}

// AppSettings are the settings the user can change (Bevy's defaults).
struct AppSettings {
mut:
	shape    Shape
	x_offset f32 = 20
	y_offset f32 = 20
	blur     f32 = 10
	spread   f32 = 15
	count    int = 1
}

fn (s AppSettings) caption() string {
	return 'Shape: ${s.shape.label()} (1-5)\nX Offset: ${s.x_offset:.0} (Left/Right)\nY Offset: ${s.y_offset:.0} (Up/Down)\nBlur: ${s.blur:.0} (B)\nSpread: ${s.spread:.0} (S)\nCount: ${s.count} (C)\nReset (R)'
}

fn make_shadow(c color.Color, x_offset f32, y_offset f32, spread f32, blur f32) ui.ShadowStyle {
	return ui.ShadowStyle{
		color:         c.with_alpha(0.8)
		x_offset:      ui.px(x_offset)
		y_offset:      ui.px(y_offset)
		spread_radius: ui.px(spread)
		blur_radius:   ui.px(blur)
	}
}

fn generate_shadows(s AppSettings) []ui.ShadowStyle {
	x, y, sp, bl := s.x_offset, s.y_offset, s.spread, s.blur
	return match s.count {
		1 {
			[make_shadow(color.Color(css.black), x, y, sp, bl)]
		}
		2 {
			[make_shadow(color.Color(css.blue), x, y, sp, bl),
				make_shadow(color.Color(css.yellow), -x, -y, sp, bl)]
		}
		3 {
			[make_shadow(color.Color(css.blue), x, y, sp, bl),
				make_shadow(color.Color(css.yellow), -x, -y, sp, bl),
				make_shadow(color.Color(css.red), y, -x, sp, bl)]
		}
		else {
			[]ui.ShadowStyle{}
		}
	}
}

struct ShadowNode {}

struct SettingsText {}

struct Setup {
	settings ecs.Res[AppSettings]
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	st := s.settings.get()
	s.commands.spawn(camera.Camera2d{})
	mut node := ui.Node{
		width:           ui.px(164)
		height:          ui.px(164)
		border:          ui.ui_rect_all(ui.px(1))
		align_items:     .center
		justify_content: .center
	}
	st.shape.change_node(mut node)
	root := s.commands.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		align_items:     .center
		justify_content: .center
	})
		.insert(ui.BackgroundColor{color.Color(css.gray)})
		.id()
	s.commands.spawn(node)
		.insert(ui.border_color_all(color.color_white))
		.insert(ui.BackgroundColor{color.srgb(0.21, 0.21, 0.21)})
		.insert(ui.BoxShadow{generate_shadows(st)})
		.insert(ShadowNode{})
		.insert(ecs.ChildOf{root})
	// Settings panel (Bevy's Feathers pane, as text)
	panel := s.commands.spawn(ui.Node{
		position_type: .absolute
		left:          ui.px(8)
		top:           ui.px(8)
		padding:       ui.ui_rect_all(ui.px(8))
	})
		.insert(ui.BackgroundColor{color.srgb(0.12, 0.12, 0.12).with_alpha(0.9)})
		.insert(ui.ZIndex{10})
		.id()
	s.commands.spawn(ui.Text{st.caption()})
		.insert(text.TextFont{
			font_size: text.FontSize.px(14)
		})
		.insert(SettingsText{})
		.insert(ecs.ChildOf{panel})
}

struct ShadowItem {
	node   ecs.Mut[ui.Node]
	shadow ecs.Mut[ui.BoxShadow]
	_      ecs.With[ShadowNode]
}

struct CaptionItem {
	caption ecs.Mut[ui.Text]
	_       ecs.With[SettingsText]
}

// Controls applies the keyboard to the settings and updates the node.
struct Controls {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	settings ecs.ResMut[AppSettings]
	shadows  ecs.Query[ShadowItem]
	captions ecs.Query[CaptionItem]
}

fn (mut c Controls) run() ! {
	keys := c.keys.get()
	shift := keys.any_pressed([input.KeyCode.shift_left, .shift_right])
	sign := if shift { f32(-1) } else { f32(1) }
	mut next := *c.settings.get()
	shapes := [input.KeyCode.digit1, .digit2, .digit3, .digit4, .digit5]
	for i, k in shapes {
		if keys.just_pressed(k) {
			next.shape = unsafe { Shape(i) }
		}
	}
	if keys.just_pressed(.arrow_left) {
		next.x_offset -= 5
	}
	if keys.just_pressed(.arrow_right) {
		next.x_offset += 5
	}
	if keys.just_pressed(.arrow_up) {
		next.y_offset -= 5
	}
	if keys.just_pressed(.arrow_down) {
		next.y_offset += 5
	}
	if keys.just_pressed(.key_b) {
		next.blur = clamp(next.blur + 5 * sign, 0, 100)
	}
	if keys.just_pressed(.key_s) {
		next.spread = clamp(next.spread + 5 * sign, -200, 200)
	}
	if keys.just_pressed(.key_c) {
		next.count = next.count % 3 + 1
	}
	if keys.just_pressed(.key_r) {
		next = AppSettings{}
	}
	if next == *c.settings.get() {
		return
	}
	mut st := c.settings.get_mut()
	unsafe {
		*st = next
	}
	for mut item in c.shadows.iter_mut() {
		mut n := item.node.get_mut()
		next.shape.change_node(mut n)
		mut b := item.shadow.get_mut()
		b.shadows = generate_shadows(next)
	}
	for mut item in c.captions.iter_mut() {
		mut t := item.caption.get_mut()
		t.text = next.caption()
	}
}

fn clamp(v f32, lo f32, hi f32) f32 {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}
