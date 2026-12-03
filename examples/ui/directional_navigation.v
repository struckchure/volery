// directional_navigation (Bevy's `examples/ui/navigation/directional_navigation.rs`):
// ten buttons scattered over the window, one rotated and scaled, navigated
// with the arrow keys by automatic directional navigation
// (`ui.AutoDirectionalNavigation`); Enter clicks the focused button. Bevy also
// reads gamepads; Volery has none yet (Phase 12). Bevy builds the panels with
// BSN; here they are spawned by hand.
import math as stdmath
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.tailwind
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.ui_widgets
import volery.pkg.window

const normal_button = color.Color(tailwind.blue_400)
const pressed_button = color.Color(tailwind.blue_500)
const focused_border = color.Color(tailwind.blue_50)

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
		.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(input_focus.InputFocusPlugin{})
		.add_plugins(input_focus.DirectionalNavigationPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.insert_resource(input_focus.InputFocusVisible{true})
	a.insert_resource(input_focus.AutoNavigationConfig{
		min_alignment_factor: 0.1
		max_search_distance:  500
		prefer_aligned:       true
	})
	a.init_resource[ActionState]()
	a.add_systems(app.startup, ecs.chain([ecs.system(SetupScatteredUi{}), ecs.system(InitFocus{})]))
	a.add_systems(app.pre_update, ecs.chain([ecs.system(ProcessInputs{}), ecs.system(Navigate{})]))
	a.add_systems(app.update, ecs.group([ecs.system(HighlightFocusedElement{}),
		ecs.system(InteractWithFocusedButton{}), ecs.system(ResetButtonAfterInteraction{}),
		ecs.system(UpdateFocusDisplay{}), ecs.system(UpdateKeyDisplay{})]))
	a.add_observer(ecs.observer(UniversalButtonClickBehavior{}))
	a.run()
}

struct FocusDisplay {}

struct KeyDisplay {}

struct ResetTimer {
mut:
	timer vtime.Timer
}

enum NavActionKind {
	up
	down
	left
	right
	select
}

const nav_keys = [input.KeyCode.arrow_up, .arrow_down, .arrow_left, .arrow_right, .enter]
const nav_key_names = ['Up Arrow', 'Down Arrow', 'Left Arrow', 'Right Arrow', 'Enter']

struct ActionState {
mut:
	pressed []NavActionKind
}

fn (s &ActionState) has(k NavActionKind) bool {
	return k in s.pressed
}

struct ButtonItem {
mut:
	bg    &ui.BackgroundColor
	reset &ResetTimer
}

// UniversalButtonClickBehavior flashes a clicked button (Bevy's
// `universal_button_click_behavior`).
struct UniversalButtonClickBehavior {
mut:
	ev      ecs.On[picking.PointerClick]
	buttons ecs.Query[ButtonItem]
	visible ecs.ResMut[input_focus.InputFocusVisible]
}

fn (mut o UniversalButtonClickBehavior) run() ! {
	mut b := o.buttons.get_mut(o.ev.entity()) or { return }
	b.bg.color = pressed_button
	b.reset.timer = vtime.new_timer(300 * time.millisecond, .once)
	o.ev.propagate(false)
	o.visible.get_mut().visible = true
}

struct ResetButtonAfterInteraction {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[ButtonItem]
}

fn (mut s ResetButtonAfterInteraction) run() ! {
	for mut b in s.q.iter_mut() {
		if b.reset.timer.tick(s.clock.get().delta()).just_finished() {
			b.bg.color = normal_button
		}
	}
}

struct SetupScatteredUi {
mut:
	commands ecs.Commands
}

fn (mut s SetupScatteredUi) panel(root ecs.Entity, node ui.Node, bg color.Color, caption string) ecs.EntityCommands {
	p := s.commands.spawn(node).insert(ui.BackgroundColor{bg}).insert(ecs.ChildOf{root}).id()
	return s.commands.spawn(ui.Text{caption}).insert(ecs.ChildOf{p})
}

fn (mut s SetupScatteredUi) run() ! {
	s.commands.spawn(camera.Camera2d{})
	root := s.commands.spawn(ui.Node{
		width:  ui.percent(100)
		height: ui.percent(100)
	}).id()
	panel := fn (left ui.Val, top ui.Val, bottom ui.Val) ui.Node {
		return ui.Node{
			position_type: .absolute
			left:          left
			top:           top
			bottom:        bottom
			width:         ui.px(280)
			padding:       ui.ui_rect_all(ui.px(12))
			border_radius: ui.border_radius_all(ui.px(8))
		}
	}
	s.panel(root, panel(ui.px(20), ui.px(20), ui.val_auto), color.srgba(0.1, 0.1, 0.1,
		0.8), 'Directional Navigation Demo\n\nUse arrow keys to navigate.\nPress Enter to interact.\n\nButtons are scattered irregularly,\nbut navigation is automatic!')
	s.panel(root, panel(ui.px(20), ui.val_auto, ui.px(80)), color.srgba(0.1, 0.5, 0.1,
		0.8), 'Focused: None')
		.insert(FocusDisplay{})
		.insert(text.TextFont{ font_size: text.FontSize.px(20) })
	s.panel(root, panel(ui.px(20), ui.val_auto, ui.px(20)), color.srgba(0.5, 0.1, 0.5,
		0.8), 'Last Key: None')
		.insert(KeyDisplay{})
		.insert(text.TextFont{ font_size: text.FontSize.px(20) })
	positions := [[f32(350), 100], [f32(520), 120], [f32(700), 90], [f32(380), 220], [f32(600),
		240], [f32(450), 340], [f32(620), 360], [f32(360), 480], [f32(540), 460], [f32(720), 490]]
	for i, p in positions {
		tf := if i == 4 {
			ui.UiTransform{
				scale:    math.vec2(1.2, 1.2)
				rotation: f32(stdmath.pi) / 2
			}
		} else {
			ui.UiTransform{}
		}
		b := s.commands.spawn(ui.Node{
			position_type:   .absolute
			left:            ui.px(p[0])
			top:             ui.px(p[1])
			width:           ui.px(140)
			height:          ui.px(80)
			border:          ui.ui_rect_all(ui.px(4))
			justify_content: .center
			align_items:     .center
			border_radius:   ui.border_radius_all(ui.px(12))
		})
			.insert(ecs.Name.new('Button ${i + 1}'))
			.insert(ui_widgets.Button{})
			.insert(input_focus.TabIndex{0})
			.insert(tf)
			.insert(ui.AutoDirectionalNavigation{})
			.insert(ResetTimer{})
			.insert(ui.BackgroundColor{normal_button})
			.insert(ecs.ChildOf{root})
			.id()
		s.commands.spawn(ui.Text{'Button ${i + 1}'})
			.insert(text.TextLayout{ justify: .center })
			.insert(ecs.ChildOf{b})
	}
}

