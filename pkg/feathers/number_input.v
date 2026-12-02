module feathers

import math as fmath
import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers number input, ported from Bevy 0.20
// `bevy_feathers/src/controls/number_input.rs` (values, limits and units are
// in number_input_value.v).
//
// Differences from Bevy: `number_input_init` (an `On<Add<EditableText>>`
// observer, which in Bevy runs once the BSN scene has spawned) is the
// `NumberInputInit` system on `Added[DragState]` in `PostUpdate` before text
// edits apply, because Volery's constructors insert the scene's components
// and the caller's overrides through commands one after another, and the
// text input's `EditableText` is added before its `ChildOf`. Callers
// override the root's `Node` with `patch_node` (Bevy's `Node { … }` patch).

// number_input_drag_threshold_distance distinguishes a click from a drag.
const number_input_drag_threshold_distance = f32(0.5)

const number_input_base_drag_speed = 0.01

// FeathersNumberInput marks a Feathers number input (Bevy's
// `FeathersNumberInput`): a text input for numbers, with two-way
// synchronisation.
//
// * It emits `ui_widgets.ValueChange[T]` as the user types or drags, with
//   `T` `f32`, `f64`, `i32` or `i64` after the `NumberInputValue` format.
// * It listens for the insertion of `NumberInputValue` and replaces the text
//   with the value.
//
// The source of truth is usually the app's own data: on `ValueChange`,
// update it, and when it changes, insert a `NumberInputValue` (only when the
// value actually differs). `is_final` is false while dragging; still update
// the widget then, so that the user sees the value. `SoftLimit`,
// `HardLimit`, `NumberInputPrecision`, `NumberInputStep`, `NumberInputWrap`
// and `NumberInputUnits` customise the behaviour.
pub struct FeathersNumberInput {}

// required adds `NumberInputValue`.
pub fn (n FeathersNumberInput) required() []ecs.Required {
	return [ecs.require(NumberInputValue{})]
}

// NumberInputProps are the props of `number_input` (Bevy's
// `FeathersNumberInputProps`).
@[params]
pub struct NumberInputProps {
pub:
	// sigil_color colours the strip along the left edge, to tell axes apart
	// (the default, `text_input_label_bg`, shows no sigil).
	sigil_color tokens.ThemeToken = tokens.text_input_label_bg
	// label_text is a caption on the left, next to the sigil, usually "X",
	// "Y" or "Z".
	label_text ?string
}

// NumberInputDecrement marks the decrement (left-end) chevron (Bevy's
// `NumberInputDecrement`).
struct NumberInputDecrement {}

// NumberInputIncrement marks the increment (right-end) chevron (Bevy's
// `NumberInputIncrement`).
struct NumberInputIncrement {}

// EditMode is the state of a number input between scrubbing and editing
// (Bevy's `EditMode`).
enum EditMode {
	idle      // neither scrubbing nor editing (unfocused)
	scrubbing // dragging the value
	editing   // typing the value
}

// DragState is the scrubbing state, on the text input entity (Bevy's
// `DragState`). A press starts scrubbing; a release that moved less than the
// threshold switches to editing; losing the focus or Enter ends editing.
struct DragState {
pub mut:
	mode EditMode
	// drag_speed converts pixels dragged to value units.
	drag_speed f64
	// value_offset is the dragged offset, scaled by the modifier keys.
	value_offset f64
	// max_distance is the largest drag distance, telling a click from a drag.
	max_distance f32
	// base_value is the value when the drag started.
	base_value NumberInputValue
}

