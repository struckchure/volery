module ui

import volery.pkg.asset
import volery.pkg.color
import volery.pkg.image
import volery.pkg.math
import volery.pkg.sprite

// Components drawn by `volery.pkg.ui_render`, ported from Bevy 0.20 `bevy_ui`
// (`ui_node.rs` box shadows, `gradients.rs`, `widget/image.rs`).

// ShadowStyle is one box shadow (Bevy's `ShadowStyle`).
pub struct ShadowStyle {
pub mut:
	color         color.Color = color.color_black
	x_offset      Val         = percent(20)
	y_offset      Val         = percent(20)
	spread_radius Val         = val_zero
	blur_radius   Val         = percent(10)
}

// BoxShadow draws shadows behind a node (Bevy's `BoxShadow`).
pub struct BoxShadow {
pub mut:
	shadows []ShadowStyle
}

// box_shadow returns a single shadow.
pub fn box_shadow(c color.Color, x_offset Val, y_offset Val, spread_radius Val, blur_radius Val) BoxShadow {
	return BoxShadow{[
		ShadowStyle{c, x_offset, y_offset, spread_radius, blur_radius},
	]}
}

// InterpolationColorSpace is the colour space gradient stops mix in.
pub enum InterpolationColorSpace {
	oklaba
	linear_rgba
}

// ColorStop is a gradient colour at a position along the gradient line (`auto`
// positions are spread evenly between their neighbours).
pub struct ColorStop {
pub mut:
	color color.Color
	point Val = val_auto
}

// color_stop returns a stop at `point`.
pub fn color_stop(c color.Color, point Val) ColorStop {
	return ColorStop{c, point}
}

// AngularColorStop is a conic gradient colour at an angle in radians (`none` =
// spread evenly).
pub struct AngularColorStop {
pub mut:
	color color.Color
	angle ?f32
}

// LinearGradient fades along a line at `angle` radians (0 = upwards, clockwise).
pub struct LinearGradient {
pub mut:
	color_space InterpolationColorSpace
	angle       f32
	stops       []ColorStop
}

// RadialGradientShape is the size of a radial gradient's ending shape.
pub enum RadialGradientShape {
	closest_side
	farthest_side
	closest_corner
	farthest_corner
}

// RadialGradient fades outwards from `position` (relative to the node's top left).
pub struct RadialGradient {
pub mut:
	color_space InterpolationColorSpace
	position    Val2                = Val2{percent(50), percent(50)}
	shape       RadialGradientShape = .closest_corner
	stops       []ColorStop
}

// ConicGradient sweeps around `position` starting at `start` radians.
pub struct ConicGradient {
pub mut:
	color_space InterpolationColorSpace
	start       f32
	position    Val2 = Val2{percent(50), percent(50)}
	stops       []AngularColorStop
}

// Gradient is a linear, radial or conic gradient.
pub type Gradient = ConicGradient | LinearGradient | RadialGradient

// BackgroundGradient fills a node's padding box with gradients.
pub struct BackgroundGradient {
pub mut:
	gradients []Gradient
}

// BorderGradient paints a node's border with gradients.
pub struct BorderGradient {
pub mut:
	gradients []Gradient
}

// NodeImageModeKind is how an image fills its node.
pub enum NodeImageModeKind {
	auto
	stretch
	sliced
	tiled
}

// NodeImageMode is Bevy's `NodeImageMode`: keep aspect (`auto`), stretch, nine-slice
// (`slicer`) or tile (`tile_x`, `tile_y`, `stretch_value`).
pub struct NodeImageMode {
pub mut:
	kind          NodeImageModeKind
	slicer        sprite.TextureSlicer
	tile_x        bool
	tile_y        bool
	stretch_value f32 = 1
}

// ImageNode draws an image in a node (Bevy's `ImageNode`). `rect` selects a part
// of the image in pixels.
pub struct ImageNode {
pub mut:
	image      asset.Handle[image.Image]
	color      color.Color = color.color_white
	flip_x     bool
	flip_y     bool
	rect       ?math.Rect
	image_mode NodeImageMode
	visual_box VisualBox = .content_box
}
