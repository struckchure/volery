module feathers

import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets

// Feathers dialogs, ported from Bevy 0.20
// `bevy_feathers/src/controls/dialog.rs`.
//
// A modal `dialog` is a full-window `ui_widgets.ModalDialogBarrier` holding
// the dialog box (`ui_widgets.ModalDialog`); its contents are usually a
// `dialog_header`, a `dialog_body` and a `dialog_footer`. A
// `floating_dialog` is a non-modal, movable `ui_widgets.Dialog` with a
// draggable title bar and a close button; closing it despawns it. Bevy has
// no dialog plugin: the behaviour comes from `ui_widgets`.

// FeathersDialog marks a modal dialog box's barrier (Bevy's
// `FeathersDialog`).
pub struct FeathersDialog {}

// DialogProps are the props of `dialog` (Bevy's `FeathersDialogProps`).
@[params]
pub struct DialogProps {
pub:
	contents ?Contents // content of this dialog box
	width    ui.Val    // how wide this dialog box should be (default auto)
}

fn dialog_shadow() ui.BoxShadow {
	return ui.box_shadow(color.color_black.with_alpha(0.9), ui.px(0), ui.px(0), ui.px(1),
		ui.px(4))
}

fn dialog_header_font() InheritableFont {
	return InheritableFont{
		font:      fonts_regular
		font_size: size_header_font
		weight:    text.font_weight_bold
	}
}

// dialog spawns a modal dialog box (Bevy's `FeathersDialog` scene). The
// returned entity is the barrier; the box is its only child, and
// `props.contents` spawn under the box.
pub fn dialog(mut c ecs.Commands, props DialogProps) ecs.EntityCommands {
	barrier := c.spawn(ui.Node{
		display:         .flex
		position_type:   .absolute
		left:            ui.px(0)
		right:           ui.px(0)
		top:             ui.px(0)
		bottom:          ui.px(0)
		align_items:     .center
		justify_content: .center
		padding:         ui.ui_rect_axes(ui.vw(0.05), ui.vh(0.05))
	})
		.insert(FeathersDialog{})
		.insert(ui_widgets.ModalDialogBarrier{})
		.insert(ui.FixedNode{})
		.insert(ui.OverrideClip{})
		.insert(ui.GlobalZIndex{99}) // One less than menu layer
	b := c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		align_items:    .stretch
		border_radius:  ui.border_radius_all(ui.px(4))
		padding:        ui.ui_rect_all(ui.px(6))
		border:         ui.ui_rect_all(ui.px(1))
		row_gap:        ui.px(6)
		width:          props.width
	})
		.insert(ui_widgets.ModalDialog{})
		.insert(ThemeBackgroundColor{tokens.dialog_bg})
		.insert(ThemeBorderColor{tokens.dialog_border})
		.insert(InheritableThemeTextColor{tokens.dialog_text})
		.insert(dialog_shadow())
		.insert(ecs.ChildOf{barrier.id()})
	spawn_contents(mut c, b.id(), props.contents)
	return barrier
}

// FeathersFloatingDialog marks a non-modal, movable floating dialog with a
// draggable title bar and a close button (Bevy's `FeathersFloatingDialog`).
pub struct FeathersFloatingDialog {}

// FloatingDialogProps are the props of `floating_dialog` (Bevy's
// `FeathersFloatingDialogProps`).
@[params]
pub struct FloatingDialogProps {
pub:
	title    string    // title shown in the window's drag bar
	contents ?Contents // body content of the window
	width    ui.Val    // how wide the window should be (default auto)
	left     ui.Val = ui.px(120) // initial left offset (the window is absolutely positioned)
	top      ui.Val = ui.px(120) // initial top offset
}

