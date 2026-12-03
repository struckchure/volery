module tokens

// Feathers design tokens, ported from Bevy 0.20 `bevy_feathers/src/tokens.rs`.
// The term "design token" is commonly used in UX design to mean the smallest
// unit of a theme, similar in concept to a CSS variable. Each token represents
// an assignment of a color or value to a specific visual aspect of a widget,
// such as background or border.
//
// Differences from Bevy: `ThemeToken` and `SemanticToken` live here (Bevy
// defines them in `theme.rs`) so that `feathers` can import this module; Bevy's
// `tokens::semantic` submodule is the `semantic_` prefix.

// ThemeToken is a design token, the lookup key of theme properties (Bevy's
// `ThemeToken`).
pub struct ThemeToken {
pub:
	name string
}

// str returns the token's name (Bevy's `Display`).
pub fn (t ThemeToken) str() string {
	return t.name
}

// SemanticToken is a general class of colors, such as "surface.window"; theme
// tokens map to semantic tokens, and contextual theming happens at the
// semantic level (Bevy's `SemanticToken`).
pub struct SemanticToken {
pub:
	name string
}

// str returns the token's name (Bevy's `Display`).
pub fn (t SemanticToken) str() string {
	return t.name
}

// window_bg: Window background
pub const window_bg = ThemeToken{'feathers.window.bg'}
// focus_ring: Focus ring
pub const focus_ring = ThemeToken{'feathers.focus.ring'}
// text_main: Regular text
pub const text_main = ThemeToken{'feathers.text.main'}
// text_dim: Dim text
pub const text_dim = ThemeToken{'feathers.text.dim'}

// Normal buttons
// button_bg: Regular button background
pub const button_bg = ThemeToken{'feathers.button.bg'}
// button_bg_hover: Regular button background (hovered)
pub const button_bg_hover = ThemeToken{'feathers.button.bg.hover'}
// button_bg_disabled: Regular button background (disabled)
pub const button_bg_disabled = ThemeToken{'feathers.button.bg.disabled'}
// button_bg_pressed: Regular button background (pressed)
pub const button_bg_pressed = ThemeToken{'feathers.button.bg.pressed'}
// button_text: Regular button text
pub const button_text = ThemeToken{'feathers.button.txt'}
// button_text_disabled: Regular button text (disabled)
pub const button_text_disabled = ThemeToken{'feathers.button.txt.disabled'}

// Primary ("default") buttons
// button_primary_bg: Primary button background
pub const button_primary_bg = ThemeToken{'feathers.button.primary.bg'}
// button_primary_bg_hover: Primary button background (hovered)
pub const button_primary_bg_hover = ThemeToken{'feathers.button.primary.bg.hover'}
// button_primary_bg_disabled: Primary button background (disabled)
pub const button_primary_bg_disabled = ThemeToken{'feathers.button.primary.bg.disabled'}
// button_primary_bg_pressed: Primary button background (pressed)
pub const button_primary_bg_pressed = ThemeToken{'feathers.button.primary.bg.pressed'}
// button_primary_text: Primary button text
pub const button_primary_text = ThemeToken{'feathers.button.primary.txt'}
// button_primary_text_disabled: Primary button text (disabled)
pub const button_primary_text_disabled = ThemeToken{'feathers.button.primary.txt.disabled'}

// Plain buttons (transparent background)
// button_plain_bg: Plain button background
pub const button_plain_bg = ThemeToken{'feathers.button.plain.bg'}
// button_plain_bg_hover: Plain button background (hovered)
pub const button_plain_bg_hover = ThemeToken{'feathers.button.plain.bg.hover'}
// button_plain_bg_disabled: Plain button background (disabled)
pub const button_plain_bg_disabled = ThemeToken{'feathers.button.plain.bg.disabled'}
// button_plain_bg_pressed: Plain button background (pressed)
pub const button_plain_bg_pressed = ThemeToken{'feathers.button.plain.bg.pressed'}