struct NamedButton {
	entity ecs.Entity
	name   &ecs.Name
	_      ecs.With[ui_widgets.Button]
}

// InitFocus focuses "Button 1" (Bevy's `init_focus`).
struct InitFocus {
mut:
	commands ecs.Commands
	buttons  ecs.Query[NamedButton]
}

fn (mut s InitFocus) run() ! {
	for b in s.buttons.iter() {
		if b.name.name == 'Button 1' {
			s.commands.entity(b.entity).insert(input_focus.AutoFocus{})
			break
		}
	}
}

struct ProcessInputs {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	state ecs.ResMut[ActionState]
}

fn (mut s ProcessInputs) run() ! {
	mut st := s.state.get_mut()
	st.pressed.clear()
	for i, k in nav_keys {
		if s.keys.get().just_pressed(k) {
			st.pressed << unsafe { NavActionKind(i) }
		}
	}
}

// Navigate moves the focus by automatic directional navigation (Bevy's
// `navigate`).
struct Navigate {
mut:
	world ecs.WorldAccess
}

fn (mut s Navigate) run() ! {
	mut w := s.world.get_mut()
	st := w.get_resource[ActionState]() or { return }
	ew := int(st.has(.right)) - int(st.has(.left))
	ns := int(st.has(.up)) - int(st.has(.down))
	dir := math.dir2_from_xy(f32(ew), f32(ns)) or { return }
	ui.auto_directional_navigate(mut w, math.compass_octant_from_dir2(dir)) or {}
}

struct FocusText {
mut:
	t &ui.Text
	_ ecs.With[FocusDisplay]
}

struct UpdateFocusDisplay {
	focus ecs.Res[input_focus.InputFocus]
mut:
	buttons ecs.Query[NamedButton]
	display ecs.Query[FocusText]
}

fn (mut s UpdateFocusDisplay) run() ! {
	if !s.focus.is_changed() {
		return
	}
	mut d := s.display.single_mut() or { return }
	if f := focus_of(s.focus) {
		d.t.text = if b := s.buttons.get(f) {
			'Focused: ${b.name.name}'
		} else {
			'Focused: Unknown'
		}
	} else {
		d.t.text = 'Focused: None'
	}
}

struct KeyText {
mut:
	t &ui.Text
	_ ecs.With[KeyDisplay]
}

struct UpdateKeyDisplay {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	display ecs.Query[KeyText]
}

fn (mut s UpdateKeyDisplay) run() ! {
	mut d := s.display.single_mut() or { return }
	for i, k in nav_keys {
		if s.keys.get().just_pressed(k) {
			d.t.text = 'Last Key: ${nav_key_names[i]}'
			return
		}
	}
}

struct BorderItem {
	entity ecs.Entity
mut:
	border &ui.BorderColor
}

struct HighlightFocusedElement {
	focus   ecs.Res[input_focus.InputFocus]
	visible ecs.Res[input_focus.InputFocusVisible]
mut:
	q ecs.Query[BorderItem]
}

fn (mut s HighlightFocusedElement) run() ! {
	focused := focus_of(s.focus)
	for mut item in s.q.iter_mut() {
		mut on := false
		if f := focused {
			on = f == item.entity && s.visible.get().visible
		}
		unsafe {
			*item.border = if on { ui.border_color_all(focused_border) } else { ui.BorderColor{} }
		}
	}
}

// InteractWithFocusedButton clicks the focused button on Enter (Bevy's
// `interact_with_focused_button`).
struct InteractWithFocusedButton {
	state ecs.Res[ActionState]
	focus ecs.Res[input_focus.InputFocus]
mut:
	commands ecs.Commands
}

fn (mut s InteractWithFocusedButton) run() ! {
	if !s.state.get().has(.select) {
		return
	}
	f := focus_of(s.focus) or { return }
	s.commands.trigger(picking.PointerClick{
		entity:  f
		pointer: picking.Pointer{
			id: picking.pointer_mouse
		}
		button:  .primary
		count:   1
	})
}

// focus_of reads the focused entity through a typed pointer: the pinned
// compiler loses a generic resource's type across modules.
fn focus_of(r ecs.Res[input_focus.InputFocus]) ?ecs.Entity {
	f := unsafe { &input_focus.InputFocus(r.get()) }
	return f.get()
}
