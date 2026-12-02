// standard_widgets (Bevy's `examples/ui/widgets/standard_widgets.rs`): the
// headless widgets of `ui_widgets` (a button, a slider, a checkbox, a radio
// group and a menu in a popover) with the example's own styles. The radio group
// picks the slider's track click behaviour; D toggles the widgets' disabled
// state.
//
// Changes from Bevy: widgets are spawned with commands rather than bundles and
// `children!`; Bevy's `observe(...)` bundle effects are `observe` calls on the
// spawned entities; the style systems restyle every widget each frame instead
// of reacting to `Changed`, `Added` and `RemovedComponents` (the result is the
// same, and these are a handful of entities).
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.basic
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.log as vlog
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.ui_widgets
import volery.pkg.window

const log = vlog.target('standard_widgets')

const normal_button = color.srgb(0.15, 0.15, 0.15)
const hovered_button = color.srgb(0.25, 0.25, 0.25)
const pressed_button = color.srgb(0.35, 0.75, 0.35)
const slider_track = color.srgb(0.05, 0.05, 0.05)
const slider_thumb = color.srgb(0.35, 0.75, 0.35)
const element_outline = color.srgb(0.45, 0.45, 0.45)
const element_fill = color.srgb(0.35, 0.75, 0.35)
const element_fill_disabled = color.srgb(0.5019608, 0.5019608, 0.5019608)
const font_path = 'fonts/FiraSans-Bold.ttf'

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
		.add_plugins(input_focus.InputDispatchPlugin{})
		.add_plugins(input_focus.TabNavigationPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.insert_resource(DemoWidgetStates{
		slider_value: 50
		slider_click: .snap
	})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.chain([
			ecs.system(UpdateWidgetValues{}),
			ecs.system(UpdateButtonStyle{}),
			ecs.system(UpdateSliderStyle{}),
			ecs.system(UpdateCheckboxOrRadioStyle{}),
			ecs.system(UpdateMenuItemStyle{}),
			ecs.system(ToggleDisabled{}),
		]))
		.run()
}

// DemoButton marks buttons with the demo style.
struct DemoButton {}

// DemoSlider marks sliders with the demo style.
struct DemoSlider {}

// DemoSliderThumb marks the slider's thumb.
struct DemoSliderThumb {}

// DemoCheckbox marks checkboxes with the demo style.
struct DemoCheckbox {}

// DemoRadio is a styled radio button and the track click it selects.
struct DemoRadio {
	value ui_widgets.TrackClick
}

// DemoMenuAnchor is the node the menu popup is spawned under.
struct DemoMenuAnchor {}

// DemoMenuButton marks the menu button.
struct DemoMenuButton {}

// DemoMenuItem marks menu items.
struct DemoMenuItem {}

// DemoWidgetStates is the app's model, which the widgets edit.
struct DemoWidgetStates {
mut:
	slider_value f32
	slider_click ui_widgets.TrackClick
}

struct DemoSliderItem {
	entity ecs.Entity
	_      ecs.With[DemoSlider]
mut:
	slider ecs.Mut[ui_widgets.Slider]
}

struct DemoRadioItem {
	entity  ecs.Entity
	radio   &DemoRadio
	checked ecs.Has[ui.Checked]
}

// UpdateWidgetValues pushes the model into the widgets when it changed.
struct UpdateWidgetValues {
	states ecs.Res[DemoWidgetStates]
mut:
	sliders  ecs.Query[DemoSliderItem]
	radios   ecs.Query[DemoRadioItem]
	commands ecs.Commands
}

