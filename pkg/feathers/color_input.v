module feathers

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers colour input, ported from Bevy 0.20
// `bevy_feathers/src/controls/color_input.rs`: a button showing a colour
// swatch which, when clicked, opens a lazily built popup holding a colour
// picker (a mode selector, a colour wheel or plane, channel sliders with
// number inputs, a hex input, a swatch and a grid of recent colours).
//
// Differences from Bevy: the popup's `#name` references are recorded in
// `PopupEntityRefs` from the entity ids the constructor spawns; Bevy's scene
// `Ready` event is an observer of the popup's `ChildOf` insertion (the lazy
// menu attaches the popup to the colour input after spawning all of it);
// Bevy's `ColorSwatchGridUpdate` system param is the
// `color_swatch_grid_update` command. Plane events are spelled
// `ValueChange[math.Vec2T[f32]]`: the `math.Vec2` alias as a generic argument
// emits an undefined C type in programs outside this module (pinned compiler
// bug).

const recent_colors_columns = u32(12)
const recent_colors_rows = u32(2)
const recent_colors_count = int(recent_colors_columns * recent_colors_rows)

// ColorInputValue is the value of the colour input (Bevy's
// `ColorInputValue`). Insert a new one to change the colour.
pub struct ColorInputValue {
pub:
	color color.Color = color.color_white
}

// ColorInputMode is a supported colour editing mode (Bevy's
// `ColorInputMode`).
pub enum ColorInputMode {
	wheel    // hue/saturation/lightness mode with colour wheel (the default)
	rg_plane // red/green/blue mode with R/G plane
	hs_plane // hue/saturation/lightness mode with H/S plane
}

// ColorInputSettings holds the user preferences of the colour input (Bevy's
// `ColorInputSettings`). It is global (shared between all picker instances),
// because it's a user preference.
//
// This means that the choice of colour space is "sticky": when the user
// chooses RGB or HSL modes, the next time the picker opens, even if it's
// editing a different entity or colour attribute, the picker will be in that
// mode. The assumption is that artists have a preferred mode and will
// generally stick with it.
pub struct ColorInputSettings {
pub mut:
	mode          ColorInputMode // which colour space we're editing
	recent_colors []color.Color  // recently edited colours, most recent first
}

// add_recent_color pushes the new colour onto the head of the list, and
// removes any duplicate entries. Also trims the list size to 24 items, which
// is the size of the grid (Bevy's `add_recent_color`).
pub fn (mut s ColorInputSettings) add_recent_color(c color.Color) {
	for i, existing in s.recent_colors {
		if existing == c {
			s.recent_colors.delete(i)
			break
		}
	}
	s.recent_colors.insert(0, c)
	if s.recent_colors.len > recent_colors_count {
		s.recent_colors.trim(recent_colors_count)
	}
}

// FeathersColorInput marks a button which displays a colour swatch; when
// clicked, it displays a popup containing a colour picker (Bevy's
// `FeathersColorInput`). It requires `ColorInputValue`.
//
// It emits `ui_widgets.ValueChange[color.Color]` when the colour is edited;
// add `ColorInputSelfUpdate` (or update `ColorInputValue` yourself) to apply
// it. The picker's sticky user preferences are in `ColorInputSettings`.
pub struct FeathersColorInput {}

// required adds `ColorInputValue`.
pub fn (f FeathersColorInput) required() []ecs.Required {
	return [ecs.require(ColorInputValue{})]
}

// ColorInputProps are the props of `color_input` (Bevy's
// `FeathersColorInputProps`).
@[params]
pub struct ColorInputProps {
pub:
	// opaque_color_percentage is the percentage of the swatch that displays
	// the opaque version of the current colour.
	opaque_color_percentage f32
}

// ButtonEntityRefs references the button's swatch (Bevy's
// `ButtonEntityRefs`).
struct ButtonEntityRefs {
	swatch ecs.Entity
}

// PopupEntityRefs references the popup's internal widgets, so that we don't
// have to trawl the hierarchy looking for them (Bevy's `PopupEntityRefs`).
struct PopupEntityRefs {
mut:
	mode_wheel ecs.Entity
	mode_rgb   ecs.Entity
	mode_hsl   ecs.Entity
	wheel      ecs.Entity
	rg_plane   ecs.Entity
	hs_plane   ecs.Entity

	rgb_group ecs.Entity
	hsl_group ecs.Entity

	r_slider ecs.Entity
	r_input  ecs.Entity
	g_slider ecs.Entity
	g_input  ecs.Entity
	b_slider ecs.Entity
	b_input  ecs.Entity

	h_slider ecs.Entity
	h_input  ecs.Entity
	s_slider ecs.Entity
	s_input  ecs.Entity
	l_slider ecs.Entity
	l_input  ecs.Entity

	a_slider ecs.Entity
	a_input  ecs.Entity

	hex_input_container ecs.Entity
	hex_input           ecs.Entity
	swatch              ecs.Entity
	recent              ecs.Entity
}

// SourceColorSpace is the colour model that is the current source of truth
// (Bevy's `SourceColorSpace`).
enum SourceColorSpace {
	rgb
	hsl
}

// ColorInputState tracks the current colour value and which colour space we
// are editing (Bevy's `ColorInputState`). It keeps separate RGB and HSL
// colours, not one `color.Color`, for the reasons given in `change_source`.
struct ColorInputState {
mut:
	source SourceColorSpace // which colour space is the source of truth
	rgb    color.Srgba = color.srgba_new(1, 1, 1, 1) // the current RGB colour
	hsl    color.Hsla  = color.Hsla{
		lightness: 1
		alpha:     1
	} // the current HSL colour
}

