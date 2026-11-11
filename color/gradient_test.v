module color

import volery.curve

// Bevy color_gradient.rs:82 `test_color_curve` (basic::LIME and WHITE are
// Bevy's `palettes::basic`, which come with T13b).
fn test_color_curve() {
	if _ := color_curve([srgba_rgb(1.0, 0.0, 0.0)]) {
		assert false, 'one colour must not make a curve'
	}

	gradient := [srgba_rgb(1.0, 0.0, 0.0), srgba_rgb(0.0, 1.0, 0.0), srgba_rgb(0.0, 0.0, 1.0)]
	c := color_curve(gradient)!

	assert c.domain() == curve.interval(0.0, 2.0)!

	white := srgba_rgb(1.0, 1.0, 1.0)
	brighter := curve.map(c, fn [white] (s Srgba) Srgba {
		return s.mix(white, 0.5)
	})

	cases := [
		CurveCase{-0.1, false, [f32(0), 0, 0, 0]!},
		CurveCase{0.0, true, [f32(1.0), 0.5, 0.5, 1.0]!},
		CurveCase{0.5, true, [f32(0.75), 0.75, 0.5, 1.0]!},
		CurveCase{1.0, true, [f32(0.5), 1.0, 0.5, 1.0]!},
		CurveCase{1.5, true, [f32(0.5), 0.75, 0.75, 1.0]!},
		CurveCase{2.0, true, [f32(0.5), 0.5, 1.0, 1.0]!},
		CurveCase{2.1, false, [f32(0), 0, 0, 0]!},
	]
	for case in cases {
		got := curve.sample[Srgba](brighter, case.t)
		if case.some {
			want := srgba_new(case.rgba[0], case.rgba[1], case.rgba[2], case.rgba[3])
			assert got or { srgba_none } == want, 't = ${case.t}'
			assert got != none
		} else {
			assert got == none, 't = ${case.t}'
		}
	}
}

struct CurveCase {
	t    f32
	some bool
	rgba [4]f32
}

// --- our own ------------------------------------------------------------------

// Bevy's doc example on `ColorCurve::new`, and the error kinds and messages.
fn test_color_curve_errors_and_domain() {
	if _ := color_curve([]Srgba{}) {
		assert false
	} else {
		e := err as EvenCoreError
		assert e.kind == .not_enough_samples
		assert e.samples == 0
		assert e.msg() == 'Need at least two samples to create an EvenCore, but 0 were provided'
	}
	if _ := color_curve([srgba_red]) {
		assert false
	} else {
		assert (err as EvenCoreError).samples == 1
	}
	g := color_curve([srgba_red, srgba_rgb(0.0, 1.0, 0.0), srgba_blue])!
	assert g.domain() == curve.interval(0.0, 2.0)!
	assert EvenCoreError{
		kind: .unbounded_domain
	}.msg() == 'Cannot create an EvenCore over an unbounded domain'
}

// Sampling clamps to the end colours, hits each colour exactly at its index
// and mixes in the colours' own space (here Oklaba, component-wise).
fn test_color_curve_sampling() {
	cols := [oklaba_lab(0.0, 0.0, 0.0), oklaba_lab(1.0, 0.2, -0.2), oklaba_lab(0.5, 0.0, 0.4)]
	c := color_curve(cols)!
	assert c.sample_clamped(-3.0) == cols[0]
	assert c.sample_clamped(9.0) == cols[2]
	assert c.sample_unchecked(1.0) == cols[1]
	assert c.sample_clamped(2.0) == cols[2]
	assert c.sample_clamped(0.5) == cols[0].mix(cols[1], 0.5)
	assert c.sample_clamped(1.25) == cols[1].mix(cols[2], 0.25)
	assert curve.sample_clamped[Oklaba](c, 0.5) == cols[0].mix(cols[1], 0.5)
}