fn (mut s UpdateWidgetValues) run() ! {
	if !s.states.is_changed() {
		return
	}
	st := s.states.get()
	for mut sl in s.sliders.iter_mut() {
		s.commands.entity(sl.entity).insert(ui_widgets.SliderValue{st.slider_value})
		if sl.slider.get().track_click != st.slider_click {
			mut slider := sl.slider.get_mut()
			slider.track_click = st.slider_click
		}
	}
	for r in s.radios.iter() {
		will_be_checked := r.radio.value == st.slider_click
		if will_be_checked != r.checked.value {
			if will_be_checked {
				s.commands.entity(r.entity).insert(ui.Checked{})
			} else {
				s.commands.entity(r.entity).remove[ui.Checked]()
			}
		}
	}
}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
	font := text.font(s.server.get().load[text.Font](font_path))
	root := s.commands.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		align_items:     .center
		justify_content: .center
		display:         .flex
		flex_direction:  .column
		row_gap:         ui.px(10)
	})
		.insert(input_focus.tab_group(0))
		.id()
	spawn_button(mut s.commands, root, font).observe(ecs.observer(LogButtonClick{}))
	spawn_slider(mut s.commands, root, 0, 100, 50).observe(ecs.observer(OnSliderChange{}))
	spawn_checkbox(mut s.commands, root, font, 'Checkbox').observe(ecs.observer(ui_widgets.CheckboxSelfUpdate{}))
	spawn_radio_group(mut s.commands, root, font).observe(ecs.observer(OnRadioChange{}))
	spawn_menu_button(mut s.commands, root, font)
	s.commands.spawn(ui.Text{"Press 'D' to toggle widget disabled states"}).insert(ecs.ChildOf{root})
}

struct LogButtonClick {
mut:
	ev ecs.On[ui_widgets.Activate]
}

fn (mut o LogButtonClick) run() ! {
	log.info('Button clicked!')
}

struct OnSliderChange {
mut:
	ev     ecs.On[ui_widgets.ValueChange[f32]]
	states ecs.ResMut[DemoWidgetStates]
}

fn (mut o OnSliderChange) run() ! {
	o.states.get_mut().slider_value = o.ev.event().value
}

struct RadioValue {
	radio &DemoRadio
}

struct OnRadioChange {
mut:
	ev     ecs.On[ui_widgets.ValueChange[ecs.Entity]]
	states ecs.ResMut[DemoWidgetStates]
	radios ecs.Query[RadioValue]
}

fn (mut o OnRadioChange) run() ! {
	r := o.radios.get(o.ev.event().value) or { return }
	o.states.get_mut().slider_click = r.radio.value
}

fn caption(mut c ecs.Commands, parent ecs.Entity, font text.FontSource, label string, size f32) {
	c.spawn(ui.Text{label})
		.insert(text.TextFont{
			font:      font
			font_size: text.FontSize.px(size)
		})
		.insert(text.TextColor{color.srgb(0.9, 0.9, 0.9)})
		.insert(ui.TextShadow{})
		.insert(ecs.ChildOf{parent})
}

fn spawn_button(mut c ecs.Commands, root ecs.Entity, font text.FontSource) ecs.EntityCommands {
	b := c.spawn(ui.Node{
		width:           ui.px(150)
		height:          ui.px(65)
		border:          ui.ui_rect_all(ui.px(5))
		border_radius:   ui.border_radius_all(ui.val_max)
		justify_content: .center
		align_items:     .center
	})
		.insert(DemoButton{})
		.insert(ui_widgets.Button{})
		.insert(picking.Hovered{})
		.insert(input_focus.TabIndex{0})
		.insert(ui.border_color_all(color.color_black))
		.insert(ui.BackgroundColor{normal_button})
		.insert(ecs.ChildOf{root})
	caption(mut c, b.id(), font, 'Button', 33)
	return b
}

fn spawn_menu_button(mut c ecs.Commands, root ecs.Entity, font text.FontSource) {
	anchor := c.spawn(ui.Node{})
		.insert(DemoMenuAnchor{})
		.insert(ecs.ChildOf{root})
		.observe(ecs.observer(OnMenuEvent{}))
		.id()
	b := c.spawn(ui.Node{
		width:           ui.px(200)
		height:          ui.px(65)
		border:          ui.ui_rect_all(ui.px(5))
		box_sizing:      .border_box
		justify_content: .space_between
		align_items:     .center
		padding:         ui.ui_rect_axes(ui.px(16), ui.px(0))
		border_radius:   ui.border_radius_all(ui.px(5))
	})
		.insert(DemoMenuButton{})
		.insert(ui_widgets.Button{})
		.insert(ui_widgets.MenuButton{})
		.insert(picking.Hovered{})
		.insert(input_focus.TabIndex{0})
		.insert(ui.border_color_all(color.color_black))
		.insert(ui.BackgroundColor{normal_button})
		.insert(ecs.ChildOf{anchor})
		.id()
	caption(mut c, b, font, 'Menu', 33)
	c.spawn(ui.Node{
		width:  ui.px(12)
		height: ui.px(12)
	})
		.insert(ui.BackgroundColor{color.Color(basic.gray)})
		.insert(ecs.ChildOf{b})
}

