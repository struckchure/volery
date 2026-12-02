module text

import volery.pkg.math

// default_rem_size_px is the default root font size (Bevy's
// `DEFAULT_REM_SIZE_PX`).
pub const default_rem_size_px = f32(20)

// SizeUnit is the unit of a `FontSize` (Bevy's `FontSize` variants).
pub enum SizeUnit {
	px   // logical pixels
	vw   // percent of the viewport width
	vh   // percent of the viewport height
	vmin // percent of the smaller viewport side
	vmax // percent of the larger viewport side
	rem  // multiples of `RemSize`
}

// FontSize is a font size with its unit (Bevy's `FontSize` enum as a value
// and a unit). The zero value is `Rem(1)`, `TextFont`'s default.
pub struct FontSize {
pub:
	unit  SizeUnit = .rem
	value f32      = 1
}

// FontSize.px returns a size in logical pixels.
pub fn FontSize.px(v f32) FontSize {
	return FontSize{.px, v}
}

// FontSize.vw returns a size in percent of the viewport width.
pub fn FontSize.vw(v f32) FontSize {
	return FontSize{.vw, v}
}

// FontSize.vh returns a size in percent of the viewport height.
pub fn FontSize.vh(v f32) FontSize {
	return FontSize{.vh, v}
}

// FontSize.vmin returns a size in percent of the smaller viewport side.
pub fn FontSize.vmin(v f32) FontSize {
	return FontSize{.vmin, v}
}

// FontSize.vmax returns a size in percent of the larger viewport side.
pub fn FontSize.vmax(v f32) FontSize {
	return FontSize{.vmax, v}
}

// FontSize.rem returns a size in multiples of the root size.
pub fn FontSize.rem(v f32) FontSize {
	return FontSize{.rem, v}
}

// eval returns the size in logical pixels for a viewport (logical pixels)
// and root size (Bevy's `FontSize::eval`).
pub fn (s FontSize) eval(logical_viewport_size math.Vec2, rem_size RemSize) f32 {
	return match s.unit {
		.px { s.value }
		.vw { logical_viewport_size.x * s.value / 100 }
		.vh { logical_viewport_size.y * s.value / 100 }
		.vmin { min_f32(logical_viewport_size.x, logical_viewport_size.y) * s.value / 100 }
		.vmax { max_f32(logical_viewport_size.x, logical_viewport_size.y) * s.value / 100 }
		.rem { rem_size.size * s.value }
	}
}

// mul scales the size, keeping its unit (Bevy's `FontSize * f32`).
pub fn (s FontSize) mul(k f32) FontSize {
	return FontSize{s.unit, s.value * k}
}

// uses_viewport reports whether the size depends on the viewport.
pub fn (s FontSize) uses_viewport() bool {
	return s.unit in [.vw, .vh, .vmin, .vmax]
}

// RemSize is the root font size in logical pixels that `Rem` sizes scale
// (Bevy's `RemSize` resource).
pub struct RemSize {
pub mut:
	size f32 = default_rem_size_px
}

// FontWeight is a CSS font weight, 1..1000 (Bevy's `FontWeight`).
pub struct FontWeight {
pub:
	value u16 = 400
}

pub const font_weight_thin = FontWeight{100}
pub const font_weight_extra_light = FontWeight{200}
pub const font_weight_light = FontWeight{300}
pub const font_weight_normal = FontWeight{400}
pub const font_weight_medium = FontWeight{500}
pub const font_weight_semibold = FontWeight{600}
pub const font_weight_bold = FontWeight{700}
pub const font_weight_extra_bold = FontWeight{800}
pub const font_weight_black = FontWeight{900}
pub const font_weight_extra_black = FontWeight{950}

// clamp maps 0 to the default weight and caps the weight at 1000.
pub fn (w FontWeight) clamp() FontWeight {
	if w.value == 0 {
		return font_weight_normal
	}
	return FontWeight{if w.value > 1000 { u16(1000) } else { w.value }}
}

// FontWidth is a font width as a ratio of normal (Bevy's `FontWidth`).
pub struct FontWidth {
pub:
	ratio f32 = 1
}

pub const font_width_ultra_condensed = FontWidth{0.5}
pub const font_width_extra_condensed = FontWidth{0.625}
pub const font_width_condensed = FontWidth{0.75}
pub const font_width_semi_condensed = FontWidth{0.875}
pub const font_width_normal = FontWidth{1}
pub const font_width_semi_expanded = FontWidth{1.125}
pub const font_width_expanded = FontWidth{1.25}
pub const font_width_extra_expanded = FontWidth{1.5}
pub const font_width_ultra_expanded = FontWidth{2}

// FontStyle is upright, italic or oblique (Bevy's `FontStyle`; the oblique
// angle is not modelled: an oblique face is matched like an italic one).
pub enum FontStyle {
	normal
	italic
	oblique
}

// FontSmoothing chooses glyph anti-aliasing (Bevy's `FontSmoothing`).
pub enum FontSmoothing {
	anti_aliased // the default
	none         // no anti-aliasing: alpha thresholded, nearest sampling, floored positions
}