// number_input spawns a number input (Bevy's `FeathersNumberInput` scene):
// a text input container holding an optional label and the text input,
// which holds the invisible scrubber and the two chevrons.
pub fn number_input(mut c ecs.Commands, props NumberInputProps) ecs.EntityCommands {
	has_label := props.label_text != none
	root := patch_node(text_input_container(mut c), fn [has_label] (n ui.Node) ui.Node {
		return ui.Node{
			...n
			column_gap: ui.px(0)
			border:     ui.UiRect{
				...n.border
				left: ui.px(if has_label { 4 } else { 0 })
			}
			padding:    ui.UiRect{
				...n.padding
				left:  ui.px(0)
				right: ui.px(0)
			}
		}
	})
		.insert(ThemeBorderColor{props.sigil_color})
		.insert(FeathersNumberInput{})
		.observe(ecs.observer(NumberInputOnInsertValue{}))
		.observe(ecs.observer(NumberInputOnInsertDisabled{}))
		.observe(ecs.observer(NumberInputOnRemoveDisabled{}))
	root_id := root.id()
	// Label section
	if label_text := props.label_text {
		label_id := c.spawn(ui.Node{
			display:         .flex
			align_items:     .center
			align_self:      .stretch
			justify_content: .center
			padding:         ui.ui_rect_axes(ui.px(6), ui.px(0))
		})
			.insert(ThemeBackgroundColor{tokens.text_input_label_bg})
			.insert(ecs.ChildOf{root_id})
			.id()
		lt := c.spawn(ui.Text{label_text})
			.insert(app.PropagateOver[text.TextFont]{})
			.insert(ThemeTextColor{tokens.text_input_text})
			.insert(ecs.ChildOf{label_id})
		insert_text_font(lt, fonts_regular, size_compact_font, text.font_weight_normal)
	}
	// The editable text entity
	text_id := text_input(mut c, max_characters: 30) // 20 digits + units
		.insert(DragState{})
		.insert(ui.Node{
			flex_grow:     1
			align_items:   .center
			align_self:    .stretch
			border_radius: if has_label {
				RoundedCorners.right.to_border_radius(4)
			} else {
				RoundedCorners.all.to_border_radius(4)
			}
		})
		.insert(picking.Hovered{})
		.insert(text.LineHeight.px(24)) // TODO: Make const for this
		.insert(text.TextLayout{
			justify:   .center
			linebreak: .no_wrap
		})
		.insert(ThemeTextColor{tokens.text_input_text})
		.insert(
		// Use a gradient to draw the moving bar, this lets us round corners
		ui.BackgroundGradient{[
			ui.Gradient(ui.LinearGradient{
				angle: f32(fmath.pi * 0.5)
				stops: [
					ui.color_stop(color.color_none, ui.percent(0)),
					ui.color_stop(color.color_none, ui.percent(50)),
					ui.color_stop(color.color_none, ui.percent(50)),
					ui.color_stop(color.color_none, ui.percent(100)),
				]
			}),
		]})
		.insert(pointer_cursor(.col_resize))
		.insert(ecs.ChildOf{root_id})
		.observe(ecs.observer(NumberInputOnEnterKey{}))
		.observe(ecs.observer(NumberInputOnFocusGained{}))
		.observe(ecs.observer(NumberInputOnFocusLost{}))
		.observe(ecs.observer(NumberInputHovered{}))
		.observe(ecs.observer(UpdateChevronVisibility{}))
		.id()
	// Invisible child on top of input field which intercepts drag events
	// (conditionally) and handles scrubbing gestures.
	c.spawn(ui.Node{
		position_type: .absolute
		left:          ui.px(0)
		top:           ui.px(0)
		bottom:        ui.px(0)
		right:         ui.px(0)
	})
		.insert(ecs.ChildOf{text_id})
		.observe(ecs.observer(ScrubberOnPress{}))
		.observe(ecs.observer(ScrubberOnRelease{}))
		.observe(ecs.observer(ScrubberOnDragStart{}))
		.observe(ecs.observer(ScrubberOnDrag{}))
		.observe(ecs.observer(ScrubberOnDragEnd{}))
		.observe(ecs.observer(ScrubberOnDragCancel{}))
	// The decrement chevron of a number input
	dec := c.spawn(ui.Node{
		position_type: .absolute
		display:       .none
		left:          ui.px(4)
	})
		.insert(NumberInputDecrement{})
		.insert(ecs.ChildOf{text_id})
		.id()
	icon(mut c, icons_chevron_down).insert(ui.UiTransform{
		rotation: f32(fmath.pi / 2)
	}).insert(ecs.ChildOf{dec})
	// The increment chevron of a number input
	inc := c.spawn(ui.Node{
		position_type: .absolute
		display:       .none
		right:         ui.px(4)
	})
		.insert(NumberInputIncrement{})
		.insert(ecs.ChildOf{text_id})
		.id()
	icon(mut c, icons_chevron_right).insert(ecs.ChildOf{inc})
	return root
}

// drag_mode reads a drag state's mode into a typed local (pinned compiler
// bug: inline enum compares through pointers miscompile).
fn drag_mode(d &DragState) EditMode {
	return d.mode
}

// wrap_mode reads an optional `NumberInputWrap`.
fn wrap_mode(w ?&NumberInputWrap) NumberInputWrap {
	x := w or { return .no_wrap }
	return *x
}

// is_input_focused reports whether `e` has the input focus (Bevy's
// `input_focus.get() == Some(e)`).
fn is_input_focused(r ecs.Res[input_focus.InputFocus], e ecs.Entity) bool {
	f := r.opt() or { return false }
	cur := f.get() or { return false }
	return cur == e
}

fn number_input_shift_pressed(keys ecs.Res[input.ButtonInput[input.Key]]) bool {
	b := keys.opt() or { return false }
	return b.pressed(input.Key.named(.shift))
}

// replace_editable_digits replaces the text with `digits` when it differs.
fn replace_editable_digits(mut et ecs.Mut[text.EditableText], digits string) {
	cur := et.get()
	if cur.value() != digits {
		mut t := et.get_mut()
		t.queue_edit(text.TextEdit.new(.select_all, false))
		t.queue_edit(text.TextEdit.insert(digits))
	}
}

// find_text_input returns the first descendant of `root` in `q_text_input`.
fn find_text_input[Q](mut q_children ecs.Query[FeathersChildrenItem], mut q_text_input ecs.Query[Q], root ecs.Entity) ?ecs.Entity {
	for e in feathers_descendants(mut q_children, root) {
		if q_text_input.contains(e) {
			return e
		}
	}
	return none
}

struct NumberInputValueItem {
	value      &NumberInputValue
	soft_limit ?&SoftLimit
	hard_limit ?&HardLimit
	units      ?&NumberInputUnits
	marker     ecs.With[FeathersNumberInput]
}

struct NumberInputTextValueItem {
	drag_state &DragState
mut:
	editable_text ecs.Mut[text.EditableText]
	gradient      ecs.Mut[ui.BackgroundGradient]
}

// NumberInputOnInsertValue sets the text when `NumberInputValue` is
// inserted (Bevy's `number_input_on_insert_value`).
struct NumberInputOnInsertValue {
	units_registry ecs.Res[UnitsRegistry] @[optional]
mut:
	ev             ecs.On[ecs.Insert[NumberInputValue]]
	q_children     ecs.Query[FeathersChildrenItem]
	q_number_input ecs.Query[NumberInputValueItem]
	q_text_input   ecs.Query[NumberInputTextValueItem]
}

fn (mut o NumberInputOnInsertValue) run() ! {
	root := o.ev.entity()
	text_id := find_text_input(mut o.q_children, mut o.q_text_input, root) or { return }
	root_item := o.q_number_input.get(root) or { return }
	mut ti := o.q_text_input.get_mut(text_id) or { return }
	clamped_value := if limit := root_item.hard_limit {
		limit.range.clamp(*root_item.value)
	} else {
		*root_item.value
	}
	mode := drag_mode(ti.drag_state)
	new_digits := resolve_units(o.units_registry.opt(), root_item.units).format_units(clamped_value,
		mode == .editing)
	replace_editable_digits(mut ti.editable_text, new_digits)
	update_slider_pos(clamped_value, root_item.soft_limit, mut ti.gradient)
}