struct ButtonStyleItem {
	pressed  ecs.Has[ui.Pressed]
	hovered  &picking.Hovered
	disabled ecs.Has[ui.InteractionDisabled]
	children &ecs.Children
	_        ecs.With[DemoButton]
mut:
	bg     ecs.Mut[ui.BackgroundColor]
	border ecs.Mut[ui.BorderColor]
}

struct TextItem {
mut:
	label ecs.Mut[ui.Text]
}

// UpdateButtonStyle restyles the demo button (Bevy's `update_button_style`
// and `update_button_style2`).
struct UpdateButtonStyle {
mut:
	buttons ecs.Query[ButtonStyleItem]
	texts   ecs.Query[TextItem]
}

fn (mut s UpdateButtonStyle) run() ! {
	for mut b in s.buttons.iter_mut() {
		kids := b.children.entities
		if kids.len == 0 {
			continue
		}
		mut t := s.texts.get_mut(kids[0]) or { continue }
		label, bg, border := if b.disabled.value {
			'Disabled', normal_button, color.Color(basic.gray)
		} else if b.hovered.hovered && b.pressed.value {
			'Press', pressed_button, color.Color(basic.red)
		} else if b.hovered.hovered {
			'Hover', hovered_button, color.Color(basic.white)
		} else {
			'Button', normal_button, color.Color(basic.black)
		}
		if t.label.get().text != label {
			mut tx := t.label.get_mut()
			tx.text = label
		}
		if b.bg.get().color != bg {
			mut c := b.bg.get_mut()
			c.color = bg
		}
		if b.border.get().top != border {
			mut bc := b.border.get_mut()
			unsafe {
				*bc = ui.border_color_all(border)
			}
		}
	}
}

fn spawn_slider(mut c ecs.Commands, root ecs.Entity, min f32, max f32, value f32) ecs.EntityCommands {
	s := c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .column
		justify_content: .center
		align_items:     .stretch
		justify_items:   .center
		column_gap:      ui.px(4)
		height:          ui.px(12)
		width:           ui.percent(30)
	})
		.insert(ecs.Name.new('Slider'))
		.insert(picking.Hovered{})
		.insert(DemoSlider{})
		.insert(ui_widgets.Slider{
			track_click: .snap
		})
		.insert(ui_widgets.SliderValue{value})
		.insert(ui_widgets.SliderRange.new(min, max))
		.insert(input_focus.TabIndex{0})
		.insert(ecs.ChildOf{root})
	// The track.
	c.spawn(ui.Node{
		height:        ui.px(6)
		border_radius: ui.border_radius_all(ui.px(3))
	})
		.insert(ui.BackgroundColor{slider_track})
		.insert(ecs.ChildOf{s.id()})
	// The thumb's travel: the track less the thumb's width.
	travel := c.spawn(ui.Node{
		display:       .flex
		position_type: .absolute
		left:          ui.px(0)
		right:         ui.px(12)
		top:           ui.px(0)
		bottom:        ui.px(0)
	})
		.insert(ecs.ChildOf{s.id()})
		.id()
	c.spawn(ui.Node{
		display:       .flex
		width:         ui.px(12)
		height:        ui.px(12)
		position_type: .absolute
		left:          ui.percent(0) // set from the slider's value
		border_radius: ui.border_radius_all(ui.val_max)
	})
		.insert(DemoSliderThumb{})
		.insert(ui_widgets.SliderThumb{})
		.insert(ui.BackgroundColor{slider_thumb})
		.insert(ecs.ChildOf{travel})
	return s
}

struct SliderStyleItem {
	entity   ecs.Entity
	value    &ui_widgets.SliderValue
	range    &ui_widgets.SliderRange
	hovered  &picking.Hovered
	drag     &ui_widgets.SliderDragState
	disabled ecs.Has[ui.InteractionDisabled]
	_        ecs.With[DemoSlider]
}

