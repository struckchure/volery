module ops

// Edge cases where Rust's std and C differ, or where Bevy relies on a
// specific behaviour.

fn test_rem_euclid_is_never_negative() {
	assert rem_euclid(7, 4) == 3
	assert rem_euclid(-7, 4) == 1
	assert rem_euclid(7, -4) == 3
	assert rem_euclid(-7, -4) == 1
}

fn test_fract_keeps_the_sign_like_rust() {
	assert fract(2.75) == 0.75
	assert fract(-2.75) == -0.75
}

fn test_round_half_away_from_zero() {
	assert round(2.5) == 3
	assert round(-2.5) == -3
	assert round(0.49999997) == 0
}

fn test_sin_cos_and_pow_helpers() {
	s, c := sin_cos(0)
	assert s == 0 && c == 1
	assert squared(3) == 9 && cubed(-2) == -8
	assert copysign(3, -0.0) == -3
	assert abs(-0.5) == 0.5
}