// change_source synchronises the colours when switching colour spaces (Bevy's
// `ColorInputState::change_source`).
//
// The colour source is determined by which panel is shown. When controls are
// interacted with, only the current source is updated; when we switch colour
// sources, the new source is updated from the previous source. Separate
// values per colour space prevent lossy conversions: an RGB colour with no
// saturation has an indeterminate hue, so a colour model's channels are only
// overwritten when they're well-defined in the source colour.
fn (mut s ColorInputState) change_source(next_source SourceColorSpace) {
	if next_source == s.source {
		return
	}
	match s.source {
		.rgb {
			hsl := s.rgb.to_hsla()
			// Copy `hsl` into `s.hsl`, but leave indeterminate channels unchanged
			// from the previous value.
			epsilon := f32(1e-6)
			// Lightness and alpha are always well-defined.
			s.hsl.lightness = hsl.lightness
			s.hsl.alpha = hsl.alpha
			// Saturation is indeterminate for pure black and pure white.
			if hsl.lightness > epsilon && hsl.lightness < 1.0 - epsilon {
				s.hsl.saturation = hsl.saturation
				// Hue is indeterminate for grays (zero saturation).
				if hsl.saturation > epsilon {
					s.hsl.hue = hsl.hue
				}
			}
		}
		.hsl {
			// Convert HSL to RGB
			s.rgb = s.hsl.to_srgba()
		}
	}
	s.source = next_source
}

// set_channel sets a single channel, returning the resulting colour in the
// current source space (Bevy's `ColorInputState::set_channel`).
fn (mut s ColorInputState) set_channel(channel ColorChannel, value f32) color.Color {
	match channel {
		.red {
			s.rgb.red = value
			return color.Color(s.rgb)
		}
		.green {
			s.rgb.green = value
			return color.Color(s.rgb)
		}
		.blue {
			s.rgb.blue = value
			return color.Color(s.rgb)
		}
		.hsl_hue {
			s.hsl.hue = value
			return color.Color(s.hsl)
		}
		.hsl_saturation {
			s.hsl.saturation = value
			return color.Color(s.hsl)
		}
		.hsl_lightness {
			s.hsl.lightness = value
			return color.Color(s.hsl)
		}
		.alpha {
			if s.source == .rgb {
				s.rgb.alpha = value
				return color.Color(s.rgb)
			}
			s.hsl.alpha = value
			return color.Color(s.hsl)
		}
		else {
			panic('Unsupported color plane type')
		}
	}
}

// to_color returns the current source colour (Bevy's `to_color`).
fn (s &ColorInputState) to_color() color.Color {
	return if s.source == .rgb { color.Color(s.rgb) } else { color.Color(s.hsl) }
}

// to_alpha returns the alpha of the current source colour (Bevy's
// `to_alpha`).
fn (s &ColorInputState) to_alpha() f32 {
	return if s.source == .rgb { s.rgb.alpha } else { s.hsl.alpha }
}

// NumberInputChannel marks a number input with the channel it edits (Bevy's
// `NumberInputChannel`).
struct NumberInputChannel {
	channel ColorChannel
}

// color_input spawns a colour input (Bevy's `FeathersColorInput` scene): a
// lazy menu whose menu tool button shows a swatch of the colour and whose
// popup, `color_input_popup`, is built when it opens.
pub fn color_input(mut c ecs.Commands, props ColorInputProps) ecs.EntityCommands {
	swatch := patch_node(color_swatch(mut c,
		opaque_color_percentage: props.opaque_color_percentage
		corners:                 .none
	), fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			width:        ui.px(18)
			min_width:    ui.px(18)
			height:       ui.px(18)
			flex_grow:    0
			align_self:   .center
			justify_self: .start
		}
	}).id()
	root := lazy_menu(mut c, popup: color_input_popup)
		.insert(FeathersColorInput{})
		.insert(ButtonEntityRefs{swatch})
		.insert(ColorInputState{})
	menu_tool_button(mut c,
		caption: fn [swatch] (mut cc ecs.Commands, parent ecs.Entity) {
			cc.entity(swatch).insert(ecs.ChildOf{parent})
		}
	).insert(ecs.ChildOf{root.id()})
	return root
}

// mode_button spawns one of the popup's mode selector buttons.
fn mode_button(mut c ecs.Commands, caption_ Contents, corners RoundedCorners, accessible string) ecs.EntityCommands {
	return patch_node(button(mut c, caption: caption_, corners: corners), fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			flex_grow: 1
		}
	})
		.insert(ui_widgets.ActivateOnPress{})
		.insert(ui.AccessibleLabel{accessible})
}

// plane_size_node sizes a wheel or plane for the 256 pixel wide popup.
fn plane_size_node(n ui.Node) ui.Node {
	return ui.Node{
		...n
		width:  ui.px(256 + 8)
		height: ui.px(256 + 8)
	}
}

// channel_grid spawns a three-column grid (label, slider, number input).
fn channel_grid(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:               .grid
		column_gap:            ui.px(4)
		row_gap:               ui.px(4)
		grid_template_columns: [
			ui.repeated(1, [ui.grid_auto()]),
			ui.repeated(1, [ui.grid_flex(1)]),
			ui.repeated(1, [ui.grid_px(50)]),
		]
		grid_auto_rows:        [ui.grid_auto()]
		align_items:           .center
	})
}

