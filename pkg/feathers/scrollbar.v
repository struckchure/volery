module feathers

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers scrollbar, ported from Bevy 0.20
// `bevy_feathers/src/controls/scrollbar.rs`.

// FeathersScrollbar marks a Feathers scrollbar (Bevy's `FeathersScrollbar`).
// The scrollbar's `ui_widgets.Scrollbar.target` is the entity whose
// `ui.ScrollPosition` is synchronized with the scrollbar.
pub struct FeathersScrollbar {
pub:
	auto_hide bool // hide the scrollbar while the content fits
}

// ScrollbarProps are the props of `scrollbar` (Bevy's
// `FeathersScrollbarProps`).
@[params]
pub struct ScrollbarProps {
pub:
	// target is the entity whose scroll position is synchronized with this
	// scrollbar.
	target ecs.Entity
	// orientation is whether this is a vertical or horizontal scrollbar.
	orientation ui_widgets.ControlOrientation = .vertical
	// auto_hide hides the scrollbar if the content fits.
	auto_hide bool = true
}

// FeathersScrollbarThumb marks the thumb of a Feathers scrollbar (Bevy's
// `FeathersScrollbarThumb`).
struct FeathersScrollbarThumb {}

// ScrollbarGutter is the padding at the right (vertical) or bottom
// (horizontal) reserved on a scrollbar's parent while the scrollbar is
// visible, reclaimed when the content fits (Bevy's `ScrollbarGutter`). Do not
// use it if the scrollbars are not embedded in their parent's right and
// bottom padding.
pub struct ScrollbarGutter {
pub:
	size ui.Val
}

// scrollbar spawns a scrollbar: a rounded track with a thumb child (Bevy's
// `FeathersScrollbar` scene). Callers usually add a `ui.Node` placing it
// (insert a new `ui.Node` with `border_radius` kept).
pub fn scrollbar(mut c ecs.Commands, props ScrollbarProps) ecs.EntityCommands {
	sb := c.spawn(ui.Node{
		border_radius: ui.border_radius_all(ui.px(3))
	})
		.insert(FeathersScrollbar{
			auto_hide: props.auto_hide
		})
		.insert(ui_widgets.Scrollbar{
			target:           props.target
			orientation:      props.orientation
			min_thumb_length: 8
		})
		.insert(ThemeBackgroundColor{tokens.scrollbar_bg})
	c.spawn(picking.Hovered{})
		.insert(ThemeBackgroundColor{tokens.scrollbar_thumb})
		.insert(ui_widgets.ScrollbarThumb{
			border_radius: ui.border_radius_all(ui.px(3))
		})
		.insert(FeathersScrollbarThumb{})
		.insert(pointer_cursor(.pointer))
		.insert(ecs.ChildOf{sb.id()})
	return sb
}

struct ScrollbarThumbChanged {
	hovered ecs.Changed[picking.Hovered]
	drag    ecs.Changed[ui_widgets.ScrollbarDragState]
}

struct ScrollbarThumbStyleItem {
	entity     ecs.Entity
	hovered    &picking.Hovered
	bg_color   &ThemeBackgroundColor
	drag_state &ui_widgets.ScrollbarDragState
	thumb      ecs.With[FeathersScrollbarThumb]
	changed    ecs.Or[ScrollbarThumbChanged]
}

// UpdateScrollbarThumbStyles highlights hovered or dragged thumbs (Bevy's
// `update_scrollbar_thumb_styles`).
struct UpdateScrollbarThumbStyles {
mut:
	q_thumbs ecs.Query[ScrollbarThumbStyleItem]
	commands ecs.Commands
}

fn (mut s UpdateScrollbarThumbStyles) run() ! {
	for it in s.q_thumbs.iter() {
		bg_token := if it.hovered.hovered || it.drag_state.dragging {
			tokens.scrollbar_thumb_hover
		} else {
			tokens.scrollbar_thumb
		}
		if bg_token != it.bg_color.token {
			s.commands.entity(it.entity).insert(ThemeBackgroundColor{bg_token})
		}
	}
}

struct FeathersScrollbarItem {
	entity    ecs.Entity
	feathers  &FeathersScrollbar
	scrollbar &ui_widgets.Scrollbar
	parent    ?&ecs.ChildOf
mut:
	visibility ecs.Mut[camera.Visibility]
}

struct ScrollAreaNodeItem {
	node &ui.ComputedNode
}

struct ScrollbarGutterItem {
	gutter &ScrollbarGutter
mut:
	node ecs.Mut[ui.Node]
}

// UpdateScrollbarVisibility hides auto-hiding scrollbars whose target's
// content fits, and reclaims the parent's `ScrollbarGutter` (Bevy's
// `update_scrollbar_visibility`).
struct UpdateScrollbarVisibility {
mut:
	q_scrollbars  ecs.Query[FeathersScrollbarItem]
	q_scroll_area ecs.Query[ScrollAreaNodeItem]
	q_gutters     ecs.Query[ScrollbarGutterItem]
}

fn (mut s UpdateScrollbarVisibility) run() ! {
	for mut it in s.q_scrollbars.iter_mut() {
		if !it.feathers.auto_hide {
			continue
		}
		area := s.q_scroll_area.get(it.scrollbar.target) or { continue }
		visible_x := area.node.size.x - area.node.scrollbar_size.x
		visible_y := area.node.size.y - area.node.scrollbar_size.y
		overflows := match it.scrollbar.orientation {
			.horizontal { area.node.content_size.x > (if visible_x > 0 { visible_x } else { 0 }) }
			.vertical { area.node.content_size.y > (if visible_y > 0 { visible_y } else { 0 }) }
		}
		target := if overflows { camera.Visibility.inherited } else { camera.Visibility.hidden }
		it.visibility.set_if_neq(target)
		parent := it.parent or { continue }
		mut g := s.q_gutters.get_mut(parent.parent) or { continue }
		padding := if overflows { g.gutter.size } else { ui.px(0) }
		match it.scrollbar.orientation {
			.vertical {
				if g.node.get().padding.right != padding {
					g.node.get_mut().padding.right = padding
				}
			}
			.horizontal {
				if g.node.get().padding.bottom != padding {
					g.node.get_mut().padding.bottom = padding
				}
			}
		}
	}
}

// ScrollbarPlugin adds the scrollbar style and visibility systems (Bevy's
// `ScrollbarPlugin`).
pub struct ScrollbarPlugin {}

// build adds the thumb styles in `PickingSystems.last` and the visibility
// after layout, before clipping.
pub fn (p ScrollbarPlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.system(UpdateScrollbarThumbStyles{}).in_set(ecs.set(picking.PickingSystems.last)))
	a.add_systems(app.post_update, ecs.system(UpdateScrollbarVisibility{}).after(ecs.set(ui.UiSystems.layout))
		.before(ecs.system_set[ui.UpdateClippingSystem]()))
}