// Slider
// slider_bg: Background for slider
pub const slider_bg = ThemeToken{'feathers.slider.bg'}
// slider_bg_hover: Background for slider (hovered)
pub const slider_bg_hover = ThemeToken{'feathers.slider.bg.hover'}
// slider_bg_pressed: Background for slider (pressed)
pub const slider_bg_pressed = ThemeToken{'feathers.slider.bg.pressed'}
// slider_bg_disabled: Background for slider (disabled)
pub const slider_bg_disabled = ThemeToken{'feathers.slider.bg.disabled'}
// slider_bar: Fill color for slider
pub const slider_bar = ThemeToken{'feathers.slider.bar'}
// slider_bar_hover: Fill color for slider (hovered)
pub const slider_bar_hover = ThemeToken{'feathers.slider.bar.hover'}
// slider_bar_pressed: Fill color for slider (pressed)
pub const slider_bar_pressed = ThemeToken{'feathers.slider.bar.pressed'}
// slider_bar_disabled: Fill color for slider (disabled)
pub const slider_bar_disabled = ThemeToken{'feathers.slider.bar.disabled'}
// slider_text: Background for slider text
pub const slider_text = ThemeToken{'feathers.slider.text'}
// slider_text_disabled: Background for slider text (disabled)
pub const slider_text_disabled = ThemeToken{'feathers.slider.text.disabled'}

// Scrollbar
// scrollbar_bg: Background for scrollbar
pub const scrollbar_bg = ThemeToken{'feathers.scrollbar.bg'}
// scrollbar_thumb: Background for scrollbar moving bar
pub const scrollbar_thumb = ThemeToken{'feathers.scrollbar.thumb'}
// scrollbar_thumb_hover: Background for scrollbar moving bar (hovered)
pub const scrollbar_thumb_hover = ThemeToken{'feathers.scrollbar.thumb.hover'}

// Checkbox
// checkbox_bg: Checkbox background around the checkmark
pub const checkbox_bg = ThemeToken{'feathers.checkbox.bg'}
// checkbox_bg_hover: Checkbox background around the checkmark (hovered)
pub const checkbox_bg_hover = ThemeToken{'feathers.checkbox.bg.hover'}
// checkbox_bg_pressed: Checkbox background around the checkmark (pressed)
pub const checkbox_bg_pressed = ThemeToken{'feathers.checkbox.bg.pressed'}
// checkbox_bg_disabled: Checkbox border around the checkmark (disabled)
pub const checkbox_bg_disabled = ThemeToken{'feathers.checkbox.bg.disabled'}
// checkbox_bg_checked: Checkbox background around the checkmark (checked)
pub const checkbox_bg_checked = ThemeToken{'feathers.checkbox.bg.checked'}
// checkbox_bg_checked_hover: Checkbox background around the checkmark (checked+hover)
pub const checkbox_bg_checked_hover = ThemeToken{'feathers.checkbox.bg.checked.hover'}
// checkbox_bg_checked_pressed: Checkbox background around the checkmark (checked+pressed)
pub const checkbox_bg_checked_pressed = ThemeToken{'feathers.checkbox.bg.checked.pressed'}
// checkbox_bg_checked_disabled: Checkbox border around the checkmark (checked+disabled)
pub const checkbox_bg_checked_disabled = ThemeToken{'feathers.checkbox.bg.checked.disabled'}
// checkbox_border: Checkbox border around the checkmark
pub const checkbox_border = ThemeToken{'feathers.checkbox.border'}
// checkbox_border_hover: Checkbox border around the checkmark (hovered)
pub const checkbox_border_hover = ThemeToken{'feathers.checkbox.border.hover'}
// checkbox_border_pressed: Checkbox border around the checkmark (pressed)
pub const checkbox_border_pressed = ThemeToken{'feathers.checkbox.border.pressed'}
// checkbox_border_disabled: Checkbox border around the checkmark (disabled)
pub const checkbox_border_disabled = ThemeToken{'feathers.checkbox.border.disabled'}
// checkbox_border_checked: Checkbox border around the checkmark (checked)
pub const checkbox_border_checked = ThemeToken{'feathers.checkbox.border.checked'}
// checkbox_border_checked_hover: Checkbox border around the checkmark (checked+hovered)
pub const checkbox_border_checked_hover = ThemeToken{'feathers.checkbox.border.checked.hover'}
// checkbox_border_checked_pressed: Checkbox border around the checkmark (checked+pressed)
pub const checkbox_border_checked_pressed = ThemeToken{'feathers.checkbox.border.checked.pressed'}
// checkbox_border_checked_disabled: Checkbox border around the checkmark (checked+disabled)
pub const checkbox_border_checked_disabled = ThemeToken{'feathers.checkbox.border.checked.disabled'}
// checkbox_mark: Checkbox check mark
pub const checkbox_mark = ThemeToken{'feathers.checkbox.mark'}
// checkbox_mark_disabled: Checkbox check mark (disabled)
pub const checkbox_mark_disabled = ThemeToken{'feathers.checkbox.mark.disabled'}
// checkbox_text: Checkbox label text
pub const checkbox_text = ThemeToken{'feathers.checkbox.text'}
// checkbox_text_disabled: Checkbox label text (disabled)
pub const checkbox_text_disabled = ThemeToken{'feathers.checkbox.text.disabled'}

