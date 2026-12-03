module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input_focus
import volery.pkg.ui
import volery.pkg.ui_widgets

// Focus outlines, ported from Bevy 0.20 `bevy_feathers/src/focus.rs`.

// FocusIndicator shows a focus outline on this entity when it or an
// ancestor is focused (Bevy's `FocusIndicator`).
pub struct FocusIndicator {}

// FocusWithinIndicator shows a focus outline on this entity when it or a
// descendant is focused (Bevy's `FocusWithinIndicator`).
pub struct FocusWithinIndicator {}

struct FocusIndicatorItem {
	entity ecs.Entity
	_      ecs.With[FocusIndicator]
}

struct FocusWithinIndicatorItem {
	entity ecs.Entity
	_      ecs.With[FocusWithinIndicator]
}

// ManageFocusIndicators adds and removes the outlines (Bevy's
// `manage_focus_indicators`). It reads the hierarchy through the world.
struct ManageFocusIndicators {
	input_focus         ecs.Res[input_focus.InputFocus]
	input_focus_visible ecs.Res[input_focus.InputFocusVisible]
	theme               ecs.Res[UiTheme]
	world               ecs.WorldAccess
mut:
	commands            ecs.Commands
	q_indicators        ecs.Query[FocusIndicatorItem]
	q_within_indicators ecs.Query[FocusWithinIndicatorItem]
}

fn (mut s ManageFocusIndicators) run() ! {
	if !s.input_focus.is_changed() && !s.input_focus_visible.is_changed() && !s.theme.is_changed() {
		return
	}
	w := s.world.get()
	outline := ui.Outline{
		color:  theme_color(s.theme.get(), tokens.focus_ring, none)
		width:  ui.px(2)
		offset: ui.px(2)
	}
	mut visited := map[u64]bool{}
	if focus := s.input_focus.get().get() {
		if s.input_focus_visible.get().visible {
			// Look for focus in descendants
			mut below := w.descendants(focus)
			below << focus
			for e in below {
				if s.q_indicators.contains(e) {
					s.commands.entity(e).insert(outline)
					visited[e.to_bits()] = true
				}
			}
			// Look for focus in ancestors
			mut above := w.ancestors(focus)
			above << focus
			for e in above {
				if s.q_within_indicators.contains(e) {
					s.commands.entity(e).insert(outline)
					visited[e.to_bits()] = true
				}
			}
		}
	}
	for it in s.q_indicators.iter() {
		if it.entity.to_bits() !in visited {
			s.commands.entity(it.entity).remove[ui.Outline]()
		}
	}
	for it in s.q_within_indicators.iter() {
		if it.entity.to_bits() !in visited {
			s.commands.entity(it.entity).remove[ui.Outline]()
		}
	}
}

// FocusOutlinesPlugin adds the focus outline system (Bevy's
// `FocusOutlinesPlugin`).
pub struct FocusOutlinesPlugin {}

// build adds `ManageFocusIndicators` after the menu focus, in
// `UiSystems.content`.
pub fn (p FocusOutlinesPlugin) build(mut a app.App) {
	a.add_systems(app.post_update, ecs.system(ManageFocusIndicators{}).after(ecs.set(ui_widgets.MenuFocusSystem{}))
		.in_set(ecs.set(ui.UiSystems.content)))
}
