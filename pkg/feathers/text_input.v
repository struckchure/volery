module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers text input, ported from Bevy 0.20
// `bevy_feathers/src/controls/text_input.rs`.

// FeathersTextInputContainer marks the decorative frame around a text input
// (Bevy's `FeathersTextInputContainer`). It is a separate entity so that
// icons (such as "search" or "clear") can sit next to the input.
pub struct FeathersTextInputContainer {}

// text_input_container spawns a text input frame; add a `text_input` as its
// child (Bevy's `FeathersTextInputContainer` scene).
pub fn text_input_container(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		height:          size_row_height
		display:         .flex
		justify_content: .center
		align_items:     .center
		padding:         ui.UiRect{
			right: ui.px(3)
			left:  ui.px(3)
		}
		flex_grow:       1
		border_radius:   ui.border_radius_all(ui.px(4))
		column_gap:      ui.px(4)
	})
		.insert(FeathersTextInputContainer{})
		.insert(FocusWithinIndicator{})
		.insert(ThemeBackgroundColor{tokens.text_input_bg})
		.insert(InheritableThemeTextColor{tokens.text_input_text})
		.insert(InheritableFont{
			font:      fonts_regular
			font_size: size_compact_font
			weight:    text.font_weight_normal
		})
}

// FeathersTextInput marks a Feathers text input (Bevy's
// `FeathersTextInput`). For proper styling it should be a child of a
// `text_input_container`. It is a `ui_widgets.TextInput` editing a
// `text.EditableText`, which triggers `text.TextEditChange` on edits.
pub struct FeathersTextInput {}

// TextInputProps are the props of `text_input` (Bevy's
// `FeathersTextInputProps`).
@[params]
pub struct TextInputProps {
pub:
	visible_width  ?f32 // the visible width, in advances of `0`
	max_characters ?int // the maximum number of characters
}

// text_input spawns a text input (Bevy's `FeathersTextInput` scene).
pub fn text_input(mut c ecs.Commands, props TextInputProps) ecs.EntityCommands {
	ti := c.spawn(ui.Node{
		flex_grow: if props.visible_width != none { f32(0) } else { f32(1) }
	})
		.insert(FeathersTextInput{})
		.insert(ui_widgets.TextInput{})
		.insert(text.EditableText{
			cursor_width:   0.3
			visible_width:  props.visible_width
			max_characters: props.max_characters
		})
		.insert(ThemedText{})
		.insert(text.TextLayout{
			linebreak: .no_wrap
		})
		.insert(input_focus.TabIndex{0})
		.insert(app.PropagateOver[text.TextFont]{})
		.insert(pointer_cursor(.text))
		.insert(text.TextCursorStyle{})
	return insert_text_font(ti, fonts_regular, size_compact_font, text.font_weight_normal)
}

struct TextCursorColorItem {
	theme_context ?&ThemeContext
	input         ecs.With[FeathersTextInput]
mut:
	cursor_style ecs.Mut[text.TextCursorStyle]
}

// UpdateTextCursorColor colours the caret and selection from the theme when
// the theme changes (Bevy's `update_text_cursor_color`).
struct UpdateTextCursorColor {
	theme ecs.Res[UiTheme]
mut:
	q_text_input ecs.Query[TextCursorColorItem]
}

fn (mut s UpdateTextCursorColor) run() ! {
	if !s.theme.is_changed() {
		return
	}
	th := s.theme.get()
	for mut it in s.q_text_input.iter_mut() {
		old := *it.cursor_style.get()
		mut dst := it.cursor_style.get_mut()
		unsafe {
			*dst = text.TextCursorStyle{
				...old
				color:                     theme_color(th, tokens.text_input_cursor, it.theme_context)
				selection_color:           theme_color(th, tokens.text_input_selection, it.theme_context)
				unfocused_selection_color: theme_color(th, tokens.text_input_selection_unfocused,
					it.theme_context)
			}
		}
	}
}

struct TextInputStyleItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	font_color &InheritableThemeTextColor
	input      ecs.With[FeathersTextInput]
}

struct TextInputStyleAddedItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	font_color &InheritableThemeTextColor
	input      ecs.With[FeathersTextInput]
	added      ecs.Added[ui.InteractionDisabled]
}

// UpdateTextInputStyles makes newly disabled inputs read-only and dims them
// (Bevy's `update_text_input_styles`).
struct UpdateTextInputStyles {
mut:
	q_inputs ecs.Query[TextInputStyleAddedItem]
	commands ecs.Commands
}

fn (mut s UpdateTextInputStyles) run() ! {
	for it in s.q_inputs.iter() {
		set_text_input_styles(it.entity, it.disabled.value, it.font_color.token, mut s.commands)
		s.commands.entity(it.entity).insert(text.TextReadWriteMode.read_only)
	}
}

// UpdateTextInputStylesRemove makes re-enabled inputs editable (Bevy's
// `update_text_input_styles_remove`).
struct UpdateTextInputStylesRemove {
mut:
	q_inputs         ecs.Query[TextInputStyleItem]
	removed_disabled ecs.RemovedComponents[ui.InteractionDisabled]
	commands         ecs.Commands
}

fn (mut s UpdateTextInputStylesRemove) run() ! {
	for e in s.removed_disabled.read() {
		it := s.q_inputs.get(e) or { continue }
		set_text_input_styles(it.entity, it.disabled.value, it.font_color.token, mut s.commands)
		s.commands.entity(it.entity).insert(text.TextReadWriteMode.editable)
	}
}

fn set_text_input_styles(input_ent ecs.Entity, disabled bool, font_color tokens.ThemeToken, mut commands ecs.Commands) {
	font_color_token := if disabled {
		tokens.text_input_text_disabled
	} else {
		tokens.text_input_text
	}
	// Change font color
	if font_color != font_color_token {
		commands.entity(input_ent).insert(InheritableThemeTextColor{font_color_token})
	}
	// Change cursor shape
	commands.entity(input_ent).insert(pointer_cursor(if disabled { .not_allowed } else { .text }))
}

// TextInputPlugin adds the text input style systems (Bevy's
// `TextInputPlugin`).
pub struct TextInputPlugin {}

// build adds the systems in `PickingSystems.last`.
pub fn (p TextInputPlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.group([
		ecs.system(UpdateTextCursorColor{}),
		ecs.system(UpdateTextInputStyles{}),
		ecs.system(UpdateTextInputStylesRemove{}),
	]).in_set(ecs.set(picking.PickingSystems.last)))
}
