module ui

import volery.pkg.math

// normalize_point maps physical pixels into the node's ±0.5 space (Bevy's
// `ComputedNode::normalize_point`).
fn test_normalize_point() {
	n := ComputedNode{
		size: math.vec2(200, 100)
	}
	t := UiGlobalTransform{
		affine: math.affine2_from_translation(math.vec2(300, 150))
	}
	p := n.normalize_point(&t, math.vec2(350, 125)) or { panic('none') }
	assert p == math.vec2(0.25, -0.25)
	corner := n.normalize_point(&t, math.vec2(200, 100)) or { panic('none') }
	assert corner == math.vec2(-0.5, -0.5)
	empty := ComputedNode{}
	assert empty.normalize_point(&t, math.vec2(0, 0)) == none
}