// Radio button
// radio_bg: Background of the radio button
pub const radio_bg = ThemeToken{'feathers.radio.bg'}
// radio_bg_hover: Background of the radio button (hovered)
pub const radio_bg_hover = ThemeToken{'feathers.radio.bg.hover'}
// radio_bg_pressed: Background of the radio button (pressed)
pub const radio_bg_pressed = ThemeToken{'feathers.radio.bg.pressed'}
// radio_bg_disabled: Background of the radio button (disabled)
pub const radio_bg_disabled = ThemeToken{'feathers.radio.bg.disabled'}
// radio_bg_checked: Background of the radio button (checked)
pub const radio_bg_checked = ThemeToken{'feathers.radio.bg.checked'}
// radio_bg_checked_hover: Background of the radio button (checked+hovered)
pub const radio_bg_checked_hover = ThemeToken{'feathers.radio.bg.checked.hover'}
// radio_bg_checked_pressed: Background of the radio button (checked+pressed)
pub const radio_bg_checked_pressed = ThemeToken{'feathers.radio.bg.checked.pressed'}
// radio_bg_checked_disabled: Background of the radio button (checked+disabled)
pub const radio_bg_checked_disabled = ThemeToken{'feathers.radio.bg.checked.disabled'}
// radio_border: Border around the radio button
pub const radio_border = ThemeToken{'feathers.radio.border'}
// radio_border_hover: Border around the radio button (hovered)
pub const radio_border_hover = ThemeToken{'feathers.radio.border.hover'}
// radio_border_pressed: Border around the radio button (pressed)
pub const radio_border_pressed = ThemeToken{'feathers.radio.border.pressed'}
// radio_border_disabled: Border around the radio button (disabled)
pub const radio_border_disabled = ThemeToken{'feathers.radio.border.disabled'}
// radio_border_checked: Border around the radio button (checked)
pub const radio_border_checked = ThemeToken{'feathers.radio.border.checked'}
// radio_border_checked_hover: Border around the radio button (checked+hovered)
pub const radio_border_checked_hover = ThemeToken{'feathers.radio.border.checked.hover'}
// radio_border_checked_pressed: Border around the radio button (checked+pressed)
pub const radio_border_checked_pressed = ThemeToken{'feathers.radio.border.checked.pressed'}
// radio_border_checked_disabled: Border around the radio button (checked+disabled)
pub const radio_border_checked_disabled = ThemeToken{'feathers.radio.border.checked.disabled'}
// radio_mark: Radio check mark
pub const radio_mark = ThemeToken{'feathers.radio.mark'}
// radio_mark_hover: Radio check mark (hovered)
pub const radio_mark_hover = ThemeToken{'feathers.radio.mark.hover'}
// radio_mark_pressed: Radio check mark (pressed)
pub const radio_mark_pressed = ThemeToken{'feathers.radio.mark.pressed'}
// radio_mark_disabled: Radio check mark (disabled)
pub const radio_mark_disabled = ThemeToken{'feathers.radio.mark.disabled'}
// radio_text: Radio label text
pub const radio_text = ThemeToken{'feathers.radio.text'}
// radio_text_disabled: Radio label text (disabled)
pub const radio_text_disabled = ThemeToken{'feathers.radio.text.disabled'}