struct NumberInputDisabledItem {
	disabled      ecs.Has[ui.InteractionDisabled]
	theme_context ?&ThemeContext
	marker        ecs.With[FeathersNumberInput]
}

struct NumberInputHoverGradientItem {
	hovered &picking.Hovered
mut:
	gradient ecs.Mut[ui.BackgroundGradient]
}

// NumberInputOnInsertDisabled restyles the input when it is disabled
// (Bevy's `number_input_on_insert_disabled`).
struct NumberInputOnInsertDisabled {
	theme ecs.Res[UiTheme]
	focus ecs.Res[input_focus.InputFocus] @[optional]
mut:
	ev             ecs.On[ecs.Insert[ui.InteractionDisabled]]
	q_children     ecs.Query[FeathersChildrenItem]
	q_number_input ecs.Query[NumberInputDisabledItem]
	q_text_input   ecs.Query[NumberInputHoverGradientItem]
	commands       ecs.Commands
}

fn (mut o NumberInputOnInsertDisabled) run() ! {
	root := o.ev.entity()
	text_id := find_text_input(mut o.q_children, mut o.q_text_input, root) or { return }
	mut ti := o.q_text_input.get_mut(text_id) or { return }
	root_item := o.q_number_input.get(root) or { return }
	set_slidebar_styles(text_id, o.theme.get(), root_item.theme_context, root_item.disabled.value,
		false, ti.hovered.hovered, is_input_focused(o.focus, text_id), mut ti.gradient, mut
		o.commands)
	o.commands.entity(text_id).try_insert(text.TextReadWriteMode.read_only)
}

// NumberInputOnRemoveDisabled restyles the input when it is enabled again
// (Bevy's `number_input_on_remove_disabled`).
struct NumberInputOnRemoveDisabled {
	theme ecs.Res[UiTheme]
	focus ecs.Res[input_focus.InputFocus] @[optional]
mut:
	ev             ecs.On[ecs.Remove[ui.InteractionDisabled]]
	q_children     ecs.Query[FeathersChildrenItem]
	q_number_input ecs.Query[NumberInputDisabledItem]
	q_text_input   ecs.Query[NumberInputHoverGradientItem]
	commands       ecs.Commands
}

fn (mut o NumberInputOnRemoveDisabled) run() ! {
	root := o.ev.entity()
	text_id := find_text_input(mut o.q_children, mut o.q_text_input, root) or { return }
	mut ti := o.q_text_input.get_mut(text_id) or { return }
	root_item := o.q_number_input.get(root) or { return }
	// Bevy passes `Has<InteractionDisabled>`, still true while `Remove`
	// observers run, which leaves the input styled as disabled; it is being
	// enabled, so pass false.
	set_slidebar_styles(text_id, o.theme.get(), root_item.theme_context, false, false, ti.hovered.hovered, is_input_focused(o.focus, text_id), mut ti.gradient, mut
		o.commands)
	o.commands.entity(text_id).try_insert(text.TextReadWriteMode.editable)
}

struct NumberInputInitRootItem {
	value         &NumberInputValue
	soft_limit    ?&SoftLimit
	disabled      ecs.Has[ui.InteractionDisabled]
	theme_context ?&ThemeContext
	units         ?&NumberInputUnits
	marker        ecs.With[FeathersNumberInput]
}

struct NumberInputInitTextItem {
	entity     ecs.Entity
	hovered    &picking.Hovered
	drag_state &DragState
	parent     &ecs.ChildOf
	added      ecs.Added[DragState]
mut:
	editable_text ecs.Mut[text.EditableText]
	gradient      ecs.Mut[ui.BackgroundGradient]
}

// NumberInputInit initialises new number inputs' text and slide bar
// (Bevy's `number_input_init` observer; see the file comment).
struct NumberInputInit {
	theme          ecs.Res[UiTheme]
	units_registry ecs.Res[UnitsRegistry]          @[optional]
	focus          ecs.Res[input_focus.InputFocus] @[optional]
mut:
	q_text_input   ecs.Query[NumberInputInitTextItem]
	q_number_input ecs.Query[NumberInputInitRootItem]
	commands       ecs.Commands
}

fn (mut s NumberInputInit) run() ! {
	th := s.theme.get()
	for mut ti in s.q_text_input.iter_mut() {
		root_item := s.q_number_input.get(ti.parent.parent) or { continue }
		mode := drag_mode(ti.drag_state)
		new_digits := resolve_units(s.units_registry.opt(), root_item.units).format_units(*root_item.value,
			mode == .editing)
		replace_editable_digits(mut ti.editable_text, new_digits)
		update_slider_pos(*root_item.value, root_item.soft_limit, mut ti.gradient)
		set_slidebar_styles(ti.entity, th, root_item.theme_context, root_item.disabled.value, false,
			ti.hovered.hovered, is_input_focused(s.focus, ti.entity), mut ti.gradient, mut
			s.commands)
		if root_item.disabled.value {
			s.commands.entity(ti.entity).insert(text.TextReadWriteMode.read_only)
		}
	}
}

struct NumberInputHoverItem {
	hovered    &picking.Hovered
	drag_state &DragState
	parent     &ecs.ChildOf
mut:
	gradient ecs.Mut[ui.BackgroundGradient]
}

// NumberInputHovered restyles the slide bar when the hover state changes
// (Bevy's `number_input_hovered`).
struct NumberInputHovered {
	theme ecs.Res[UiTheme]
	focus ecs.Res[input_focus.InputFocus] @[optional]
mut:
	ev             ecs.On[ecs.Insert[picking.Hovered]]
	q_number_input ecs.Query[NumberInputDisabledItem]
	q_text_input   ecs.Query[NumberInputHoverItem]
	commands       ecs.Commands
}

