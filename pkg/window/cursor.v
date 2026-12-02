module window

import volery.pkg.asset
import volery.pkg.image
import volery.pkg.math

// CursorGrabMode is how the cursor is held to a window (Bevy's
// `CursorGrabMode`).
pub enum CursorGrabMode {
	@none
	confined
	locked
}

// CursorOptions is a window's cursor behaviour (Bevy's `CursorOptions`),
// a component required by `Window`.
pub struct CursorOptions {
pub mut:
	visible   bool = true
	grab_mode CursorGrabMode
	hit_test  bool = true
}

// SystemCursorIcon is an OS cursor shape (Bevy's `SystemCursorIcon`, the
// CSS cursor names).
pub enum SystemCursorIcon {
	default
	context_menu
	help
	pointer
	progress
	wait
	cell
	crosshair
	text
	vertical_text
	alias
	copy
	move
	no_drop
	not_allowed
	grab
	grabbing
	e_resize
	n_resize
	ne_resize
	nw_resize
	s_resize
	se_resize
	sw_resize
	w_resize
	ew_resize
	ns_resize
	nesw_resize
	nwse_resize
	col_resize
	row_resize
	all_scroll
	zoom_in
	zoom_out
}

// CustomCursorImage is a cursor made from an image asset (Bevy's
// `CustomCursorImage`): the whole image, an atlas cell or `rect` of it,
// optionally flipped, with the hotspot in that section's pixels. The window
// backend resolves it once the image is loaded (Bevy's `bevy_winit` does).
pub struct CustomCursorImage {
pub mut:
	handle        asset.Handle[image.Image]
	texture_atlas ?image.TextureAtlas
	flip_x        bool
	flip_y        bool
	rect          ?math.URect
	hotspot_x     u16
	hotspot_y     u16
}

// CursorIcon is a window's cursor (Bevy's `CursorIcon` component): a
// system shape or a custom image.
pub type CursorIcon = CustomCursorImage | SystemCursorIcon