// Toggle Switch
// switch_bg: Switch background around the switch
pub const switch_bg = ThemeToken{'feathers.switch.bg'}
// switch_bg_hover: Switch background around the switch (hovered)
pub const switch_bg_hover = ThemeToken{'feathers.switch.bg.hover'}
// switch_bg_pressed: Switch background around the switch (pressed)
pub const switch_bg_pressed = ThemeToken{'feathers.switch.bg.pressed'}
// switch_bg_disabled: Switch background around the switch (disabled)
pub const switch_bg_disabled = ThemeToken{'feathers.switch.bg.disabled'}
// switch_bg_checked: Switch background around the switch (checked)
pub const switch_bg_checked = ThemeToken{'feathers.switch.bg.checked'}
// switch_bg_checked_hover: Switch background around the switch (checked+hover)
pub const switch_bg_checked_hover = ThemeToken{'feathers.switch.bg.checked.hover'}
// switch_bg_checked_pressed: Switch background around the switch (checked+pressed)
pub const switch_bg_checked_pressed = ThemeToken{'feathers.switch.bg.checked.pressed'}
// switch_bg_checked_disabled: Switch background around the switch (checked+disabled)
pub const switch_bg_checked_disabled = ThemeToken{'feathers.switch.bg.checked.disabled'}
// switch_border: Switch border around the switch
pub const switch_border = ThemeToken{'feathers.switch.border'}
// switch_border_hover: Switch border around the switch (hovered)
pub const switch_border_hover = ThemeToken{'feathers.switch.border.hover'}
// switch_border_pressed: Switch border around the switch (pressed)
pub const switch_border_pressed = ThemeToken{'feathers.switch.border.hover.pressed'}
// switch_border_disabled: Switch border around the switch (disabled)
pub const switch_border_disabled = ThemeToken{'feathers.switch.border.disabled'}
// switch_border_checked: Switch border around the switch (checked)
pub const switch_border_checked = ThemeToken{'feathers.switch.border.checked'}
// switch_border_checked_hover: Switch border around the switch (checked+hovered)
pub const switch_border_checked_hover = ThemeToken{'feathers.switch.border.checked.hover'}
// switch_border_checked_pressed: Switch border around the switch (checked+pressed)
pub const switch_border_checked_pressed = ThemeToken{'feathers.switch.border.checked.pressed'}
// switch_border_checked_disabled: Switch border around the switch (checked+disabled)
pub const switch_border_checked_disabled = ThemeToken{'feathers.switch.border.checked.disabled'}
// switch_slide_bg: Switch slide background
pub const switch_slide_bg = ThemeToken{'feathers.switch.slide.bg'}
// switch_slide_bg_hover: Switch slide background (hovered)
pub const switch_slide_bg_hover = ThemeToken{'feathers.switch.slide.bg.hover'}
// switch_slide_bg_pressed: Switch slide background (pressed)
pub const switch_slide_bg_pressed = ThemeToken{'feathers.switch.slide.bg.pressed'}
// switch_slide_bg_disabled: Switch slide background (disabled)
pub const switch_slide_bg_disabled = ThemeToken{'feathers.switch.slide.bg.disabled'}
// switch_slide_bg_checked: Switch slide background (checked)
pub const switch_slide_bg_checked = ThemeToken{'feathers.switch.slide.bg.checked'}
// switch_slide_bg_checked_hover: Switch slide background (checked+hovered)
pub const switch_slide_bg_checked_hover = ThemeToken{'feathers.switch.slide.bg.checked.hover'}
// switch_slide_bg_checked_pressed: Switch slide background (checked+pressed)
pub const switch_slide_bg_checked_pressed = ThemeToken{'feathers.switch.slide.bg.checked.pressed'}
// switch_slide_bg_checked_disabled: Switch slide background (checked+disabled)
pub const switch_slide_bg_checked_disabled = ThemeToken{'feathers.switch.slide.bg.checked.disabled'}
// switch_slide_border: Switch slide border
pub const switch_slide_border = ThemeToken{'feathers.switch.slide.border'}
// switch_slide_border_hover: Switch slide border (hovered)
pub const switch_slide_border_hover = ThemeToken{'feathers.switch.slide.border.hover'}
// switch_slide_border_pressed: Switch slide border (pressed)
pub const switch_slide_border_pressed = ThemeToken{'feathers.switch.slide.border.pressed'}
// switch_slide_border_disabled: Switch slide border (disabled)
pub const switch_slide_border_disabled = ThemeToken{'feathers.switch.slide.border.disabled'}
// switch_slide_border_checked: Switch slide border (checked)
pub const switch_slide_border_checked = ThemeToken{'feathers.switch.slide.border.checked'}
// switch_slide_border_checked_hover: Switch slide border (checked+hovered)
pub const switch_slide_border_checked_hover = ThemeToken{'feathers.switch.slide.border.checked.hover'}
// switch_slide_border_checked_pressed: Switch slide border (checked+pressed)
pub const switch_slide_border_checked_pressed = ThemeToken{'feathers.switch.slide.border.checked.pressed'}
// switch_slide_border_checked_disabled: Switch slide border (checked+disabled)
pub const switch_slide_border_checked_disabled = ThemeToken{'feathers.switch.slide.border.checked.disabled'}