fn (mut o NumberInputHovered) run() ! {
	text_id := o.ev.entity()
	mut ti := o.q_text_input.get_mut(text_id) or { return }
	root_item := o.q_number_input.get(ti.parent.parent) or { return }
	mode := drag_mode(ti.drag_state)
	set_slidebar_styles(text_id, o.theme.get(), root_item.theme_context, root_item.disabled.value,
		mode == .scrubbing, ti.hovered.hovered, is_input_focused(o.focus, text_id), mut
		ti.gradient, mut o.commands)
}

struct NumberInputSubmitRootItem {
	value      &NumberInputValue
	disabled   ecs.Has[ui.InteractionDisabled]
	hard_limit ?&HardLimit
	wrap       ?&NumberInputWrap
	units      ?&NumberInputUnits
	marker     ecs.With[FeathersNumberInput]
}

struct NumberInputEditItem {
	editable_text &text.EditableText
	parent        &ecs.ChildOf
mut:
	drag_state ecs.Mut[DragState]
}

fn key_code_of(k input.KeyboardInput) input.KeyCode {
	return k.key_code
}

// NumberInputOnEnterKey ends editing and emits the typed value on Enter
// (Bevy's `number_input_on_enter_key`).
struct NumberInputOnEnterKey {
	units_registry ecs.Res[UnitsRegistry] @[optional]
mut:
	ev             ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q_number_input ecs.Query[NumberInputSubmitRootItem]
	q_text_input   ecs.Query[NumberInputEditItem]
	commands       ecs.Commands
}

fn (mut o NumberInputOnEnterKey) run() ! {
	ev := o.ev.event()
	code := key_code_of(ev.input)
	if code != .enter {
		return
	}
	text_id := o.ev.entity()
	mut ti := o.q_text_input.get_mut(text_id) or { return }
	root := ti.parent.parent
	root_item := o.q_number_input.get(root) or { return }
	text_value := ti.editable_text.value()
	ti.drag_state.get_mut().mode = .idle // Boot us out of editing mode
	o.commands.entity(text_id)
		.insert(text.TextReadWriteMode.static) // Hide selection
		.insert(pointer_cursor(.col_resize))
	emit_value_change(text_value, root_item.value.format, resolve_units(o.units_registry.opt(),
		root_item.units), root, root_item.hard_limit, wrap_mode(root_item.wrap), mut o.commands, true)
}

// NumberInputOnFocusGained changes the cursor to an I-beam (Bevy's
// `number_input_on_focus_gained`).
struct NumberInputOnFocusGained {
mut:
	ev       ecs.On[input_focus.FocusGained]
	commands ecs.Commands
}

fn (mut o NumberInputOnFocusGained) run() ! {
	o.commands.entity(o.ev.entity()).insert(pointer_cursor(.text))
}

// NumberInputOnFocusLost emits the typed value and ends editing (Bevy's
// `number_input_on_focus_lost`).
struct NumberInputOnFocusLost {
	units_registry ecs.Res[UnitsRegistry] @[optional]
mut:
	ev             ecs.On[input_focus.FocusLost]
	q_number_input ecs.Query[NumberInputSubmitRootItem]
	q_text_input   ecs.Query[NumberInputEditItem]
	commands       ecs.Commands
}

fn (mut o NumberInputOnFocusLost) run() ! {
	editable_text_id := o.ev.entity()
	mut ti := o.q_text_input.get_mut(editable_text_id) or { return }
	root := ti.parent.parent
	root_item := o.q_number_input.get(root) or { return }
	text_value := ti.editable_text.value()
	emit_value_change(text_value, root_item.value.format, resolve_units(o.units_registry.opt(),
		root_item.units), root, root_item.hard_limit, wrap_mode(root_item.wrap), mut o.commands, true)
	ti.drag_state.get_mut().mode = .idle
	// Restore cursor and rwmode back to normal.
	o.commands.entity(editable_text_id)
		.insert(pointer_cursor(.col_resize))
		.insert(if root_item.disabled.value {
			text.TextReadWriteMode.read_only
		} else {
			text.TextReadWriteMode.static
		})
}

struct NumberInputParentItem {
	parent &ecs.ChildOf
}

struct NumberInputRootDisabledItem {
	disabled ecs.Has[ui.InteractionDisabled]
	marker   ecs.With[FeathersNumberInput]
}

struct NumberInputDragStateItem {
mut:
	drag_state ecs.Mut[DragState]
}

// ScrubberOnPress starts scrubbing, or lets the press through to the text
// input while editing (Bevy's `scrubber_on_press`).
struct ScrubberOnPress {
mut:
	ev             ecs.On[picking.PointerPress]
	q_text_input   ecs.Query[NumberInputDragStateItem]
	q_number_input ecs.Query[NumberInputRootDisabledItem]
	q_parent       ecs.Query[NumberInputParentItem]
	commands       ecs.Commands
}

fn (mut o ScrubberOnPress) run() ! {
	text_id := (o.q_parent.get(o.ev.entity()) or { return }).parent.parent
	root_id := (o.q_parent.get(text_id) or { return }).parent.parent
	root_item := o.q_number_input.get(root_id) or { return }
	mut ti := o.q_text_input.get_mut(text_id) or { return }
	mut drag_state := ti.drag_state.get_mut()
	drag_state.max_distance = 0
	mode := drag_mode(drag_state)
	if root_item.disabled.value {
		drag_state.mode = .idle
		o.commands.entity(text_id).insert(text.TextReadWriteMode.read_only)
		o.ev.propagate(false)
	} else if mode == .editing {
		// Let events propagate to text edit if editing mode.
		o.commands.entity(text_id).insert(text.TextReadWriteMode.editable)
	} else {
		drag_state.mode = .scrubbing
		o.commands.entity(text_id).insert(text.TextReadWriteMode.static)
		o.ev.propagate(false)
	}
}

struct ScrubberReleaseTextItem {
	node      &ui.ComputedNode
	target    &ui.ComputedUiRenderTargetInfo
	transform &ui.UiGlobalTransform
mut:
	editable_text ecs.Mut[text.EditableText]
	drag_state    ecs.Mut[DragState]
}