// floating_dialog spawns a floating window (Bevy's `FeathersFloatingDialog`
// scene): a title bar (`ui_widgets.DialogDragHandle`) with the title and a
// `dialog_close` button, then a `dialog_body` holding `props.contents`.
// A `ui_widgets.RequestClose` reaching it despawns it.
pub fn floating_dialog(mut c ecs.Commands, props FloatingDialogProps) ecs.EntityCommands {
	d := c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		align_items:    .stretch
		position_type:  .absolute
		left:           props.left
		top:            props.top
		border_radius:  ui.border_radius_all(ui.px(4))
		border:         ui.ui_rect_all(ui.px(1))
		width:          props.width
	})
		.insert(FeathersFloatingDialog{})
		.insert(ui_widgets.Dialog{})
		.insert(ThemeBackgroundColor{tokens.dialog_bg})
		.insert(ThemeBorderColor{tokens.dialog_border})
		.insert(InheritableThemeTextColor{tokens.dialog_text})
		.insert(dialog_shadow())
		.observe(
		// Closing despawns the window.
		ecs.observer(FloatingDialogOnClose{}))
	// Title bar; dragging it moves the window.
	bar := c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .row
		align_items:     .center
		justify_content: .space_between
		padding:         ui.ui_rect_all(ui.px(6))
	})
		.insert(ui_widgets.DialogDragHandle{})
		.insert(InheritableThemeTextColor{tokens.dialog_header_text})
		.insert(ThemeBackgroundColor{tokens.dialog_header_bg})
		.insert(app.Propagate[ThemeContext]{ThemeContext{.higher}})
		.insert(dialog_header_font())
		.insert(ecs.ChildOf{d.id()})
	c.spawn(ui.Text{props.title}).insert(ThemedText{}).insert(ecs.ChildOf{bar.id()})
	dialog_close(mut c).insert(ecs.ChildOf{bar.id()})
	body := dialog_body(mut c).insert(ecs.ChildOf{d.id()})
	spawn_contents(mut c, body.id(), props.contents)
	return d
}

// FloatingDialogOnClose despawns a floating dialog on `RequestClose`.
struct FloatingDialogOnClose {
mut:
	ev       ecs.On[ui_widgets.RequestClose]
	commands ecs.Commands
}

fn (mut o FloatingDialogOnClose) run() ! {
	o.commands.entity(o.ev.entity()).despawn()
}

// FeathersDialogHeader marks a modal dialog's header section (Bevy's
// `FeathersDialogHeader`).
pub struct FeathersDialogHeader {}

// dialog_header spawns a modal dialog header (Bevy's `FeathersDialogHeader`
// scene).
pub fn dialog_header(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .row
		align_items:     .center
		justify_content: .space_between
		padding:         ui.ui_rect_all(ui.px(6))
	})
		.insert(FeathersDialogHeader{})
		.insert(app.Propagate[ThemeContext]{ThemeContext{.higher}})
		.insert(ThemeBackgroundColor{tokens.dialog_header_bg})
		.insert(dialog_header_font())
}

// FeathersDialogClose marks a dialog header's close button (Bevy's
// `FeathersDialogClose`).
pub struct FeathersDialogClose {}

// dialog_close spawns a dialog close button: a plain tool button with an
// `icons_x` icon that triggers `ui_widgets.RequestClose` when activated
// (Bevy's `FeathersDialogClose` scene).
pub fn dialog_close(mut c ecs.Commands) ecs.EntityCommands {
	return tool_button(mut c,
		variant: .plain
		caption: icon_caption(icons_x)
	)
		.insert(FeathersDialogClose{})
		.observe(ecs.observer(DialogCloseOnActivate{}))
}

// DialogCloseOnActivate turns a close button's `Activate` into a
// `RequestClose` that bubbles up to the dialog.
struct DialogCloseOnActivate {
mut:
	ev       ecs.On[ui_widgets.Activate]
	commands ecs.Commands
}

fn (mut o DialogCloseOnActivate) run() ! {
	o.commands.trigger(ui_widgets.RequestClose{o.ev.entity()})
}

// FeathersDialogBody marks a modal dialog's central body section (Bevy's
// `FeathersDialogBody`).
pub struct FeathersDialogBody {}

// dialog_body spawns a modal dialog body (Bevy's `FeathersDialogBody`
// scene).
pub fn dialog_body(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		align_items:    .stretch
		padding:        ui.ui_rect_all(ui.px(6))
	})
		.insert(FeathersDialogBody{})
		.insert(app.Propagate[ThemeContext]{ThemeContext{.floating}})
		.insert(regular_font())
}

// FeathersDialogFooter marks a modal dialog's footer section (Bevy's
// `FeathersDialogFooter`).
pub struct FeathersDialogFooter {}

// dialog_footer spawns a modal dialog footer (Bevy's
// `FeathersDialogFooter` scene).
pub fn dialog_footer(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .row
		align_items:     .center
		justify_content: .flex_end
		column_gap:      ui.px(6)
		padding:         ui.ui_rect_all(ui.px(6))
	})
		.insert(FeathersDialogFooter{})
		.insert(app.Propagate[ThemeContext]{ThemeContext{.floating}})
		.insert(regular_font())
}
