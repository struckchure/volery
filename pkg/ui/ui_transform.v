module ui

import volery.pkg.ecs
import volery.pkg.math

// UI transforms, ported from Bevy 0.20 `bevy_ui/src/ui_transform.rs`.

// UiTransform offsets, scales and rotates a node about its centre without affecting
// layout. `rotation` is in radians (Bevy's `Rot2`).
pub struct UiTransform {
pub mut:
	translation Val2
	scale       math.Vec2 = math.vec2(1, 1)
	rotation    f32
}

// required returns the components a UI transform requires.
pub fn (t UiTransform) required() []ecs.Required {
	return [ecs.require(UiGlobalTransform{})]
}

// compute_affine resolves the transform against the node size (physical pixels).
pub fn (t &UiTransform) compute_affine(scale_factor f32, base_size math.Vec2, target_size math.Vec2, em_size f32, rem_size f32) math.Affine2 {
	m := math.mat2_from_angle(t.rotation) * math.mat2_from_diagonal(t.scale)
	return math.affine2_from_mat2_translation(m, t.translation.resolve(scale_factor, base_size,
		target_size, em_size, rem_size))
}

// UiGlobalTransform maps a node's local space (origin at its centre) to the render
// target, in physical pixels (Bevy's `UiGlobalTransform`).
pub struct UiGlobalTransform {
pub mut:
	affine math.Affine2 = math.affine2_identity
}

// try_inverse returns the inverse, or `none` when the transform is singular.
pub fn (g &UiGlobalTransform) try_inverse() ?math.Affine2 {
	m := g.affine.matrix2
	det := m.x_axis.x * m.y_axis.y - m.y_axis.x * m.x_axis.y
	if det == 0 || det != det {
		return none
	}
	return g.affine.inverse()
}

// translation is the node's centre on the render target.
pub fn (g &UiGlobalTransform) translation() math.Vec2 {
	return g.affine.translation
}