// Color Plane
// color_plane_bg: Color plane frame background
pub const color_plane_bg = ThemeToken{'feathers.colorplane.bg'}

// Menus
// menu_bg: Menu background
pub const menu_bg = ThemeToken{'feathers.menu.bg'}
// menu_border: Menu border
pub const menu_border = ThemeToken{'feathers.menu.border'}
// menuitem_bg: Menu item
pub const menuitem_bg = ThemeToken{'feathers.menuitem.bg'}
// menuitem_bg_hover: Menu item hovered
pub const menuitem_bg_hover = ThemeToken{'feathers.menuitem.bg.hover'}
// menuitem_bg_pressed: Menu item pressed
pub const menuitem_bg_pressed = ThemeToken{'feathers.menuitem.bg.pressed'}
// menuitem_bg_focused: Menu item focused
pub const menuitem_bg_focused = ThemeToken{'feathers.menuitem.bg.focused'}
// menuitem_text: Menu item text
pub const menuitem_text = ThemeToken{'feathers.menuitem.text'}
// menuitem_text_disabled: Menu item text (disabled)
pub const menuitem_text_disabled = ThemeToken{'feathers.menuitem.text.disabled'}

// Text Input
// text_input_bg: Background for text input
pub const text_input_bg = ThemeToken{'feathers.textinput.bg'}
// text_input_text: Text color for text input
pub const text_input_text = ThemeToken{'feathers.textinput.text'}
// text_input_text_disabled: Text color for text input (disabled)
pub const text_input_text_disabled = ThemeToken{'feathers.textinput.text.disabled'}
// text_input_cursor: Cursor color for text input
pub const text_input_cursor = ThemeToken{'feathers.textinput.cursor'}
// text_input_selection: Selection color for text input
pub const text_input_selection = ThemeToken{'feathers.textinput.selection'}
// text_input_selection_unfocused: Selection color for unfocused text input
pub const text_input_selection_unfocused = ThemeToken{'feathers.textinput.selection.unfocused'}
// text_input_label_bg: Background color for label text
pub const text_input_label_bg = ThemeToken{'feathers.textinput.label.bg'}
// text_input_x_axis: Sigil color for X
pub const text_input_x_axis = ThemeToken{'feathers.textinput.axis.x'}
// text_input_y_axis: Sigil color for Y
pub const text_input_y_axis = ThemeToken{'feathers.textinput.axis.y'}
// text_input_z_axis: Sigil color for Z
pub const text_input_z_axis = ThemeToken{'feathers.textinput.axis.z'}
// text_input_w_axis: Sigil color for W
pub const text_input_w_axis = ThemeToken{'feathers.textinput.axis.w'}

