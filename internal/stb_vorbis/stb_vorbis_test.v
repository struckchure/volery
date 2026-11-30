module stb_vorbis

import math
import os

// Decodes assets/fixtures/audio/sine440.ogg (README there: command and
// reference statistics) and checks malformed input fails cleanly.

const fixture = os.join_path(@DIR, '..', '..', 'assets', 'fixtures', 'audio', 'sine440.ogg')

fn noscan(n uint) voidptr {
	return unsafe { malloc_noscan(int(n)) }
}

fn test_decodes_fixture() {
	d := decode(os.read_bytes(fixture)!, default_max_samples, noscan)!
	assert d.channels == 2
	assert d.sample_rate == 48000
	assert d.frames == 24000
	mut peak := f64(0)
	mut sum := f64(0)
	for i in 0 .. d.frames * d.channels {
		s := f64(unsafe { d.samples[i] })
		peak = math.max(peak, math.abs(s))
		sum += s * s
	}
	rms := math.sqrt(sum / f64(d.frames * d.channels))
	// A 0.5-amplitude sine: peak 0.5, RMS 0.5 / sqrt(2) = 0.3536 (lossy
	// encoding moves both a little).
	assert math.abs(peak - 0.5) < 0.02, 'peak ${peak}'
	assert math.abs(rms - 0.35355) < 0.01, 'rms ${rms}'
	// Both channels carry the same tone.
	for i in 0 .. d.frames {
		l := unsafe { d.samples[2 * i] }
		r := unsafe { d.samples[2 * i + 1] }
		assert math.abs(l - r) < 0.01
	}
}

fn test_empty_input_fails() {
	decode([]u8{}, default_max_samples, noscan) or {
		assert err.msg().contains('no data')
		return
	}
	assert false
}

fn test_garbage_fails_with_ogg_error() {
	decode([]u8{len: 4096, init: u8(index * 7)}, default_max_samples, noscan) or {
		e := err as DecodeError
		assert e.code > 0
		return
	}
	assert false
}

fn test_truncated_headers_fail() {
	b := os.read_bytes(fixture)!
	decode(b[..64], default_max_samples, noscan) or { return }
	assert false
}

fn test_truncated_body_decodes_a_prefix() {
	b := os.read_bytes(fixture)!
	d := decode(b[..b.len * 3 / 4], default_max_samples, noscan) or {
		// Either a clean error or a prefix is acceptable; never a crash.
		return
	}
	assert d.frames > 0 && d.frames < 24000
}

fn test_corrupt_body_is_bounded() {
	mut b := os.read_bytes(fixture)!
	for i := b.len / 2; i < b.len; i += 13 {
		b[i] ^= 0x5a
	}
	d := decode(b, default_max_samples, noscan) or { return }
	assert d.frames <= 24000 + 4096
}

fn test_sample_limit_is_enforced() {
	decode(os.read_bytes(fixture)!, 1000, noscan) or {
		assert err.msg().contains('sample limit')
		return
	}
	assert false
}

fn test_allocation_failure_is_an_error() {
	decode(os.read_bytes(fixture)!, default_max_samples, fn (n uint) voidptr {
		return unsafe { nil }
	}) or {
		assert err.msg().contains('out of memory')
		return
	}
	assert false
}
