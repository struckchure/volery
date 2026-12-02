module picking

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.window

// Cursor shapes from hovered entities, ported from Bevy 0.20
// `bevy_picking/src/cursor.rs`: the window's `CursorIcon` follows the
// `EntityCursor` of the entity the mouse hovers (or its nearest ancestor with
// one), else `DefaultCursor`; `OverrideCursor` wins over both.

// EntityCursor is the cursor to show over an entity (Bevy's `EntityCursor`,
// a system shape or a custom image: here a `window.CursorIcon`).
pub struct EntityCursor {
pub:
	cursor window.CursorIcon = window.CursorIcon(window.SystemCursorIcon.default)
}

// DefaultCursor is the cursor shown over entities without one (Bevy's
// `DefaultCursor`).
pub struct DefaultCursor {
pub mut:
	cursor EntityCursor
}

// OverrideCursor forces a cursor everywhere while set (Bevy's
// `OverrideCursor`).
pub struct OverrideCursor {
pub mut:
	cursor ?EntityCursor
}

// eq_cursor_icon reports whether the window already shows this cursor.
pub fn (c EntityCursor) eq_cursor_icon(icon window.CursorIcon) bool {
	a := c.cursor
	b := icon
	if a is window.SystemCursorIcon && b is window.SystemCursorIcon {
		return a == b
	}
	if a is window.CustomCursorImage && b is window.CustomCursorImage {
		return a.handle == b.handle && a.flip_x == b.flip_x && a.flip_y == b.flip_y
			&& a.rect == b.rect && a.hotspot_x == b.hotspot_x && a.hotspot_y == b.hotspot_y
			&& a.texture_atlas == b.texture_atlas
	}
	return false
}

// CursorIconPlugin keeps window cursors in step with the hovered entities
// (Bevy's `CursorIconPlugin`).
pub struct CursorIconPlugin {}

// build adds the resources (unless present) and the system.
pub fn (p CursorIconPlugin) build(mut a app.App) {
	if !a.world().contains_resource[DefaultCursor]() {
		a.init_resource[DefaultCursor]()
		a.init_resource[OverrideCursor]()
	}
	a.add_systems(app.pre_update, ecs.system(UpdateCursor{}).in_set(pset(.last)))
}

// UpdateCursor is Bevy's `update_cursor`.
pub struct UpdateCursor {
mut:
	world ecs.WorldAccess
}

fn (mut s UpdateCursor) run() ! {
	mut w := s.world.get_mut()
	cursor := choose_cursor(w)
	wid := w.component_id[window.Window]() or { return }
	for win in w.entities_with_id(wid) {
		if prev := w.get[window.CursorIcon](win) {
			if cursor.eq_cursor_icon(*prev) {
				continue
			}
		}
		w.insert(win, cursor.cursor) or {}
	}
}

fn choose_cursor(w &ecs.World) EntityCursor {
	if o := w.get_resource[OverrideCursor]() {
		if c := o.cursor {
			return c
		}
	}
	if hm := w.get_resource[HoverMap]() {
		if h := hm.get(pointer_mouse) {
			for e in h.entities() {
				if c := w.get[EntityCursor](e) {
					if w.get[window.Window](e) == none {
						return *c
					}
				}
				for a in w.ancestors(e) {
					if c := w.get[EntityCursor](a) {
						if w.get[window.Window](a) == none {
							return *c
						}
					}
				}
			}
		}
	}
	d := w.get_resource[DefaultCursor]() or { return EntityCursor{} }
	return d.cursor
}