// Pane
// pane_header_bg: Pane header background
pub const pane_header_bg = ThemeToken{'feathers.pane.header.bg'}
// pane_header_border: Pane header border
pub const pane_header_border = ThemeToken{'feathers.pane.header.border'}
// pane_header_text: Pane header text color
pub const pane_header_text = ThemeToken{'feathers.pane.header.text'}
// pane_header_divider: Pane header divider color
pub const pane_header_divider = ThemeToken{'feathers.pane.header.divider'}
// pane_body_bg: Pane body background
pub const pane_body_bg = ThemeToken{'feathers.pane.body.bg'}

// Subpane
// subpane_header_bg: Subpane background
pub const subpane_header_bg = ThemeToken{'feathers.subpane.header.bg'}
// subpane_header_border: Subpane header border
pub const subpane_header_border = ThemeToken{'feathers.subpane.header.border'}
// subpane_header_text: Subpane header text color
pub const subpane_header_text = ThemeToken{'feathers.subpane.header.text'}
// subpane_body_bg: Subpane body background
pub const subpane_body_bg = ThemeToken{'feathers.subpane.body.bg'}
// subpane_body_border: Subpane body border
pub const subpane_body_border = ThemeToken{'feathers.subpane.body.border'}

// Group
// group_bg: Group background
pub const group_bg = ThemeToken{'feathers.group.bg'}
// group_border: Group header border
pub const group_border = ThemeToken{'feathers.group.border'}
// group_header_text: Group header text color
pub const group_header_text = ThemeToken{'feathers.group.header.text'}

// Listview
// listrow_bg: Listview row background
pub const listrow_bg = ThemeToken{'feathers.listrow.bg'}
// listrow_bg_hover: Listview row background (hovered)
pub const listrow_bg_hover = ThemeToken{'feathers.listrow.bg.hover'}
// listrow_bg_selected: Listview row background (selected)
pub const listrow_bg_selected = ThemeToken{'feathers.listrow.bg.selected'}
// listrow_text: Listview row text
pub const listrow_text = ThemeToken{'feathers.listrow.text'}
// listrow_text_disabled: Listview row text (disabled)
pub const listrow_text_disabled = ThemeToken{'feathers.listrow.text.disabled'}

// Modal Dialog
// dialog_bg: Dialog background
pub const dialog_bg = ThemeToken{'feathers.dialog.bg'}
// dialog_border: Dialog border
pub const dialog_border = ThemeToken{'feathers.dialog.border'}
// dialog_header_bg: Dialog header background
pub const dialog_header_bg = ThemeToken{'feathers.dialog.header.bg'}
// dialog_text: Dialog text
pub const dialog_text = ThemeToken{'feathers.dialog.text'}
// dialog_header_text: Dialog header text
pub const dialog_header_text = ThemeToken{'feathers.dialog.header.text'}

// Semantic tokens (Bevy's `tokens::semantic`).

// Surfaces
// semantic_surface_window: Base layer of window
pub const semantic_surface_window = SemanticToken{'surface.window'}
// semantic_surface_pane_body: Fill for pane body
pub const semantic_surface_pane_body = SemanticToken{'surface.pane.body'}
// semantic_surface_pane_header: Fill for pane header
pub const semantic_surface_pane_header = SemanticToken{'surface.pane.header'}
// semantic_surface_subpane_body: Fill for subpane body
pub const semantic_surface_subpane_body = SemanticToken{'surface.subpane.body'}
// semantic_surface_subpane_header: Fill for subpane header
pub const semantic_surface_subpane_header = SemanticToken{'surface.subpane.header'}
// semantic_surface_group: Fill for group
pub const semantic_surface_group = SemanticToken{'surface.group'}
// semantic_surface_dialog: Fill for dialog
pub const semantic_surface_dialog = SemanticToken{'surface.dialog'}
// semantic_surface_menu: Fill for menu
pub const semantic_surface_menu = SemanticToken{'surface.menu'}