struct ThumbStyleItem {
	no_slider ecs.Without[DemoSlider]
	_         ecs.With[DemoSliderThumb]
mut:
	node ecs.Mut[ui.Node]
	bg   ecs.Mut[ui.BackgroundColor]
}

struct KidsItem {
	children &ecs.Children
}

// UpdateSliderStyle places the thumb from the value and colours it (Bevy's
// `update_slider_style` and `update_slider_style2`).
struct UpdateSliderStyle {
mut:
	sliders ecs.Query[SliderStyleItem]
	thumbs  ecs.Query[ThumbStyleItem]
	kids    ecs.Query[KidsItem]
}

// descendants returns `e`'s descendants, breadth first.
fn (mut s UpdateSliderStyle) descendants(e ecs.Entity) []ecs.Entity {
	mut out := []ecs.Entity{}
	mut queue := [e]
	for queue.len > 0 {
		cur := queue[0]
		queue.delete(0)
		k := s.kids.get(cur) or { continue }
		out << k.children.entities
		queue << k.children.entities
	}
	return out
}

fn (mut s UpdateSliderStyle) run() ! {
	for sl in s.sliders.iter() {
		left := ui.percent(sl.range.thumb_position(sl.value.value) * 100)
		c := thumb_color(sl.disabled.value, sl.hovered.hovered || sl.drag.dragging)
		for child in s.descendants(sl.entity) {
			mut t := s.thumbs.get_mut(child) or { continue }
			if t.node.get().left != left {
				mut n := t.node.get_mut()
				n.left = left
			}
			if t.bg.get().color != c {
				mut bg := t.bg.get_mut()
				bg.color = c
			}
		}
	}
}

fn thumb_color(disabled bool, hovered bool) color.Color {
	return if disabled {
		element_fill_disabled
	} else if hovered {
		slider_thumb.lighter(0.3)
	} else {
		slider_thumb
	}
}

// spawn_toggle spawns a checkbox or radio button's box, mark and caption under
// `e`; a radio's box and mark are round.
fn spawn_toggle(mut c ecs.Commands, e ecs.Entity, font text.FontSource, label string, round bool) {
	radius := if round { ui.border_radius_all(ui.val_max) } else { ui.border_radius_all(ui.px(3)) }
	box := c.spawn(ui.Node{
		display:       .flex
		width:         ui.px(16)
		height:        ui.px(16)
		border:        ui.ui_rect_all(ui.px(2))
		border_radius: radius
	})
		.insert(ui.border_color_all(element_outline))
		.insert(ecs.ChildOf{e})
		.id()
	c.spawn(ui.Node{
		display:       .flex
		width:         ui.px(8)
		height:        ui.px(8)
		position_type: .absolute
		left:          ui.px(2)
		top:           ui.px(2)
		border_radius: if round { ui.border_radius_all(ui.val_max) } else { ui.BorderRadius{} }
	})
		.insert(ui.BackgroundColor{element_fill})
		.insert(ecs.ChildOf{box})
	c.spawn(ui.Text{label})
		.insert(text.TextFont{
			font:      font
			font_size: text.FontSize.px(20)
		})
		.insert(ecs.ChildOf{e})
}

fn toggle_node() ui.Node {
	return ui.Node{
		display:         .flex
		flex_direction:  .row
		justify_content: .flex_start
		align_items:     .center
		align_content:   .center
		column_gap:      ui.px(4)
	}
}

fn spawn_checkbox(mut c ecs.Commands, root ecs.Entity, font text.FontSource, label string) ecs.EntityCommands {
	cb := c.spawn(toggle_node())
		.insert(ecs.Name.new('Checkbox'))
		.insert(picking.Hovered{})
		.insert(DemoCheckbox{})
		.insert(ui_widgets.Checkbox{})
		.insert(input_focus.TabIndex{0})
		.insert(ecs.ChildOf{root})
	spawn_toggle(mut c, cb.id(), font, label, false)
	return cb
}