// channel_slider spawns a colour slider of the popup.
fn channel_slider(mut c ecs.Commands, parent ecs.Entity, channel ColorChannel, accessible string) ecs.Entity {
	return color_slider(mut c, value: 0.5, channel: channel)
		.insert(ui.AccessibleLabel{accessible})
		.insert(ecs.ChildOf{parent})
		.observe(ecs.observer(ColorSliderValueChange{}))
		.id()
}

// channel_number_input spawns a number input of the popup, `grow` patching
// its node to `flex_grow: 1`.
fn channel_number_input(mut c ecs.Commands, parent ecs.Entity, channel ColorChannel, max f32, step f64, grow bool) ecs.Entity {
	mut ni := number_input(mut c)
		.insert(NumberInputValue.f32(0))
		.insert(HardLimit{NumberInputRange.f32(0, max)})
		.insert(NumberInputPrecision{1})
		.insert(NumberInputStep{step})
		.insert(NumberInputChannel{channel})
	if grow {
		ni = patch_node(ni, fn (n ui.Node) ui.Node {
			return ui.Node{
				...n
				flex_grow: 1
			}
		})
	}
	return ni.insert(ecs.ChildOf{parent}).observe(ecs.observer(NumberInputValueChange{})).id()
}

// color_input_popup spawns the lazily constructed menu popup (Bevy's
// `color_input_popup`).
fn color_input_popup(mut c ecs.Commands) ecs.EntityCommands {
	mut refs := PopupEntityRefs{}
	popup := patch_node(menu_popup(mut c), fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			width:   ui.px(256 + 18) // room for 256 px wide plane widgets + padding/border
			row_gap: ui.px(4)
			padding: ui.ui_rect_all(ui.px(4))
		}
	})
		.insert(input_focus.TabIndex{0})
		.observe(ecs.observer(ColorInputPopupReady{}))
		.observe(ecs.observer(ColorInputPopupDespawn{}))
		.insert(ui_widgets.Popover{
			positions:     [
				ui_widgets.PopoverPlacement{
					side:  .bottom
					align: .end
					gap:   2
				},
				ui_widgets.PopoverPlacement{
					side:  .bottom
					align: .start
					gap:   2
				},
				ui_widgets.PopoverPlacement{
					side:  .right
					align: .center
					gap:   2
				},
				ui_widgets.PopoverPlacement{
					side:  .left
					align: .center
					gap:   2
				},
				ui_widgets.PopoverPlacement{
					side:  .top
					align: .end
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
	pid := popup.id()
	// Mode selector
	modes := c.spawn(ui.Node{
		display:        .flex
		flex_direction: .row
		column_gap:     ui.px(1)
	}).insert(ecs.ChildOf{pid}).id()
	refs.mode_wheel = mode_button(mut c, fn (mut cc ecs.Commands, parent ecs.Entity) {
		// U+1F7D5, a circled triangle
		patch_node(caption(mut cc, '🟕'), fn (n ui.Node) ui.Node {
			return ui.Node{
				...n
				top: ui.px(3) // adjust to be visually centered vertically
			}
		}).insert(ecs.ChildOf{parent})
	}, .left, 'Wheel')
		.insert(InheritableFont{
			font:      fonts_symbols
			font_size: text.FontSize.px(17)
			weight:    text.font_weight_normal
		})
		.insert(ecs.ChildOf{modes})
		.observe(ecs.observer(ColorInputModeWheel{}))
		.id()
	refs.mode_rgb = mode_button(mut c, text_caption('RGB'), .none, 'RGB')
		.insert(ecs.ChildOf{modes})
		.observe(ecs.observer(ColorInputModeRgb{}))
		.insert(input_focus.AutoFocus{})
		.id()
	refs.mode_hsl = mode_button(mut c, text_caption('HSL'), .right, 'HSL')
		.insert(ecs.ChildOf{modes})
		.observe(ecs.observer(ColorInputModeHsl{}))
		.id()
	// Wheel and planes
	refs.wheel = patch_node(color_wheel(mut c), plane_size_node)
		.insert(ecs.ChildOf{pid})
		.observe(ecs.observer(ColorInputWheelValueChange{}))
		.id()
	refs.rg_plane = patch_node(color_plane(mut c, plane: .red_green), plane_size_node)
		.insert(ecs.ChildOf{pid})
		.observe(ecs.observer(RgColorPlaneValueChange{}))
		.id()
	refs.hs_plane = patch_node(color_plane(mut c, plane: .hue_saturation), plane_size_node)
		.insert(ecs.ChildOf{pid})
		.observe(ecs.observer(HsColorPlaneValueChange{}))
		.id()
	// RGB sliders
	refs.rgb_group = channel_grid(mut c).insert(ecs.ChildOf{pid}).id()
	label(mut c, 'R').insert(ecs.ChildOf{refs.rgb_group})
	refs.r_slider = channel_slider(mut c, refs.rgb_group, .red, 'Red Channel')
	refs.r_input = channel_number_input(mut c, refs.rgb_group, .red, 255, 20, false)
	label(mut c, 'G').insert(ecs.ChildOf{refs.rgb_group})
	refs.g_slider = channel_slider(mut c, refs.rgb_group, .green, 'Green Channel')
	refs.g_input = channel_number_input(mut c, refs.rgb_group, .green, 255, 20, false)
	label(mut c, 'B').insert(ecs.ChildOf{refs.rgb_group})
	refs.b_slider = channel_slider(mut c, refs.rgb_group, .blue, 'Blue Channel')
	refs.b_input = channel_number_input(mut c, refs.rgb_group, .blue, 255, 20, false)
	// HSL sliders
	refs.hsl_group = channel_grid(mut c).insert(ecs.ChildOf{pid}).id()
	label(mut c, 'H').insert(ecs.ChildOf{refs.hsl_group})
	refs.h_slider = channel_slider(mut c, refs.hsl_group, .hsl_hue, 'Hue Channel')
	refs.h_input = channel_number_input(mut c, refs.hsl_group, .hsl_hue, 360, 30, true)
	label(mut c, 'S').insert(ecs.ChildOf{refs.hsl_group})
	refs.s_slider = channel_slider(mut c, refs.hsl_group, .hsl_saturation, 'Saturation Channel')
	refs.s_input = channel_number_input(mut c, refs.hsl_group, .hsl_saturation, 100, 10,
		true)
	label(mut c, 'L').insert(ecs.ChildOf{refs.hsl_group})
	refs.l_slider = channel_slider(mut c, refs.hsl_group, .hsl_lightness, 'Lightness Channel')
	refs.l_input = channel_number_input(mut c, refs.hsl_group, .hsl_lightness, 100, 10,
		true)
	// Alpha, hex and swatch
	alpha_group := channel_grid(mut c).insert(ecs.ChildOf{pid}).id()
	label(mut c, 'A').insert(ecs.ChildOf{alpha_group})
	refs.a_slider = channel_slider(mut c, alpha_group, .alpha, 'Alpha Channel')
	refs.a_input = channel_number_input(mut c, alpha_group, .alpha, 255, 10, false)
	refs.hex_input_container = patch_node(text_input_container(mut c), fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			flex_grow:   0
			padding:     ui.UiRect{
				left: ui.px(4)
			}
			grid_column: ui.grid_placement_span(2)
		}
	}).insert(ecs.ChildOf{alpha_group}).id()
	refs.hex_input = text_input(mut c, max_characters: 9)
		.insert(text.TextLayout{
			justify:   .center
			linebreak: .no_wrap
		})
		.insert(InheritableFont{
			font:      fonts_mono
			font_size: text.FontSize.px(20) // Bevy's default `FontSize`
			weight:    text.font_weight_normal
		})
		.insert(text.LineHeight.px(24)) // TODO: Make const for this
		.insert(ecs.ChildOf{refs.hex_input_container})
		.observe(ecs.observer(HexInputOnEnterKey{}))
		.observe(ecs.observer(HexInputOnFocusLoss{}))
		.id()
	refs.swatch = patch_node(color_swatch(mut c, opaque_color_percentage: 50), fn (n ui.Node) ui.Node {
		return ui.Node{
			...n
			flex_grow:  0
			align_self: .stretch
		}
	}).insert(ecs.ChildOf{alpha_group}).id()
	// Recent colors
	refs.recent = color_swatch_grid(mut c,
		size:                    math.UVec2{recent_colors_columns, recent_colors_rows}
		opaque_color_percentage: 50
	)
		.insert(ecs.ChildOf{pid})
		.observe(ecs.observer(RecentColorSelected{}))
		.id()
	return popup.insert(refs)
}

// Mode selector observers (Bevy's inline `on(...)` closures).

struct ColorInputModeWheel {
mut:
	ev       ecs.On[ui_widgets.Activate]
	settings ecs.ResMut[ColorInputSettings]
}

fn (mut o ColorInputModeWheel) run() ! {
	o.settings.get_mut().mode = .wheel
}

struct ColorInputModeRgb {
mut:
	ev       ecs.On[ui_widgets.Activate]
	settings ecs.ResMut[ColorInputSettings]
}

fn (mut o ColorInputModeRgb) run() ! {
	o.settings.get_mut().mode = .rg_plane
}

struct ColorInputModeHsl {
mut:
	ev       ecs.On[ui_widgets.Activate]
	settings ecs.ResMut[ColorInputSettings]
}

fn (mut o ColorInputModeHsl) run() ! {
	o.settings.get_mut().mode = .hs_plane
}

struct ColorInputStateItem {
	entity ecs.Entity
mut:
	state ecs.Mut[ColorInputState]
}

// color_input_root finds the colour input (the entity with a
// `ColorInputState`) in the ancestors of `from` (Bevy's
// `color_input_state`).
fn color_input_root(mut q_parent ecs.Query[FeathersParentItem], mut q_state ecs.Query[ColorInputStateItem], from ecs.Entity) ?ecs.Entity {
	for e in feathers_ancestors(mut q_parent, from) {
		if q_state.contains(e) {
			return e
		}
	}
	return none
}

fn trigger_color_change(mut commands ecs.Commands, root ecs.Entity, value color.Color, is_final bool) {
	commands.trigger(ui_widgets.ValueChange[color.Color]{
		entity:   root
		value:    value
		is_final: is_final
	})
}

// ColorInputWheelValueChange applies a colour wheel change (Bevy's
// `color_wheel_value_change`).
struct ColorInputWheelValueChange {
mut:
	ev       ecs.On[ui_widgets.ValueChange[ColorWheelValue]]
	q_parent ecs.Query[FeathersParentItem]
	q_state  ecs.Query[ColorInputStateItem]
	commands ecs.Commands
}

fn (mut o ColorInputWheelValueChange) run() ! {
	change := o.ev.event()
	root := color_input_root(mut o.q_parent, mut o.q_state, change.entity) or { return }
	mut it := o.q_state.get_mut(root) or { return }
	mut state := it.state.get_mut()
	alpha := state.hsl.alpha
	state.hsl = change.value.to_hsla().with_alpha(alpha)
	trigger_color_change(mut o.commands, root, color.Color(state.hsl), change.is_final)
}

// RgColorPlaneValueChange applies an R/G plane change (Bevy's
// `rg_color_plane_value_change`).
struct RgColorPlaneValueChange {
mut:
	ev       ecs.On[ui_widgets.ValueChange[math.Vec2T[f32]]]
	q_parent ecs.Query[FeathersParentItem]
	q_state  ecs.Query[ColorInputStateItem]
	commands ecs.Commands
}

fn (mut o RgColorPlaneValueChange) run() ! {
	change := o.ev.event()
	root := color_input_root(mut o.q_parent, mut o.q_state, change.entity) or { return }
	mut it := o.q_state.get_mut(root) or { return }
	mut state := it.state.get_mut()
	state.rgb.red = change.value.x
	state.rgb.green = change.value.y
	trigger_color_change(mut o.commands, root, color.Color(state.rgb), change.is_final)
}

// HsColorPlaneValueChange applies an H/S plane change (Bevy's
// `hs_color_plane_value_change`).
struct HsColorPlaneValueChange {
mut:
	ev       ecs.On[ui_widgets.ValueChange[math.Vec2T[f32]]]
	q_parent ecs.Query[FeathersParentItem]
	q_state  ecs.Query[ColorInputStateItem]
	commands ecs.Commands
}

fn (mut o HsColorPlaneValueChange) run() ! {
	change := o.ev.event()
	root := color_input_root(mut o.q_parent, mut o.q_state, change.entity) or { return }
	mut it := o.q_state.get_mut(root) or { return }
	mut state := it.state.get_mut()
	state.hsl.hue = change.value.x * 360.0
	state.hsl.saturation = change.value.y
	trigger_color_change(mut o.commands, root, color.Color(state.hsl), change.is_final)
}

struct ColorSliderChannelItem {
	slider &ColorSlider
}

// ColorSliderValueChange applies a channel slider change (Bevy's
// `color_slider_value_change`).
struct ColorSliderValueChange {
mut:
	ev       ecs.On[ui_widgets.ValueChange[f32]]
	q_slider ecs.Query[ColorSliderChannelItem]
	q_parent ecs.Query[FeathersParentItem]
	q_state  ecs.Query[ColorInputStateItem]
	commands ecs.Commands
}

fn (mut o ColorSliderValueChange) run() ! {
	change := o.ev.event()
	sl := o.q_slider.get(change.entity) or { return }
	channel := sl.slider.channel
	root := color_input_root(mut o.q_parent, mut o.q_state, change.entity) or { return }
	mut it := o.q_state.get_mut(root) or { return }
	mut state := it.state.get_mut()
	value := state.set_channel(channel, change.value)
	trigger_color_change(mut o.commands, root, value, change.is_final)
}

struct NumberInputChannelItem {
	channel &NumberInputChannel
}

// NumberInputValueChange applies a channel number input change (Bevy's
// `number_input_value_change`).
struct NumberInputValueChange {
mut:
	ev       ecs.On[ui_widgets.ValueChange[f32]]
	q_input  ecs.Query[NumberInputChannelItem]
	q_parent ecs.Query[FeathersParentItem]
	q_state  ecs.Query[ColorInputStateItem]
	commands ecs.Commands
}

fn (mut o NumberInputValueChange) run() ! {
	change := o.ev.event()
	ch := o.q_input.get(change.entity) or { return }
	channel := ch.channel.channel
	root := color_input_root(mut o.q_parent, mut o.q_state, change.entity) or { return }
	mut it := o.q_state.get_mut(root) or { return }
	mut state := it.state.get_mut()
	value := state.set_channel(channel, change.value / display_scale(channel))
	trigger_color_change(mut o.commands, root, value, change.is_final)
}

struct HexEditableTextItem {
	editable_text &text.EditableText
}

// HexInputOnEnterKey applies the hex input on Enter (Bevy's
// `hex_input_on_enter_key`).
struct HexInputOnEnterKey {
mut:
	ev           ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q_text_input ecs.Query[HexEditableTextItem]
	q_parent     ecs.Query[FeathersParentItem]
	q_state      ecs.Query[ColorInputStateItem]
	commands     ecs.Commands
}

fn (mut o HexInputOnEnterKey) run() ! {
	code := key_code_of(o.ev.event().input)
	if code != .enter {
		return
	}
	target := o.ev.entity()
	et := o.q_text_input.get(target) or { return }
	root := color_input_root(mut o.q_parent, mut o.q_state, target) or { return }
	mut it := o.q_state.get_mut(root) or { return }
	hex_input_value_change(root, mut it.state, et.editable_text.value(), mut o.commands)
}

// HexInputOnFocusLoss applies the hex input when it loses the focus (Bevy's
// `hex_input_on_focus_loss`).
struct HexInputOnFocusLoss {
mut:
	ev           ecs.On[input_focus.FocusLost]
	q_text_input ecs.Query[HexEditableTextItem]
	q_parent     ecs.Query[FeathersParentItem]
	q_state      ecs.Query[ColorInputStateItem]
	commands     ecs.Commands
}

fn (mut o HexInputOnFocusLoss) run() ! {
	target := o.ev.entity()
	et := o.q_text_input.get(target) or { return }
	root := color_input_root(mut o.q_parent, mut o.q_state, target) or { return }
	mut it := o.q_state.get_mut(root) or { return }
	hex_input_value_change(root, mut it.state, et.editable_text.value(), mut o.commands)
}

// hex_input_value_change parses the hex input and emits the colour when it
// differs (Bevy's `hex_input_value_change`).
fn hex_input_value_change(root ecs.Entity, mut state ecs.Mut[ColorInputState], value string, mut commands ecs.Commands) {
	new_rgb_color := color.srgba_hex(value) or {
		// TODO (Bevy's): We currently have no way to report errors, so
		// silently fail for now.
		return
	}
	if state.get().rgb != new_rgb_color {
		state.get_mut().rgb = new_rgb_color
		trigger_color_change(mut commands, root, color.Color(new_rgb_color), true)
	}
}

struct ColorInputValueChangedItem {
	value    &ColorInputValue
	refs     &ButtonEntityRefs
	children &ecs.Children
	changed  ecs.Changed[ColorInputValue]
mut:
	state ecs.Mut[ColorInputState]
}

struct PopupRefsItem {
	refs  &PopupEntityRefs
	popup ecs.With[FeathersMenuPopup]
}

struct ColorWheelValueMut {
mut:
	value ecs.Mut[ColorWheelValue]
}

struct ColorPlaneValueMut {
mut:
	value ecs.Mut[ColorPlaneValue]
}

struct EditableTextMut {
mut:
	editable_text ecs.Mut[text.EditableText]
}

// ColorInputValueChange syncs the button swatch and the popup's controls
// with a changed `ColorInputValue` (Bevy's `color_input_value_change`).
struct ColorInputValueChange {
	settings ecs.Res[ColorInputSettings]
mut:
	q_input         ecs.Query[ColorInputValueChangedItem]
	q_popup         ecs.Query[PopupRefsItem]
	q_color_wheel   ecs.Query[ColorWheelValueMut]
	q_color_plane   ecs.Query[ColorPlaneValueMut]
	q_editable_text ecs.Query[EditableTextMut]
	commands        ecs.Commands
}

fn (mut s ColorInputValueChange) run() ! {
	for mut it in s.q_input.iter_mut() {
		value := it.value.color
		s.commands.entity(it.refs.swatch).insert(ColorSwatchValue{value})
		// Update either the RGB or HSL value depending on what mode we are in.
		mut state := it.state.get_mut()
		if state.source == .rgb {
			state.rgb = value.to_srgba()
		} else {
			state.hsl = value.to_hsla()
		}
		for child in it.children.entities {
			p := s.q_popup.get(child) or { continue }
			update_controls(mut s.q_color_wheel, mut s.q_color_plane, mut s.q_editable_text, mut
				s.commands, p.refs, state)
			color_swatch_grid_update(mut s.commands, p.refs.recent, s.settings.get().recent_colors,
				value)
			break
		}
	}
}

struct ColorInputStateOnly {
	_ ecs.With[ColorInputState]
}

// RecentColorSelected re-emits a recent colour selection from the colour
// input itself, so that it's indistinguishable from any other edit (Bevy's
// `recent_color_selected`).
struct RecentColorSelected {
mut:
	ev       ecs.On[ui_widgets.ValueChange[color.Color]]
	q_parent ecs.Query[FeathersParentItem]
	q_state  ecs.Query[ColorInputStateOnly]
	commands ecs.Commands
}

fn (mut o RecentColorSelected) run() ! {
	change := o.ev.event()
	for e in feathers_ancestors(mut o.q_parent, change.entity) {
		if o.q_state.contains(e) {
			trigger_color_change(mut o.commands, e, change.value, true)
			return
		}
	}
}

struct PopupRefsEntityItem {
	entity ecs.Entity
	refs   &PopupEntityRefs
}

struct ButtonVariantMut {
mut:
	variant ecs.Mut[ButtonVariant]
}

struct NodeMut {
mut:
	node ecs.Mut[ui.Node]
}

// UpdateModeSelector shows the selected mode's buttons and panes and, when
// the mode changed, switches the colour source and moves the focus (Bevy's
// `update_mode_selector`).
struct UpdateModeSelector {
	settings ecs.Res[ColorInputSettings]
mut:
	q_refs          ecs.Query[PopupRefsEntityItem]
	q_parent        ecs.Query[FeathersParentItem]
	q_state         ecs.Query[ColorInputStateItem]
	q_button        ecs.Query[ButtonVariantMut]
	q_node          ecs.Query[NodeMut]
	q_color_wheel   ecs.Query[ColorWheelValueMut]
	q_color_plane   ecs.Query[ColorPlaneValueMut]
	q_editable_text ecs.Query[EditableTextMut]
	focus           ecs.ResMut[input_focus.InputFocus]
	commands        ecs.Commands
}

fn settings_mode(s &ColorInputSettings) ColorInputMode {
	return s.mode
}

fn (mut s UpdateModeSelector) run() ! {
	mode := settings_mode(s.settings.get())
	settings_changed := s.settings.is_changed()
	for it in s.q_refs.iter() {
		refs := *it.refs
		set_mode_selector(&refs, mut s.q_button, mode)
		set_pane_visible(&refs, mut s.q_node, mode, mut s.commands)
		if !settings_changed {
			continue
		}
		root := color_input_root(mut s.q_parent, mut s.q_state, it.entity) or { continue }
		mut st := s.q_state.get_mut(root) or { continue }
		mut state := st.state.get_mut()
		// Make sure that the right color model is designated as the source.
		// Also, ensure that focus moves to a widget that is not about to be
		// hidden, as this will auto-close the popup.
		match mode {
			.wheel {
				state.change_source(.hsl)
				s.focus.get_mut().set(refs.mode_wheel, .auto)
			}
			.rg_plane {
				state.change_source(.rgb)
				s.focus.get_mut().set(refs.mode_rgb, .auto)
			}
			.hs_plane {
				state.change_source(.hsl)
				s.focus.get_mut().set(refs.mode_hsl, .auto)
			}
		}
		update_controls(mut s.q_color_wheel, mut s.q_color_plane, mut s.q_editable_text, mut
			s.commands, &refs, state)
	}
}

// set_mode_selector highlights the selected mode's button (Bevy's
// `set_mode_selector`).
fn set_mode_selector(refs &PopupEntityRefs, mut q_button ecs.Query[ButtonVariantMut], mode ColorInputMode) {
	if mut b := q_button.get_mut(refs.mode_wheel) {
		b.variant.set_if_neq(ButtonVariant.selected(mode == .wheel))
	}
	if mut b := q_button.get_mut(refs.mode_rgb) {
		b.variant.set_if_neq(ButtonVariant.selected(mode == .rg_plane))
	}
	if mut b := q_button.get_mut(refs.mode_hsl) {
		b.variant.set_if_neq(ButtonVariant.selected(mode == .hs_plane))
	}
}

fn display_if(cond bool, display ui.Display) ui.Display {
	return if cond { display } else { ui.Display.none }
}

// set_pane_visible shows the panes of the selected mode (Bevy's
// `set_pane_visible`).
fn set_pane_visible(refs &PopupEntityRefs, mut q_node ecs.Query[NodeMut], mode ColorInputMode, mut commands ecs.Commands) {
	set_node_visible(mut q_node, refs.wheel, display_if(mode == .wheel, .flex), mut commands)
	set_node_visible(mut q_node, refs.rg_plane, display_if(mode == .rg_plane, .flex), mut
		commands)
	set_node_visible(mut q_node, refs.rgb_group, display_if(mode == .rg_plane, .grid), mut
		commands)
	set_node_visible(mut q_node, refs.hex_input_container, display_if(mode == .rg_plane, .flex), mut
		commands)
	// The swatch fills the row the hex input vacates.
	if mut sn := q_node.get_mut(refs.swatch) {
		span := if mode == .rg_plane { ui.GridPlacement{} } else { ui.grid_placement_span(3) }
		if sn.node.get().grid_column != span {
			sn.node.get_mut().grid_column = span
		}
	}
	set_node_visible(mut q_node, refs.hs_plane, display_if(mode == .hs_plane, .flex), mut
		commands)
	// HSL sliders are shared by the H/S plane and the wheel.
	set_node_visible(mut q_node, refs.hsl_group, display_if(mode == .wheel || mode == .hs_plane,
		.grid), mut commands)
}

fn node_display(n &ui.Node) ui.Display {
	return n.display
}

// set_node_visible sets a node's display, and its visibility to prevent tab
// navigation into hidden panes (Bevy's `set_node_visible`).
fn set_node_visible(mut q_node ecs.Query[NodeMut], id ecs.Entity, display ui.Display, mut commands ecs.Commands) {
	mut n := q_node.get_mut(id) or { return }
	current := node_display(n.node.get())
	if current == display {
		return
	}
	n.node.get_mut().display = display
	// Also set visibility to prevent tab navigation
	commands.entity(id).insert(if display == .none {
		camera.Visibility.hidden
	} else {
		camera.Visibility.inherited
	})
}

struct PopupParentItem {
	child_of &ecs.ChildOf
	_        ecs.With[PopupEntityRefs]
}

struct ColorInputValueItem {
	value &ColorInputValue
}

// ColorInputPopupDespawn records the edited colour in the recent colours
// palette when the popup closes (Bevy's `popup_despawn`).
//
// The popup is despawned by every path which closes it, including ESC, so
// this is also the commit point for a cancelled edit. That's deliberate: the
// picker has no commit button, and the recent colours list is a convenience
// rather than part of the edited document.
struct ColorInputPopupDespawn {
mut:
	ev            ecs.On[ecs.Despawn[PopupEntityRefs]]
	q_popup       ecs.Query[PopupParentItem]
	q_color_input ecs.Query[ColorInputValueItem]
	settings      ecs.ResMut[ColorInputSettings]
}

fn (mut o ColorInputPopupDespawn) run() ! {
	parent := o.q_popup.get(o.ev.entity()) or { return }
	// The color input is gone too if the whole widget is being torn down.
	ci := o.q_color_input.get(parent.child_of.parent) or { return }
	o.settings.get_mut().add_recent_color(ci.value.color)
}

struct PopupReadyItem {
	refs     &PopupEntityRefs
	child_of &ecs.ChildOf
}

struct ColorInputValueStateItem {
	value &ColorInputValue
mut:
	state ecs.Mut[ColorInputState]
}

// ColorInputPopupReady initialises the popup's controls from the colour
// input once the lazy menu attached it (Bevy's `popup_ready`, run on the
// scene's `Ready`).
struct ColorInputPopupReady {
	settings ecs.Res[ColorInputSettings]
mut:
	ev              ecs.On[ecs.Insert[ecs.ChildOf]]
	q_popup         ecs.Query[PopupReadyItem]
	q_color_input   ecs.Query[ColorInputValueStateItem]
	q_editable_text ecs.Query[EditableTextMut]
	q_color_plane   ecs.Query[ColorPlaneValueMut]
	q_color_wheel   ecs.Query[ColorWheelValueMut]
	commands        ecs.Commands
}

fn (mut o ColorInputPopupReady) run() ! {
	p := o.q_popup.get(o.ev.entity()) or { return }
	mut ci := o.q_color_input.get_mut(p.child_of.parent) or {
		feathers_log.warn('Could not locate popup parent')
		return
	}
	value := ci.value.color
	settings := o.settings.get()
	mut state := ci.state.get_mut()
	match settings_mode(settings) {
		.wheel, .hs_plane {
			state.source = .hsl
			state.hsl = value.to_hsla()
		}
		.rg_plane {
			state.source = .rgb
			state.rgb = value.to_srgba()
		}
	}
	update_controls(mut o.q_color_wheel, mut o.q_color_plane, mut o.q_editable_text, mut
		o.commands, p.refs, state)
	color_swatch_grid_update(mut o.commands, p.refs.recent, settings.recent_colors, value)
}

// scaled_number_input_value rounds to the nearest tenth, so that the string
// of digits won't be too long to display in the limited space.
fn scaled_number_input_value(channel ColorChannel, native f32) NumberInputValue {
	return NumberInputValue.f32(ops.round(native * display_scale(channel) * 10.0) / 10.0)
}

// update_controls sets every control of the popup from the state (Bevy's
// `update_controls`).
fn update_controls(mut q_color_wheel ecs.Query[ColorWheelValueMut], mut q_color_plane ecs.Query[ColorPlaneValueMut], mut q_editable_text ecs.Query[EditableTextMut], mut commands ecs.Commands, refs &PopupEntityRefs, state &ColorInputState) {
	col := state.to_color()
	if mut w := q_color_wheel.get_mut(refs.wheel) {
		w.value.set_if_neq(ColorWheelValue.from_hsla(state.hsl))
	}
	if mut p := q_color_plane.get_mut(refs.rg_plane) {
		p.value.set_if_neq(ColorPlaneValue{math.vec3(state.rgb.red, state.rgb.green, state.rgb.blue)})
	}
	if mut p := q_color_plane.get_mut(refs.hs_plane) {
		p.value.set_if_neq(ColorPlaneValue{math.vec3(state.hsl.hue / 360.0, state.hsl.saturation,
			0.5)})
	}
	sliders := [
		SliderSync{refs.r_slider, state.rgb.red},
		SliderSync{refs.g_slider, state.rgb.green},
		SliderSync{refs.b_slider, state.rgb.blue},
		SliderSync{refs.a_slider, state.to_alpha()},
		SliderSync{refs.h_slider, state.hsl.hue},
		SliderSync{refs.s_slider, state.hsl.saturation},
		SliderSync{refs.l_slider, state.hsl.lightness},
	]
	for sl in sliders {
		commands.entity(sl.entity)
			.insert(ui_widgets.SliderValue{sl.value})
			.insert(SliderBaseColor{col})
	}
	commands.entity(refs.r_input).insert(scaled_number_input_value(.red, state.rgb.red))
	commands.entity(refs.g_input).insert(scaled_number_input_value(.green, state.rgb.green))
	commands.entity(refs.b_input).insert(scaled_number_input_value(.blue, state.rgb.blue))
	commands.entity(refs.h_input).insert(scaled_number_input_value(.hsl_hue, state.hsl.hue))
	commands.entity(refs.s_input).insert(scaled_number_input_value(.hsl_saturation, state.hsl.saturation))
	commands.entity(refs.l_input).insert(scaled_number_input_value(.hsl_lightness, state.hsl.lightness))
	commands.entity(refs.a_input).insert(scaled_number_input_value(.alpha, state.to_alpha()))
	// Update the color swatch
	commands.entity(refs.swatch).insert(ColorSwatchValue{col})
	// Update the hex input
	if mut et := q_editable_text.get_mut(refs.hex_input) {
		replace_editable_digits(mut et.editable_text, state.rgb.to_hex())
	}
}

struct SliderSync {
	entity ecs.Entity
	value  f32
}

// display_scale is the scale between a number input's display units and the
// channel's native range (Bevy's `display_scale`). RGBA number inputs go from
// 0 to 255 inclusive: the multiplier is arbitrary since the representation
// is f32, but CSS users are familiar with 8-bit colours.
fn display_scale(channel ColorChannel) f32 {
	return match channel {
		.red, .green, .blue, .alpha { 255.0 }
		.hsl_saturation, .hsl_lightness { 100.0 }
		.hsl_hue { 1.0 }
		else { panic('Unsupported color plane type') }
	}
}

// ColorInputPlugin adds the colour input settings and the systems that sync
// the popup and swatch (Bevy's `ColorInputPlugin`).
pub struct ColorInputPlugin {}

// build adds `ColorInputSettings` and the `PostUpdate` systems.
pub fn (p ColorInputPlugin) build(mut a app.App) {
	a.init_resource[ColorInputSettings]()
	a.add_systems(app.post_update, ecs.chain([
		ecs.system(UpdateModeSelector{}),
		ecs.system(ColorInputValueChange{}),
	]))
}

// ColorInputSelfUpdate updates the colour input value in response to a
// `ValueChange[color.Color]` (Bevy's `color_input_self_update` observer):
// add it to a colour input with `.observe(ecs.observer(ColorInputSelfUpdate{}))`.
pub struct ColorInputSelfUpdate {
mut:
	ev       ecs.On[ui_widgets.ValueChange[color.Color]]
	commands ecs.Commands
}

fn (mut o ColorInputSelfUpdate) run() ! {
	change := o.ev.event()
	o.commands.entity(change.entity).insert(ColorInputValue{change.value})
}