struct ScrubberReleaseRootItem {
	value   &NumberInputValue
	units   ?&NumberInputUnits
	enabled ecs.Without[ui.InteractionDisabled]
}

// ScrubberOnRelease switches to editing after a click (a release without
// dragging), placing the caret under the pointer (Bevy's
// `scrubber_on_release`).
struct ScrubberOnRelease {
	units_registry ecs.Res[UnitsRegistry] @[optional]
	ui_scale       ecs.Res[ui.UiScale]    @[optional]
mut:
	ev       ecs.On[picking.PointerRelease]
	q_text   ecs.Query[ScrubberReleaseTextItem]
	q_parent ecs.Query[NumberInputParentItem]
	q_units  ecs.Query[ScrubberReleaseRootItem]
	commands ecs.Commands
}

fn (mut o ScrubberOnRelease) run() ! {
	text_id := (o.q_parent.get(o.ev.entity()) or { return }).parent.parent
	mut ti := o.q_text.get_mut(text_id) or { return }
	root_id := (o.q_parent.get(text_id) or { return }).parent.parent
	root := o.q_units.get(root_id) or { return }
	// If we're in editing mode, let event propagate so that text input can
	// handle it.
	mode := drag_mode(ti.drag_state.get())
	if mode == .editing {
		return
	}
	o.ev.propagate(false)
	// Copy of logic from EditableText / text_input, but done on pointer up
	// instead of down.
	if ti.drag_state.get().max_distance <= number_input_drag_threshold_distance {
		ev := o.ev.event()
		pressed_button := ev.button
		if pressed_button != .primary {
			return
		}
		cur := ti.editable_text.get()
		if cur.is_composing() {
			// The IME is active; all input needs to be routed there, including
			// pointer presses.
			return
		}
		inverse := ti.transform.try_inverse() or { return }
		pos := ev.pointer.position.mul_scalar(ti.target.scale_factor / feathers_ui_scale(o.ui_scale))
		p := inverse.transform_point2(pos)
		cb := ti.node.content_box()
		off := cur.viewport.offset
		local_pos := p - cb.min + off
		ti.drag_state.get_mut().mode = .editing
		o.commands.entity(text_id)
			.insert(text.TextReadWriteMode.editable)
			.insert(pointer_cursor(.text))
		// Replace the text before editing; this let's us change the degree
		// symbol (°), which is hard to type, into `d`, which is easier.
		editable_digits := resolve_units(o.units_registry.opt(), root.units).format_units(*root.value,
			true)
		replace_editable_digits(mut ti.editable_text, editable_digits)
		mut t := ti.editable_text.get_mut()
		t.queue_edit(text.TextEdit.at_point(.move_to_point, local_pos))
	}
}

struct ScrubberDragStartRootItem {
	value         &NumberInputValue
	soft_limit    ?&SoftLimit
	precision     ?&NumberInputPrecision
	step          ?&NumberInputStep
	disabled      ecs.Has[ui.InteractionDisabled]
	theme_context ?&ThemeContext
}

struct ScrubberDragTextItem {
mut:
	gradient   ecs.Mut[ui.BackgroundGradient]
	drag_state ecs.Mut[DragState]
}

struct ScrubberNodeItem {
	node &ui.ComputedNode
}

// ScrubberOnDragStart starts scrubbing: it records the value and picks the
// drag speed (Bevy's `scrubber_on_drag_start`).
struct ScrubberOnDragStart {
	theme ecs.Res[UiTheme]
	focus ecs.Res[input_focus.InputFocus] @[optional]
mut:
	ev           ecs.On[picking.PointerDragStart]
	q_root       ecs.Query[ScrubberDragStartRootItem]
	q_text_input ecs.Query[ScrubberDragTextItem]
	q_scrubber   ecs.Query[ScrubberNodeItem]
	q_parent     ecs.Query[NumberInputParentItem]
	commands     ecs.Commands
}

fn (mut o ScrubberOnDragStart) run() ! {
	text_id := (o.q_parent.get(o.ev.entity()) or { return }).parent.parent
	root_id := (o.q_parent.get(text_id) or { return }).parent.parent
	root_item := o.q_root.get(root_id) or { return }
	mut ti := o.q_text_input.get_mut(text_id) or { return }
	if root_item.disabled.value {
		return
	}
	scrubber := o.q_scrubber.get(o.ev.entity()) or { return }
	if drag_mode(ti.drag_state.get()) != .scrubbing {
		return
	}
	slider_size := f64(fmath.max(scrubber.node.size.x * scrubber.node.inverse_scale_factor,
		f32(1)))
	o.ev.propagate(false)
	value := *root_item.value
	mut drag := ti.drag_state.get_mut()
	drag.base_value = value
	drag.max_distance = 0
	drag.value_offset = 0
	// Use various heuristics to determine drag speed based on which
	// components are present.
	drag.drag_speed = if soft := root_item.soft_limit {
		soft.range.span() / slider_size
	} else if step := root_item.step {
		step.step * number_input_base_drag_speed
	} else if value.format in [.i32, .i64] {
		// Treat integers as having a step size of 1
		number_input_base_drag_speed
	} else if prec := root_item.precision {
		// Derive from precision
		fmath.pow(10.0, -f64(prec.digits))
	} else {
		// No clues present, so we'll have to guess. Use an adaptive algorithm
		// based on present value; this determines the nearest power of 10 to
		// the current magnitude.
		m := fmath.abs(value.as_f64())
		decade := if m >= 1.0 { fmath.floor(fmath.log10(m)) } else { 0.0 }
		number_input_base_drag_speed * fmath.pow(10.0, decade)
	}
	set_slidebar_styles(text_id, o.theme.get(), root_item.theme_context, root_item.disabled.value,
		true, false, is_input_focused(o.focus, text_id), mut ti.gradient, mut o.commands)
}