fn spawn_radio_group(mut c ecs.Commands, root ecs.Entity, font text.FontSource) ecs.EntityCommands {
	g := c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		align_items:    .start
		column_gap:     ui.px(4)
	})
		.insert(ecs.Name.new('RadioGroup'))
		.insert(ui_widgets.RadioGroup{})
		.insert(input_focus.TabIndex{0})
		.insert(ecs.ChildOf{root})
	for r in [RadioSpec{.drag, 'Slider Drag'}, RadioSpec{.step, 'Slider Step'},
		RadioSpec{.snap, 'Slider Snap'}] {
		e := c.spawn(toggle_node())
			.insert(ecs.Name.new('RadioButton'))
			.insert(picking.Hovered{})
			.insert(DemoRadio{r.value})
			.insert(ui_widgets.RadioButton{})
			.insert(ecs.ChildOf{g.id()})
			.id()
		spawn_toggle(mut c, e, font, r.label, true)
	}
	return g
}

struct RadioSpec {
	value ui_widgets.TrackClick
	label string
}

struct ToggleStyleItem {
	checked  ecs.Has[ui.Checked]
	hovered  &picking.Hovered
	disabled ecs.Has[ui.InteractionDisabled]
	children &ecs.Children
	_        ecs.With[ui.Checkable]
}

struct ToggleBoxItem {
	children &ecs.Children
	no_check ecs.Without[DemoCheckbox]
	no_radio ecs.Without[DemoRadio]
mut:
	border ecs.Mut[ui.BorderColor]
}

struct ToggleMarkItem {
	no_check ecs.Without[DemoCheckbox]
	no_radio ecs.Without[DemoRadio]
	no_kids  ecs.Without[ecs.Children]
mut:
	bg ecs.Mut[ui.BackgroundColor]
}

// UpdateCheckboxOrRadioStyle colours each checkbox and radio button's box and
// mark (Bevy's `update_checkbox_or_radio_style` and its `2`).
struct UpdateCheckboxOrRadioStyle {
mut:
	toggles ecs.Query[ToggleStyleItem]
	boxes   ecs.Query[ToggleBoxItem]
	marks   ecs.Query[ToggleMarkItem]
}

fn (mut s UpdateCheckboxOrRadioStyle) run() ! {
	for t in s.toggles.iter() {
		box_id := t.children.first() or { continue }
		mut b := s.boxes.get_mut(box_id) or { continue }
		mark_id := b.children.first() or {
			log.warn('Checkbox does not have a mark entity.')
			continue
		}
		mut m := s.marks.get_mut(mark_id) or {
			log.warn('Checkbox mark entity lacking a background color.')
			continue
		}
		outline := if t.disabled.value {
			element_outline.with_alpha(0.2)
		} else if t.hovered.hovered {
			element_outline.lighter(0.2)
		} else {
			element_outline
		}
		if b.border.get().top != outline {
			mut bc := b.border.get_mut()
			unsafe {
				*bc = ui.border_color_all(outline)
			}
		}
		mark := if !t.checked.value {
			color.color_none
		} else if t.disabled.value {
			element_fill_disabled
		} else {
			element_fill
		}
		if m.bg.get().color != mark {
			mut bg := m.bg.get_mut()
			bg.color = mark
		}
	}
}

struct AnchorItem {
	entity   ecs.Entity
	children &ecs.Children
	_        ecs.With[DemoMenuAnchor]
}

struct PopupItem {
	_ ecs.With[ui_widgets.MenuPopup]
}

// OnMenuEvent opens, toggles and closes the menu and focuses its button
// (Bevy's `on_menu_event`).
struct OnMenuEvent {
mut:
	ev       ecs.On[ui_widgets.MenuEvent]
	anchors  ecs.Query[AnchorItem]
	popups   ecs.Query[PopupItem]
	server   ecs.Res[asset.AssetServer]
	focus    ecs.ResMut[input_focus.InputFocus]
	commands ecs.Commands
}

fn (mut o OnMenuEvent) run() ! {
	anchor := o.anchors.single() or { return }
	mut popup := ?ecs.Entity(none)
	for c in anchor.children.entities {
		if o.popups.contains(c) {
			popup = c
			break
		}
	}
	action := o.ev.event().action
	log.info('Menu action: ${action.kind}')
	match action.kind {
		.open {
			if popup == none {
				o.spawn_menu(anchor.entity)
			}
		}
		.toggle {
			if p := popup {
				o.commands.entity(p).despawn()
			} else {
				o.spawn_menu(anchor.entity)
			}
		}
		.close_all {
			if p := popup {
				o.commands.entity(p).despawn()
			}
		}
		.focus_root {
			f := unsafe { &input_focus.InputFocus(o.focus.get_mut()) }
			f.set(anchor.entity, .navigated)
		}
	}
}

