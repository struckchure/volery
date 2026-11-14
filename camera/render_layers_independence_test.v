module camera

fn test_render_layer_bits_do_not_mutate_the_source() {
	layers := RenderLayers.layer(130)
	mut bits := layers.bits()
	bits[2] = 0
	assert layers.iter() == [130]
}

fn test_render_layer_equality_ignores_trailing_empty_blocks() {
	empty := RenderLayers.none()
	padded_empty := RenderLayers.layer(130).without(130)
	assert empty == padded_empty
	assert RenderLayers.layer(2).union(padded_empty) == RenderLayers.layer(2)
}
