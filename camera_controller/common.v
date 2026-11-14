// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module camera_controller

import math as stdmath

const pitch_limit = stdmath.pi / 2 - 0.000001

fn valid_number(value f64) ! {
	if !(value >= -1.7976931348623157e308 && value <= 1.7976931348623157e308) {
		return error('camera controller values must be finite')
	}
}

fn valid_dt(dt f64) ! {
	valid_number(dt)!
	if dt < 0 {
		return error('camera controller delta time must be non-negative')
	}
}

fn clamp(value f64, low f64, high f64) f64 {
	return if value < low {
		low
	} else if value > high {
		high
	} else {
		value
	}
}

fn wrap_angle(value f64) f64 {
	return stdmath.atan2(stdmath.sin(value), stdmath.cos(value))
}