// Borders
// semantic_border_default: Default border
pub const semantic_border_default = SemanticToken{'border.default'}

// Text
// semantic_text_default: Labels on neutral surfaces
pub const semantic_text_default = SemanticToken{'text.default'}
// semantic_text_dim: Secondary / dim labels
pub const semantic_text_dim = SemanticToken{'text.dim'}
// semantic_text_on_accent: Text on accent or saturated fills
pub const semantic_text_on_accent = SemanticToken{'text.onAccent'}
// semantic_text_disabled: Disabled text
pub const semantic_text_disabled = SemanticToken{'text.disabled'}

// Fill: 4 tiers of prominence: ACCENT, SOLID, ITEM and FIELD
// semantic_fill_accent_default: Accent fill - used for primary buttons, checked states
pub const semantic_fill_accent_default = SemanticToken{'fill.accent.default'}
// semantic_fill_accent_hover: Accent when hovered
pub const semantic_fill_accent_hover = SemanticToken{'fill.accent.hover'}
// semantic_fill_accent_pressed: Accent when pressed
pub const semantic_fill_accent_pressed = SemanticToken{'fill.accent.pressed'}
// semantic_fill_accent_disabled: Accent when disabled
pub const semantic_fill_accent_disabled = SemanticToken{'fill.accent.disabled'}
// semantic_fill_solid_default: Default fill - buttons
pub const semantic_fill_solid_default = SemanticToken{'fill.solid.default'}
// semantic_fill_solid_hover: Fill when hovered
pub const semantic_fill_solid_hover = SemanticToken{'fill.solid.hover'}
// semantic_fill_solid_pressed: Fill when pressed
pub const semantic_fill_solid_pressed = SemanticToken{'fill.solid.pressed'}
// semantic_fill_solid_disabled: Fill when disabled
pub const semantic_fill_solid_disabled = SemanticToken{'fill.solid.disabled'}
// semantic_fill_item_default: Item fill - list items, menus, plain buttons. This is normally transparent (which also means no disabled color).
pub const semantic_fill_item_default = SemanticToken{'fill.item.default'}
// semantic_fill_item_hover: Fill when hovered
pub const semantic_fill_item_hover = SemanticToken{'fill.item.hover'}
// semantic_fill_item_pressed: Fill when pressed
pub const semantic_fill_item_pressed = SemanticToken{'fill.item.pressed'}
// semantic_fill_field_default: Field fill - text inputs
pub const semantic_fill_field_default = SemanticToken{'fill.field.default'}
// semantic_fill_field_hover: Field when hovered
pub const semantic_fill_field_hover = SemanticToken{'fill.field.hover'}
// semantic_fill_field_pressed: Field when pressed
pub const semantic_fill_field_pressed = SemanticToken{'fill.field.pressed'}
// semantic_fill_none: Transparent fill (plain buttons)
pub const semantic_fill_none = SemanticToken{'fill.none'}

// Decorations
// semantic_axis_x: X-Axis
pub const semantic_axis_x = SemanticToken{'axis.x'}
// semantic_axis_y: Y-Axis
pub const semantic_axis_y = SemanticToken{'axis.y'}
// semantic_axis_z: Z-Axis
pub const semantic_axis_z = SemanticToken{'axis.z'}
// semantic_axis_w: Z-Axis
pub const semantic_axis_w = SemanticToken{'axis.w'}
// semantic_focus_ring: Focus ring
pub const semantic_focus_ring = SemanticToken{'focus.ring'}
