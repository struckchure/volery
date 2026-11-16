module window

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

// CustomCursorImage is a cursor from RGBA8 pixels (Bevy's
// `CustomCursor::Image`, with pixels instead of an image handle so the
// window module does not depend on assets).
pub struct CustomCursorImage {
pub:
	width     u32
	height    u32
	rgba      []u8
	hotspot_x u32
	hotspot_y u32
}

// CursorIcon is a window's cursor (Bevy's `CursorIcon` component): a
// system shape or a custom image.
pub type CursorIcon = CustomCursorImage | SystemCursorIcon
