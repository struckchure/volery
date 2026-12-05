module ui

import volery.pkg.math
import volery.pkg.text
import volery.pkg.ui.layout

// Content measurement, ported from Bevy 0.20 `bevy_ui/src/measurement.rs`.

// MeasureArgs are the inputs of a leaf measurement, in physical pixels. Known
// sizes and definite available space are `none` when unknown.
pub struct MeasureArgs {
pub:
	known_width      ?f32
	known_height     ?f32
	available_width  layout.AvailableSpace
	available_height layout.AvailableSpace
}

// MeasureFn measures a node's content (Bevy's `Measure` trait).
pub type MeasureFn = fn (args MeasureArgs) math.Vec2

// NodeMeasureKind is the kind of a `NodeMeasure`.
pub enum NodeMeasureKind {
	fixed
	custom
	text
}

// NodeMeasure sizes a leaf node from its content (Bevy's `NodeMeasure`, an enum
// with `Fixed`, `Text`, `Image` and `Custom`). Text is its own kind, as in Bevy,
// so a changed text makes no closure; other measures plug in as `custom`
// functions.
pub struct NodeMeasure {
pub:
	kind NodeMeasureKind
	size math.Vec2
	func MeasureFn = unsafe { nil }
	// text_info and text_buf are a `text` measure's sizes and its own copy of
	// the block (Bevy's `TextMeasure`).
	text_info text.TextMeasureInfo
	text_buf  &text.ComputedTextBlock = unsafe { nil }
}

// fixed_measure returns a measure of a constant size (Bevy's `FixedMeasure`).
pub fn fixed_measure(size math.Vec2) NodeMeasure {
	return NodeMeasure{
		kind: .fixed
		size: size
	}
}

// custom_measure returns a measure calling `f`.
pub fn custom_measure(f MeasureFn) NodeMeasure {
	return NodeMeasure{
		kind: .custom
		func: f
	}
}

// measure measures the content.
pub fn (m &NodeMeasure) measure(args MeasureArgs) math.Vec2 {
	return match m.kind {
		.fixed { m.size }
		.custom { m.func(args) }
		.text { text_measure_size(m.text_info, m.text_buf, args) }
	}
}

// ContentSize holds the measure of a leaf node's content (Bevy's `ContentSize`).
// Setting it marks the node for relayout.
pub struct ContentSize {
pub mut:
	measure ?NodeMeasure
}

// content_size_fixed returns a content size of a constant size (physical pixels).
pub fn content_size_fixed(width f32, height f32) ContentSize {
	return ContentSize{
		measure: fixed_measure(math.vec2(width, height))
	}
}

// set replaces the measure.
pub fn (mut c ContentSize) set(m NodeMeasure) {
	c.measure = m
}
