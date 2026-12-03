module feathers

import volery.pkg.ui

// Which corners of a widget are rounded, for segmented buttons and control
// groups; ported from Bevy 0.20 `bevy_feathers/src/rounded_corners.rs`.

// RoundedCorners says which corners are rounded; all rounded corners have
// the same radius (Bevy's `RoundedCorners`).
pub enum RoundedCorners {
	all // the default
	none
	top_left
	top_right
	bottom_right
	bottom_left
	top
	right
	bottom
	left
}

// to_border_radius returns the `BorderRadius` for a `Node` (Bevy's
// `to_border_radius`).
pub fn (r RoundedCorners) to_border_radius(radius f32) ui.BorderRadius {
	rr := ui.CornerRadius{ui.px(radius), ui.val_auto}
	z := ui.CornerRadius{ui.px(0), ui.val_auto}
	return match r {
		.none { ui.BorderRadius{z, z, z, z} }
		.all { ui.BorderRadius{rr, rr, rr, rr} }
		.top_left { ui.BorderRadius{rr, z, z, z} }
		.top_right { ui.BorderRadius{z, rr, z, z} }
		.bottom_right { ui.BorderRadius{z, z, rr, z} }
		.bottom_left { ui.BorderRadius{z, z, z, rr} }
		.top { ui.BorderRadius{rr, rr, z, z} }
		.right { ui.BorderRadius{z, rr, rr, z} }
		.bottom { ui.BorderRadius{z, z, rr, rr} }
		.left { ui.BorderRadius{rr, z, z, rr} }
	}
}