struct ScrubberDragRootItem {
	soft_limit ?&SoftLimit
	hard_limit ?&HardLimit
	precision  ?&NumberInputPrecision
	disabled   ecs.Has[ui.InteractionDisabled]
	wrap       ?&NumberInputWrap
}

struct ScrubberTransformItem {
	transform &ui.UiGlobalTransform
}

// ScrubberOnDrag offsets the value by the drag (a tenth with Shift) and
// emits it (Bevy's `scrubber_on_drag`).
struct ScrubberOnDrag {
	ui_scale ecs.Res[ui.UiScale]                   @[optional]
	keys     ecs.Res[input.ButtonInput[input.Key]] @[optional]
mut:
	ev           ecs.On[picking.PointerDrag]
	q_root       ecs.Query[ScrubberDragRootItem]
	q_text_input ecs.Query[NumberInputDragStateItem]
	q_scrubber   ecs.Query[ScrubberTransformItem]
	q_parent     ecs.Query[NumberInputParentItem]
	commands     ecs.Commands
}

fn (mut o ScrubberOnDrag) run() ! {
	text_id := (o.q_parent.get(o.ev.entity()) or { return }).parent.parent
	root_id := (o.q_parent.get(text_id) or { return }).parent.parent
	root_item := o.q_root.get(root_id) or { return }
	mut ti := o.q_text_input.get_mut(text_id) or { return }
	scrubber := o.q_scrubber.get(o.ev.entity()) or { return }
	if drag_mode(ti.drag_state.get()) != .scrubbing {
		return
	}
	ev := o.ev.event()
	mut drag_state := ti.drag_state.get_mut()
	drag_state.max_distance = fmath.max(drag_state.max_distance, ev.distance.length())
	o.ev.propagate(false)
	if !root_item.disabled.value && drag_state.max_distance > number_input_drag_threshold_distance {
		drag_delta := scrubber.transform.affine.transform_vector2(ev.delta.mul_scalar(1.0 / feathers_ui_scale(o.ui_scale))).x
		mut delta := f64(drag_delta) * drag_state.drag_speed
		if number_input_shift_pressed(o.keys) {
			delta *= 0.1
		}
		drag_state.value_offset += delta
		emit_drag_value_change(mut o.commands, root_id, root_item.soft_limit, root_item.hard_limit,
			root_item.precision, wrap_mode(root_item.wrap), drag_state, false)
	}
}

struct ScrubberDragEndRootItem {
	soft_limit    ?&SoftLimit
	hard_limit    ?&HardLimit
	precision     ?&NumberInputPrecision
	disabled      ecs.Has[ui.InteractionDisabled]
	wrap          ?&NumberInputWrap
	theme_context ?&ThemeContext
}

struct ScrubberDragEndTextItem {
	hovered &picking.Hovered
mut:
	gradient   ecs.Mut[ui.BackgroundGradient]
	drag_state ecs.Mut[DragState]
}

// ScrubberOnDragEnd emits the final value (Bevy's `scrubber_on_drag_end`).
struct ScrubberOnDragEnd {
	theme ecs.Res[UiTheme]
mut:
	ev           ecs.On[picking.PointerDragEnd]
	q_root       ecs.Query[ScrubberDragEndRootItem]
	q_text_input ecs.Query[ScrubberDragEndTextItem]
	q_parent     ecs.Query[NumberInputParentItem]
	commands     ecs.Commands
}

fn (mut o ScrubberOnDragEnd) run() ! {
	text_id := (o.q_parent.get(o.ev.entity()) or { return }).parent.parent
	root_id := (o.q_parent.get(text_id) or { return }).parent.parent
	root_item := o.q_root.get(root_id) or { return }
	mut ti := o.q_text_input.get_mut(text_id) or { return }
	if drag_mode(ti.drag_state.get()) != .scrubbing {
		return
	}
	o.ev.propagate(false)
	if !root_item.disabled.value {
		emit_drag_value_change(mut o.commands, root_id, root_item.soft_limit, root_item.hard_limit,
			root_item.precision, wrap_mode(root_item.wrap), ti.drag_state.get(), true)
	}
	set_slidebar_styles(text_id, o.theme.get(), root_item.theme_context, root_item.disabled.value,
		false, ti.hovered.hovered, false, mut ti.gradient, mut o.commands)
}

struct ScrubberCancelTextItem {
	hovered       &picking.Hovered
	theme_context ?&ThemeContext
mut:
	gradient   ecs.Mut[ui.BackgroundGradient]
	drag_state ecs.Mut[DragState]
}

// ScrubberOnDragCancel ends a cancelled scrub (Bevy's
// `scrubber_on_drag_cancel`).
struct ScrubberOnDragCancel {
	theme ecs.Res[UiTheme]
	focus ecs.Res[input_focus.InputFocus] @[optional]
mut:
	ev           ecs.On[picking.PointerCancel]
	q_parent     ecs.Query[NumberInputParentItem]
	q_text_input ecs.Query[ScrubberCancelTextItem]
	commands     ecs.Commands
}

fn (mut o ScrubberOnDragCancel) run() ! {
	text_id := (o.q_parent.get(o.ev.entity()) or { return }).parent.parent
	mut ti := o.q_text_input.get_mut(text_id) or { return }
	set_slidebar_styles(text_id, o.theme.get(), ti.theme_context, false, false, ti.hovered.hovered,
		is_input_focused(o.focus, text_id), mut ti.gradient, mut o.commands)
	o.ev.propagate(false)
	ti.drag_state.get_mut().mode = .idle
}

// update_gradient_stops sets the four stops of the slide bar gradient.
fn update_gradient_stops(mut gradient ecs.Mut[ui.BackgroundGradient], f fn (mut stops []ui.ColorStop)) {
	g0 := gradient.get()
	if g0.gradients.len != 1 {
		return
	}
	first := g0.gradients[0]
	if first is ui.LinearGradient {
		mut stops := first.stops.clone()
		if stops.len != 4 {
			return
		}
		f(mut stops)
		mut g := gradient.get_mut()
		g.gradients[0] = ui.Gradient(ui.LinearGradient{
			...first
			stops: stops
		})
	}
}