// FontHinting turns outline hinting on or off (Bevy's `FontHinting`
// component). `Text2d` disables it; UI text enables it.
pub enum FontHinting {
	disabled
	enabled
}

// is_enabled reports whether hinting is on.
pub fn (h FontHinting) is_enabled() bool {
	return h == .enabled
}

// tag packs a four-character OpenType tag ('liga', 'wght').
pub fn tag(s string) u32 {
	mut t := u32(0)
	for i in 0 .. 4 {
		t = (t << 8) | u32(if i < s.len { s[i] } else { ` ` })
	}
	return t
}

// tag_string unpacks an OpenType tag.
pub fn tag_string(t u32) string {
	return [u8(t >> 24), u8(t >> 16), u8(t >> 8), u8(t)].bytestr()
}

// Feature tags (Bevy's `FontFeatureTag` constants).
pub const feature_standard_ligatures = tag('liga')
pub const feature_contextual_ligatures = tag('clig')
pub const feature_discretionary_ligatures = tag('dlig')
pub const feature_contextual_alternates = tag('calt')
pub const feature_stylistic_alternates = tag('salt')
pub const feature_small_caps = tag('smcp')
pub const feature_caps_to_small_caps = tag('c2sc')
pub const feature_swash = tag('swsh')
pub const feature_titling_alternates = tag('titl')
pub const feature_fractions = tag('frac')
pub const feature_ordinals = tag('ordn')
pub const feature_slashed_zero = tag('zero')
pub const feature_superscript = tag('sups')
pub const feature_subscript = tag('subs')
pub const feature_oldstyle_figures = tag('onum')
pub const feature_lining_figures = tag('lnum')
pub const feature_proportional_figures = tag('pnum')
pub const feature_tabular_figures = tag('tnum')

// Variation axis tags (Bevy's `FontVariationTag` constants).
pub const variation_weight = tag('wght')
pub const variation_width = tag('wdth')
pub const variation_slant = tag('slnt')
pub const variation_optical_size = tag('opsz')

// FontFeature sets one OpenType feature: 1 on, 0 off, n an alternate.
pub struct FontFeature {
pub:
	tag   u32
	value u32 = 1
}

// FontFeatures is a list of OpenType features (Bevy's `FontFeatures`).
pub struct FontFeatures {
pub:
	features []FontFeature
}

// enable returns the list with `feature_tag` turned on (Bevy's builder).
pub fn (f FontFeatures) enable(feature_tag u32) FontFeatures {
	return f.set(feature_tag, 1)
}

// set returns the list with `feature_tag` set to `value`.
pub fn (f FontFeatures) set(feature_tag u32, value u32) FontFeatures {
	mut out := f.features.clone()
	out << FontFeature{feature_tag, value}
	return FontFeatures{out}
}

// FontVariation sets one variable-font axis.
pub struct FontVariation {
pub:
	tag   u32
	value f32
}

// FontVariations is a list of variable-font axis values (Bevy's
// `FontVariations`).
pub struct FontVariations {
pub:
	variations []FontVariation
}

// set returns the list with `axis` set to `value`.
pub fn (v FontVariations) set(axis u32, value f32) FontVariations {
	mut out := v.variations.clone()
	out << FontVariation{axis, value}
	return FontVariations{out}
}

// TextFont is the font of a text block or span (Bevy's `TextFont`):
// source, size, weight, width, style, smoothing, features and variations.
// The default is the embedded font at `Rem(1)`.
pub struct TextFont {
pub mut:
	font            FontSource = FontSource(default_font_handle())
	font_size       FontSize
	weight          FontWeight
	width           FontWidth
	style           FontStyle
	font_smoothing  FontSmoothing
	font_features   FontFeatures
	font_variations FontVariations
}

// TextFont.from_font_size returns the default font at `size`.
pub fn TextFont.from_font_size(size FontSize) TextFont {
	return TextFont{
		font_size: size
	}
}

// TextFont.from_source returns the default size of `source` (Bevy's
// `TextFont::from(source)`).
pub fn TextFont.from_source(source FontSource) TextFont {
	return TextFont{
		font: source
	}
}

// with_font_size returns a copy at `size`.
pub fn (f TextFont) with_font_size(size FontSize) TextFont {
	return TextFont{
		...f
		font_size: size
	}
}

// with_font_smoothing returns a copy with `smoothing`.
pub fn (f TextFont) with_font_smoothing(smoothing FontSmoothing) TextFont {
	return TextFont{
		...f
		font_smoothing: smoothing
	}
}

// with_font_weight returns a copy with `weight`.
pub fn (f TextFont) with_font_weight(weight FontWeight) TextFont {
	return TextFont{
		...f
		weight: weight
	}
}

// with_family returns a copy using the family `name`.
pub fn (f TextFont) with_family(name string) TextFont {
	return TextFont{
		...f
		font: family(name)
	}
}

fn min_f32(a f32, b f32) f32 {
	return if a < b { a } else { b }
}

fn max_f32(a f32, b f32) f32 {
	return if a > b { a } else { b }
}
