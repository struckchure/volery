module color

// Bevy's `palettes::basic` colours used below (the palettes come with T13b).
const basic_red = srgba_rgb(1.0, 0.0, 0.0)
const basic_blue = srgba_rgb(0.0, 0.0, 1.0)

// Bevy color_range.rs:28 `test_color_range`.
fn test_color_range() {
	range := color_range(basic_red, basic_blue)
	assert range.at(-0.5) == basic_red
	assert range.at(0.0) == basic_red
	assert range.at(0.5) == srgba_new(0.5, 0.0, 0.5, 1.0)
	assert range.at(1.0) == basic_blue
	assert range.at(1.5) == basic_blue

	lred := basic_red.to_linear_rgba()
	lblue := basic_blue.to_linear_rgba()

	lrange := color_range(lred, lblue)
	assert lrange.at(-0.5) == lred
	assert lrange.at(0.0) == lred
	assert lrange.at(0.5) == linear_rgba_new(0.5, 0.0, 0.5, 1.0)
	assert lrange.at(1.0) == lblue
	assert lrange.at(1.5) == lblue
}

// --- our own ------------------------------------------------------------------

// A range of `Color` mixes in the start colour's space; a range of a hue
// space goes the short way round.
fn test_color_range_color_and_hue() {
	r := color_range(hsl(350.0, 1.0, 0.5), Color(hsla_hsl(10.0, 1.0, 0.5)))
	mid := r.at(0.5)
	if mid is Hsla {
		assert_approx_eq(mid.hue, 0.0, 0.001)
	} else {
		assert false, 'expected Hsla, got ${mid}'
	}
	h := color_range(hsla_hsl(350.0, 1.0, 0.5), hsla_hsl(10.0, 1.0, 0.5))
	assert_approx_eq(h.at(0.25).hue, 355.0, 0.001)
}