fn (mut o OnMenuEvent) spawn_menu(anchor ecs.Entity) {
	font := text.font(o.server.get().load[text.Font](font_path))
	menu := o.commands.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		min_height:     ui.px(10)
		min_width:      ui.percent(100)
		border:         ui.ui_rect_all(ui.px(1))
		position_type:  .absolute
	})
		.insert(ui_widgets.MenuPopup{})
		.insert(ui.border_color_all(color.Color(basic.green)))
		.insert(ui.BackgroundColor{color.Color(basic.gray)})
		.insert(ui.box_shadow(color.Color(basic.black).with_alpha(0.9), ui.px(0), ui.px(0),
			ui.px(1), ui.px(4)))
		.insert(ui.GlobalZIndex{100})
		.insert(ui_widgets.Popover{
			positions:     [
				ui_widgets.PopoverPlacement{
					side:  .bottom
					align: .start
					gap:   2
				},
				ui_widgets.PopoverPlacement{
					side:  .top
					align: .start
					gap:   2
				},
			]
			window_margin: 10
		})
		.insert(ui.OverrideClip{})
		.id()
	for _ in 0 .. 4 {
		item := o.commands.spawn(ui.Node{
			padding:         ui.ui_rect_axes(ui.px(8), ui.px(2))
			justify_content: .center
			align_items:     .start
		})
			.insert(DemoMenuItem{})
			.insert(ui_widgets.MenuItem{})
			.insert(picking.Hovered{})
			.insert(input_focus.TabIndex{0})
			.insert(ui.BackgroundColor{normal_button})
			.insert(ecs.ChildOf{menu})
			.id()
		caption(mut o.commands, item, font, 'Menu Item', 33)
	}
	o.commands.entity(anchor).add_child(menu)
}

struct MenuItemStyleItem {
	pressed  ecs.Has[ui.Pressed]
	hovered  &picking.Hovered
	disabled ecs.Has[ui.InteractionDisabled]
	_        ecs.With[DemoMenuItem]
mut:
	bg ecs.Mut[ui.BackgroundColor]
}

// UpdateMenuItemStyle colours menu items (Bevy's `update_menu_item_style` and
// its `2`).
struct UpdateMenuItemStyle {
mut:
	items ecs.Query[MenuItemStyleItem]
}

fn (mut s UpdateMenuItemStyle) run() ! {
	for mut mi in s.items.iter_mut() {
		c := if !mi.disabled.value && mi.hovered.hovered && mi.pressed.value {
			pressed_button
		} else if !mi.disabled.value && mi.hovered.hovered {
			hovered_button
		} else {
			normal_button
		}
		if mi.bg.get().color != c {
			mut bg := mi.bg.get_mut()
			bg.color = c
		}
	}
}

struct InteractiveItem {
	entity   ecs.Entity
	disabled ecs.Has[ui.InteractionDisabled]
	button   ecs.Has[ui_widgets.Button]
	slider   ecs.Has[ui_widgets.Slider]
	checkbox ecs.Has[ui_widgets.Checkbox]
	radio    ecs.Has[ui_widgets.RadioButton]
}

// ToggleDisabled toggles `InteractionDisabled` on every widget when D is
// pressed (Bevy's `toggle_disabled`; a menu button is also a `Button`).
struct ToggleDisabled {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	widgets  ecs.Query[InteractiveItem]
	commands ecs.Commands
}

fn (mut s ToggleDisabled) run() ! {
	keys := unsafe { &input.ButtonInput[input.KeyCode](s.keys.get()) }
	if !keys.just_pressed(.key_d) {
		return
	}
	for w in s.widgets.iter() {
		if !(w.button.value || w.slider.value || w.checkbox.value || w.radio.value) {
			continue
		}
		if w.disabled.value {
			log.info('Widget enabled')
			s.commands.entity(w.entity).remove[ui.InteractionDisabled]()
		} else {
			log.info('Widget disabled')
			s.commands.entity(w.entity).insert(ui.InteractionDisabled{})
		}
	}
}
