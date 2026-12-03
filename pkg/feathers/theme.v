module feathers

import volery.pkg.app
import volery.pkg.color
import volery.pkg.color.palettes.basic
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.log as vlog
import volery.pkg.text
import volery.pkg.ui

// A framework for theming, ported from Bevy 0.20 `bevy_feathers/src/theme.rs`.
// Theme tokens map to semantic tokens, and semantic tokens (per surface
// level) to colours; components such as `ThemeBackgroundColor` hold a token
// and keep the entity's colour in step with `UiTheme`.
//
// Differences from Bevy: the property maps are keyed by token name (V maps
// take string keys) and `semantic_overrides` by `int(SurfaceLevel)`; the
// token types live in `feathers.tokens`.

const feathers_log = vlog.target('volery.feathers')

// SurfaceLevel is the kind of surface a widget sits on, for colour
// assignments (Bevy's `SurfaceLevel`).
pub enum SurfaceLevel {
	base     // the base layer: window and pane header
	higher   // a raised layer: pane and subpane bodies
	highest  // the highest level: groups and subpane headers
	floating // an overlay such as a dialog or menu
}

// ThemeContext is placed on a container and propagates to its children, to
// adjust colour assignments to the background (Bevy's `ThemeContext`).
pub struct ThemeContext {
pub:
	level SurfaceLevel
}

// ThemeProps are the properties of a theme (Bevy's `ThemeProps`).
pub struct ThemeProps {
pub mut:
	// token_assignments maps design token names to semantic token names.
	token_assignments map[string]string
	// semantic_base maps semantic token names to colours.
	semantic_base map[string]color.Color
	// semantic_overrides maps `int(SurfaceLevel)` to semantic colours that
	// replace the base ones on that surface.
	semantic_overrides map[int]map[string]color.Color
}

// ThemeProps.new_non_contextual builds a theme without contextual theming:
// each token is its own semantic token (Bevy's `new_non_contextual`).
pub fn ThemeProps.new_non_contextual(init map[string]color.Color) ThemeProps {
	mut p := ThemeProps{}
	for name, c in init {
		p.token_assignments[name] = name
		p.semantic_base[name] = c
	}
	return p
}

// color looks up a token's colour on the base surface (Bevy's `color`).
pub fn (p &ThemeProps) color(token tokens.ThemeToken) color.Color {
	return p.context_color(token, .base)
}

// context_color looks up a token's colour on a surface, falling back to the
// base map; an unknown token logs a warning once and returns fuchsia (Bevy's
// `context_color`).
pub fn (p &ThemeProps) context_color(token tokens.ThemeToken, context SurfaceLevel) color.Color {
	semantic := p.token_assignments[token.name] or {
		feathers_log.warn_once('Theme color ${token.name} not found.')
		return color.Color(basic.fuchsia)
	}
	if overrides := p.semantic_overrides[int(context)] {
		if c := overrides[semantic] {
			return c
		}
	}
	if c := p.semantic_base[semantic] {
		return c
	}
	feathers_log.warn_once('Theme semantic color SemanticToken("${semantic}") not found.')
	return color.Color(basic.fuchsia)
}

// UiTheme is the current theme; replacing it changes the theme (Bevy's
// `UiTheme`).
pub struct UiTheme {
pub mut:
	props ThemeProps
}

// color looks up a token's colour on the base surface.
pub fn (t &UiTheme) color(token tokens.ThemeToken) color.Color {
	return t.props.context_color(token, .base)
}

// context_color looks up a token's colour on a surface.
pub fn (t &UiTheme) context_color(token tokens.ThemeToken, context SurfaceLevel) color.Color {
	return t.props.context_color(token, context)
}

// theme_color is `context_color` as a plain function, for systems that hold
// the theme through a resource parameter (pinned compiler bug: a method
// called on a generic accessor's result from another module may not be
// emitted).
fn theme_color(t &UiTheme, token tokens.ThemeToken, ctx ?&ThemeContext) color.Color {
	level := if c := ctx { c.level } else { SurfaceLevel.base }
	return t.props.context_color(token, level)
}

// ThemeBackgroundColor sets the entity's background colour from a theme
// token (Bevy's `ThemeBackgroundColor`).
pub struct ThemeBackgroundColor {
pub:
	token tokens.ThemeToken
}

// required adds `BackgroundColor`.
pub fn (t ThemeBackgroundColor) required() []ecs.Required {
	return [ecs.require(ui.BackgroundColor{})]
}

// ThemeBorderColor sets every side of the entity's border colour from a
// theme token (Bevy's `ThemeBorderColor`).
pub struct ThemeBorderColor {
pub:
	token tokens.ThemeToken
}

// required adds `BorderColor`.
pub fn (t ThemeBorderColor) required() []ecs.Required {
	return [ecs.require(ui.BorderColor{})]
}

// InheritableThemeTextColor sets the text colour inherited by the entity's
// `ThemedText` descendants (Bevy's `InheritableThemeTextColor`).
pub struct InheritableThemeTextColor {
pub:
	token tokens.ThemeToken
}

// required adds `ThemedText` and `PropagateOver[TextColor]`.
pub fn (t InheritableThemeTextColor) required() []ecs.Required {
	return [ecs.require(ThemedText{}), ecs.require(app.PropagateOver[text.TextColor]{})]
}

// ThemeTextColor sets the colour of a text span directly, without
// inheritance (Bevy's `ThemeTextColor`).
pub struct ThemeTextColor {
pub:
	token tokens.ThemeToken
}