// update_slider_pos moves the slide bar's edge to the value within the soft
// limit; without one the bar is hidden (Bevy's `update_slider_pos`).
fn update_slider_pos(input_value NumberInputValue, limit ?&SoftLimit, mut gradient ecs.Mut[ui.BackgroundGradient]) {
	percent_value := if l := limit {
		clamp_percent(l.range.thumb_position(input_value) * 100)
	} else {
		// If there's no soft limit, then don't show the slide bar.
		f32(0)
	}
	update_gradient_stops(mut gradient, fn [percent_value] (mut stops []ui.ColorStop) {
		stops[1].point = ui.percent(percent_value)
		stops[2].point = ui.percent(percent_value)
	})
}

// set_slidebar_styles colours the slide bar and text and sets the cursor
// (Bevy's `set_slidebar_styles`).
fn set_slidebar_styles(slidebar_id ecs.Entity, th &UiTheme, ctx ?&ThemeContext, disabled bool, pressed bool, hovered bool, focused bool, mut gradient ecs.Mut[ui.BackgroundGradient], mut commands ecs.Commands) {
	bar_color := theme_color(th, slider_bar_token(disabled, pressed, hovered), ctx)
	bg_token := if focused {
		tokens.text_input_bg
	} else {
		slider_bg_token(disabled, pressed, hovered)
	}
	bg_color := theme_color(th, bg_token, ctx)
	font_color_token := if disabled {
		tokens.text_input_text_disabled
	} else {
		tokens.text_input_text
	}
	update_gradient_stops(mut gradient, fn [bar_color, bg_color] (mut stops []ui.ColorStop) {
		stops[0].color = bar_color
		stops[1].color = bar_color
		stops[2].color = bg_color
		stops[3].color = bg_color
	})
	// Change cursor shape and text color
	commands.entity(slidebar_id)
		.try_insert(pointer_cursor(if disabled { .not_allowed } else { .col_resize }))
		.try_insert(ThemeTextColor{font_color_token})
}

// apply_hard_limit wraps or clamps a value to the hard limit, which is
// absolute.
fn apply_hard_limit(value NumberInputValue, wrap NumberInputWrap, hard_limit ?&HardLimit) NumberInputValue {
	if limit := hard_limit {
		return if wrap == .wrap { limit.range.wrap(value) } else { limit.range.clamp(value) }
	}
	if wrap == .wrap {
		feathers_log.warn_once('NumberInputWrap::Wrap specified without a HardLimit; ignoring wrap')
	}
	return value
}

// emit_drag_value_change emits the scrubbed value: the start value plus the
// offset, confined to the soft limit, rounded, then hard-limited (Bevy's
// `emit_drag_value_change`).
fn emit_drag_value_change(mut commands ecs.Commands, source ecs.Entity, soft_limit ?&SoftLimit, hard_limit ?&HardLimit, precision ?&NumberInputPrecision, wrap NumberInputWrap, drag_state &DragState, is_final bool) {
	// Relative scrub: always measured from the value at drag start.
	mut value := drag_state.base_value.offset_by(drag_state.value_offset)
	// Dragging is confined to the soft range; typing can still exceed it.
	if soft := soft_limit {
		value = soft.range.clamp(value)
	}
	if prec := precision {
		value = prec.round(value)
	}
	// Hard limit is absolute and always applied last.
	trigger_value_change(mut commands, apply_hard_limit(value, wrap, hard_limit), source,
		is_final)
}

// emit_value_change parses typed text and emits the hard-limited value
// (Bevy's `emit_value_change`).
fn emit_value_change(text_value string, format NumberFormat, units UnitsFormat, source ecs.Entity, hard_limit ?&HardLimit, wrap NumberInputWrap, mut commands ecs.Commands, is_final bool) {
	trimmed := text_value.trim_space()
	if trimmed == '' {
		return
	}
	new_value := units.parse_units(trimmed, format) or {
		// TODO: should handle errors better than this
		feathers_log.warn('number input parsing failed, invalid format')
		return
	}
	trigger_value_change(mut commands, apply_hard_limit(new_value, wrap, hard_limit),
		source, is_final)
}

// trigger_value_change triggers a `ValueChange` of the value's type (Bevy's
// `trigger_value_change`).
fn trigger_value_change(mut commands ecs.Commands, value NumberInputValue, source ecs.Entity, is_final bool) {
	match value.format {
		.f32 {
			commands.trigger(ui_widgets.ValueChange[f32]{
				entity:   source
				value:    f32(value.float_value)
				is_final: is_final
			})
		}
		.f64 {
			commands.trigger(ui_widgets.ValueChange[f64]{
				entity:   source
				value:    value.float_value
				is_final: is_final
			})
		}
		.i32 {
			commands.trigger(ui_widgets.ValueChange[i32]{
				entity:   source
				value:    i32(value.int_value)
				is_final: is_final
			})
		}
		.i64 {
			commands.trigger(ui_widgets.ValueChange[i64]{
				entity:   source
				value:    value.int_value
				is_final: is_final
			})
		}
	}
}

struct SlidebarRootItem {
	entity        ecs.Entity
	disabled      ecs.Has[ui.InteractionDisabled]
	theme_context ?&ThemeContext
	marker        ecs.With[FeathersNumberInput]
}

struct SlidebarRootChangedItem {
	entity        ecs.Entity
	disabled      ecs.Has[ui.InteractionDisabled]
	theme_context ?&ThemeContext
	marker        ecs.With[FeathersNumberInput]
	changed       ecs.Changed[ThemeContext]
}

