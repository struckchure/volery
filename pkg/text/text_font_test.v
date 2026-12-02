module text

import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.math

// Ported from bevy_text text.rs tests.

fn test_flattening_single_font_source_returns_source() {
	source := family('Fira Mono')
	assert source.flatten() == [source]
}

fn test_flattening_lists_preserves_list_order() {
	list := [family('Fira Mono'), generic_family(.sans_serif), families('Garamond, Mona Sans')]
	assert font_list(list).flatten() == list
}

fn test_font_source_flatten_recursively_flattens_lists() {
	source := font_list([
		family('Fira Sans'),
		font_list([
			generic_family(.emoji),
			font_list([]),
			families('Mona Sans, Garamond'),
			font_list([generic_family(.fantasy), generic_family(.ui_monospace)]),
		]),
		family('Fira Mono'),
	])
	assert source.flatten() == [family('Fira Sans'), generic_family(.emoji),
		families('Mona Sans, Garamond'), generic_family(.fantasy), generic_family(.ui_monospace),
		family('Fira Mono')]
	assert source.is_recursive()
	assert !font_list([family('a')]).is_recursive()
}

fn test_empty_font_source_list_is_empty_and_resolves_to_empty_family_list() {
	list := font_list([])
	assert list.flatten().len == 0
	fonts := asset.Assets.new[Font]()
	assert list.resolve_font_family(&fonts)!.len == 0
}

fn test_singleton_font_source_list_resolves_handle_to_single_family() {
	mut fonts := asset.Assets.new[Font]()
	mut dummy := Font.from_bytes([]u8{})
	dummy.alias = 'Dummy Font'
	h := fonts.add(dummy)
	source := font_list([font(h)])
	assert source.resolve_font_family(&fonts)! == [FamilyName('Dummy Font')]
}

fn test_unloaded_handle_is_no_such_font() {
	mut fonts := asset.Assets.new[Font]()
	h := fonts.reserve()
	font(h).resolve_font_family(&fonts) or {
		assert err is TextError
		assert (err as TextError).kind == .no_such_font
		assert (err as TextError).is_retryable()
		return
	}
	assert false
}

fn test_css_family_lists_parse_names_and_generics() {
	assert parse_css_families('"Fira Sans", serif,  Mona   Sans ,ui-monospace') == [
		FamilyName('Fira Sans'),
		FamilyName(GenericFontFamily.serif),
		FamilyName('Mona Sans'),
		FamilyName(GenericFontFamily.ui_monospace),
	]
}

fn test_font_size_eval() {
	viewport := math.Vec2{800, 600}
	rem := RemSize{}
	assert FontSize.px(12).eval(viewport, rem) == 12
	assert FontSize.vw(10).eval(viewport, rem) == 80
	assert FontSize.vh(10).eval(viewport, rem) == 60
	assert FontSize.vmin(10).eval(viewport, rem) == 60
	assert FontSize.vmax(10).eval(viewport, rem) == 80
	assert FontSize.rem(1.5).eval(viewport, rem) == 30
	assert FontSize.rem(2).eval(viewport, RemSize{10}) == 20
	assert TextFont{}.font_size == FontSize.rem(1)
	assert FontSize.vh(4).mul(2) == FontSize.vh(8)
	assert FontSize.vw(1).uses_viewport()
	assert !FontSize.rem(1).uses_viewport()
}

fn test_font_weight_clamps() {
	assert FontWeight{0}.clamp() == font_weight_normal
	assert FontWeight{1200}.clamp().value == 1000
	assert font_weight_bold.clamp().value == 700
}

fn test_tags_round_trip() {
	assert tag('liga') == 0x6c696761
	assert tag_string(feature_tabular_figures) == 'tnum'
	f := FontFeatures{}.enable(feature_small_caps).set(feature_swash, 2)
	assert f.features == [FontFeature{feature_small_caps, 1}, FontFeature{feature_swash, 2}]
}

fn is_component_reference[T]() bool {
	$if T is ecs.ComponentReference {
		return true
	}
	return false
}

// FontSource keeps its fonts loaded only while the ECS sees it as a component
// reference, which needs the marker method (a missing marker compiles).
fn test_font_source_is_a_component_reference() {
	assert is_component_reference[FontSource]()
}