// required adds `ThemedText` and `PropagateOver[TextColor]`.
pub fn (t ThemeTextColor) required() []ecs.Required {
	return [ecs.require(ThemedText{}), ecs.require(app.PropagateOver[text.TextColor]{})]
}

// ThemedText marks a text entity that inherits text styles (Bevy's
// `ThemedText`).
pub struct ThemedText {}

struct ThemeBgItem {
	token &ThemeBackgroundColor
	ctx   ?&ThemeContext
mut:
	bg ecs.Mut[ui.BackgroundColor]
}

struct ThemeBorderItem {
	token &ThemeBorderColor
	ctx   ?&ThemeContext
mut:
	border ecs.Mut[ui.BorderColor]
}

struct ThemeTextItem {
	token &ThemeTextColor
	ctx   ?&ThemeContext
mut:
	color ecs.Mut[text.TextColor]
}

struct ContextChangedItem {
	entity ecs.Entity
	_      ecs.Changed[ThemeContext]
}

// UpdateTheme recolours every themed entity when the theme changes, and
// those whose `ThemeContext` changed (Bevy's `update_theme`).
struct UpdateTheme {
	theme ecs.Res[UiTheme]
mut:
	q_background      ecs.Query[ThemeBgItem]
	q_border          ecs.Query[ThemeBorderItem]
	q_text_color      ecs.Query[ThemeTextItem]
	q_context_changed ecs.Query[ContextChangedItem]
}

fn set_bg(mut it ThemeBgItem, th &UiTheme) {
	c := theme_color(th, it.token.token, it.ctx)
	if it.bg.get().color != c {
		it.bg.get_mut().color = c
	}
}

fn set_border(mut it ThemeBorderItem, th &UiTheme) {
	c := theme_color(th, it.token.token, it.ctx)
	if it.border.get().top != c || it.border.get().left != c || it.border.get().right != c
		|| it.border.get().bottom != c {
		mut b := it.border.get_mut()
		unsafe {
			*b = ui.border_color_all(c)
		}
	}
}

fn set_text_color(mut it ThemeTextItem, th &UiTheme) {
	c := theme_color(th, it.token.token, it.ctx)
	if it.color.get().color != c {
		it.color.get_mut().color = c
	}
}

fn (mut s UpdateTheme) run() ! {
	th := s.theme.get()
	if s.theme.is_changed() {
		for mut it in s.q_background.iter_mut() {
			set_bg(mut it, th)
		}
		for mut it in s.q_border.iter_mut() {
			set_border(mut it, th)
		}
		for mut it in s.q_text_color.iter_mut() {
			set_text_color(mut it, th)
		}
	}
	// Because propagation happens after observers run, do a fix-up pass.
	for ch in s.q_context_changed.iter() {
		if mut it := s.q_background.get_mut(ch.entity) {
			set_bg(mut it, th)
		}
		if mut it := s.q_border.get_mut(ch.entity) {
			set_border(mut it, th)
		}
		if mut it := s.q_text_color.get_mut(ch.entity) {
			set_text_color(mut it, th)
		}
	}
}

// OnChangedBackground applies a newly inserted `ThemeBackgroundColor` (Bevy's
// `on_changed_background`).
struct OnChangedBackground {
	theme ecs.Res[UiTheme]
mut:
	ev           ecs.On[ecs.Insert[ThemeBackgroundColor]]
	q_background ecs.Query[ThemeBgItem]
}

fn (mut o OnChangedBackground) run() ! {
	if mut it := o.q_background.get_mut(o.ev.entity()) {
		set_bg(mut it, o.theme.get())
	}
}

// OnChangedBorder applies a newly inserted `ThemeBorderColor` (Bevy's
// `on_changed_border`).
struct OnChangedBorder {
	theme ecs.Res[UiTheme]
mut:
	ev       ecs.On[ecs.Insert[ThemeBorderColor]]
	q_border ecs.Query[ThemeBorderItem]
}

fn (mut o OnChangedBorder) run() ! {
	if mut it := o.q_border.get_mut(o.ev.entity()) {
		set_border(mut it, o.theme.get())
	}
}

// OnChangedTextColor applies a newly inserted `ThemeTextColor` (Bevy's
// `on_changed_text_color`).
struct OnChangedTextColor {
	theme ecs.Res[UiTheme]
mut:
	ev     ecs.On[ecs.Insert[ThemeTextColor]]
	q_span ecs.Query[ThemeTextItem]
}

fn (mut o OnChangedTextColor) run() ! {
	if mut it := o.q_span.get_mut(o.ev.entity()) {
		set_text_color(mut it, o.theme.get())
	}
}

struct FontColorItem {
	token &InheritableThemeTextColor
	ctx   ?&ThemeContext
}

// OnChangedFontColor propagates the colour of a newly inserted
// `InheritableThemeTextColor` to the participating text below (Bevy's
// `on_changed_font_color`).
struct OnChangedFontColor {
	theme ecs.Res[UiTheme]
mut:
	ev         ecs.On[ecs.Insert[InheritableThemeTextColor]]
	font_color ecs.Query[FontColorItem]
	commands   ecs.Commands
}

fn (mut o OnChangedFontColor) run() ! {
	e := o.ev.entity()
	it := o.font_color.get(e) or { return }
	c := theme_color(o.theme.get(), it.token.token, it.ctx)
	o.commands.entity(e).insert(app.Propagate[text.TextColor]{text.TextColor{c}})
}