struct SlidebarTextItem {
	hovered    &picking.Hovered
	text_input ecs.With[FeathersTextInput]
	// Without[FeathersSlider] to avoid ambiguity with FeathersSlider systems.
	not_slider ecs.Without[FeathersSlider]
mut:
	gradient ecs.Mut[ui.BackgroundGradient]
}

// UpdateSlidebarStylesTheme re-applies the slide bar colours of every
// number input when the theme changes (Bevy's
// `update_slidebar_styles_theme`).
struct UpdateSlidebarStylesTheme {
	theme ecs.Res[UiTheme]
	focus ecs.Res[input_focus.InputFocus] @[optional]
mut:
	q_children     ecs.Query[FeathersChildrenItem]
	q_number_input ecs.Query[SlidebarRootItem]
	q_text_input   ecs.Query[SlidebarTextItem]
	commands       ecs.Commands
}

fn (mut s UpdateSlidebarStylesTheme) run() ! {
	if !s.theme.is_changed() {
		return
	}
	th := s.theme.get()
	for root in s.q_number_input.iter() {
		text_entity := find_text_input(mut s.q_children, mut s.q_text_input, root.entity) or {
			continue
		}
		mut ti := s.q_text_input.get_mut(text_entity) or { continue }
		set_slidebar_styles(text_entity, th, root.theme_context, root.disabled.value, false,
			ti.hovered.hovered, is_input_focused(s.focus, text_entity), mut ti.gradient, mut
			s.commands)
	}
}

// UpdateSlidebarStylesContext re-applies the slide bar colours of number
// inputs whose theme context changed (Bevy's
// `update_slidebar_styles_context`).
struct UpdateSlidebarStylesContext {
	theme ecs.Res[UiTheme]
	focus ecs.Res[input_focus.InputFocus] @[optional]
mut:
	q_children     ecs.Query[FeathersChildrenItem]
	q_number_input ecs.Query[SlidebarRootChangedItem]
	q_text_input   ecs.Query[SlidebarTextItem]
	commands       ecs.Commands
}

fn (mut s UpdateSlidebarStylesContext) run() ! {
	th := s.theme.get()
	for root in s.q_number_input.iter() {
		text_entity := find_text_input(mut s.q_children, mut s.q_text_input, root.entity) or {
			continue
		}
		mut ti := s.q_text_input.get_mut(text_entity) or { continue }
		set_slidebar_styles(text_entity, th, root.theme_context, root.disabled.value, false,
			ti.hovered.hovered, is_input_focused(s.focus, text_entity), mut ti.gradient, mut
			s.commands)
	}
}

struct ChevronHoverItem {
	hovered &picking.Hovered
	parent  &ecs.ChildOf
}

struct ChevronRootItem {
	value          &NumberInputValue
	hard_limit     ?&HardLimit
	has_soft_limit ecs.Has[SoftLimit]
	marker         ecs.With[FeathersNumberInput]
}

struct ChevronFilter {
	dec ecs.With[NumberInputDecrement]
	inc ecs.With[NumberInputIncrement]
}

struct ChevronItem {
	is_dec ecs.Has[NumberInputDecrement]
	is_inc ecs.Has[NumberInputIncrement]
	either ecs.Or[ChevronFilter]
mut:
	node ecs.Mut[ui.Node]
}

// UpdateChevronVisibility shows the chevrons while hovered, without a soft
// limit, and hides the one at a hard limit (Bevy's
// `update_chevron_visibility`).
struct UpdateChevronVisibility {
mut:
	ev             ecs.On[ecs.Insert[picking.Hovered]]
	q_hovered      ecs.Query[ChevronHoverItem]
	q_number_input ecs.Query[ChevronRootItem]
	q_children     ecs.Query[FeathersChildrenItem]
	q_chevron      ecs.Query[ChevronItem]
}

fn (mut o UpdateChevronVisibility) run() ! {
	text_input_id := o.ev.entity()
	hover := o.q_hovered.get(text_input_id) or { return }
	root := o.q_number_input.get(hover.parent.parent) or { return }
	base_visible := hover.hovered.hovered && !root.has_soft_limit.value
	mut is_at_min := false
	mut is_at_max := false
	if limit := root.hard_limit {
		is_at_min = is_at_limit_min(*root.value, limit.range)
		is_at_max = is_at_limit_max(*root.value, limit.range)
	}
	for child in feathers_descendants(mut o.q_children, text_input_id) {
		mut ch := o.q_chevron.get_mut(child) or { continue }
		disabled_by_limit := (is_at_min && ch.is_dec.value) || (is_at_max && ch.is_inc.value)
		display := if base_visible && !disabled_by_limit {
			ui.Display.block
		} else {
			ui.Display.none
		}
		cur := ch.node.get().display
		if cur != display {
			ch.node.get_mut().display = display
		}
	}
}

// NumberInputPlugin registers the units and keeps the slide bar colours in
// step with the theme (Bevy's `NumberInputPlugin`).
pub struct NumberInputPlugin {}

// build inserts the `UnitsRegistry` with the standard units and adds the
// systems: the slide bar colours in `PickingSystems.last`, after focus
// dispatch so that they see the latest `InputFocus`; the initialisation in
// `PostUpdate` before text edits apply.
pub fn (p NumberInputPlugin) build(mut a app.App) {
	mut registry := UnitsRegistry{}
	registry.insert(Dimensionless{})
	registry.insert(LengthMeters{})
	registry.insert(TimeSeconds{})
	registry.insert(AngleDegrees{})
	a.insert_resource(registry)
	a.add_systems(app.pre_update, ecs.chain([
		ecs.system(UpdateSlidebarStylesContext{}),
		ecs.system(UpdateSlidebarStylesTheme{}),
	]).in_set(ecs.set(picking.PickingSystems.last)).after(ecs.set(input_focus.InputFocusSystems.dispatch)))
	a.add_systems(app.post_update, ecs.system(NumberInputInit{}).before(ecs.set(text.EditableTextSystems.apply)))
}
