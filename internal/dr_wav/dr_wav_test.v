module dr_wav

import math
import os

// Decodes assets/fixtures/audio/sine440.wav (README there: command and
// reference statistics), a float WAV built here, and checks malformed
// input fails cleanly.

const fixture = os.join_path(@DIR, '..', '..', 'assets', 'fixtures', 'audio', 'sine440.wav')

fn noscan(n uint) voidptr {
	return unsafe { malloc_noscan(int(n)) }
}

fn test_decodes_fixture() {
	b := os.read_bytes(fixture)!
	assert is_wav(b)
	d := decode(b, default_max_samples, noscan)!
	assert d.channels == 2
	assert d.sample_rate == 48000
	assert d.frames == 12000
	mut peak := f64(0)
	mut sum := f64(0)
	for i in 0 .. d.frames * d.channels {
		s := f64(unsafe { d.samples[i] })
		peak = math.max(peak, math.abs(s))
		sum += s * s
	}
	assert math.abs(peak - 0.5) < 1e-6, 'peak ${peak}'
	assert math.abs(math.sqrt(sum / f64(d.frames * d.channels)) - 0.353553) < 1e-6
	assert unsafe { d.samples[2] } == f32(943) / 32768
	assert unsafe { d.samples[3] } == f32(943) / 32768
}

// float_wav builds a mono 32-bit float WAV (format 3) of `samples`.
fn float_wav(samples []f32, rate int) []u8 {
	mut b := []u8{}
	data := samples.len * 4
	b << 'RIFF'.bytes()
	le32(mut b, u32(36 + data))
	b << 'WAVEfmt '.bytes()
	le32(mut b, 16)
	le16(mut b, 3) // IEEE float
	le16(mut b, 1)
	le32(mut b, u32(rate))
	le32(mut b, u32(rate * 4))
	le16(mut b, 4)
	le16(mut b, 32)
	b << 'data'.bytes()
	le32(mut b, u32(data))
	for s in samples {
		le32(mut b, math.f32_bits(s))
	}
	return b
}

fn le16(mut b []u8, v u16) {
	b << u8(v)
	b << u8(v >> 8)
}

fn le32(mut b []u8, v u32) {
	b << u8(v)
	b << u8(v >> 8)
	b << u8(v >> 16)
	b << u8(v >> 24)
}

fn test_decodes_float_wav_exactly() {
	want := [f32(0.25), -0.5, 1, -1, 0.125]
	d := decode(float_wav(want, 22050), default_max_samples, noscan)!
	assert d.channels == 1 && d.sample_rate == 22050 && d.frames == 5
	for i, x in want {
		assert unsafe { d.samples[i] } == x
	}
}

fn test_truncated_data_decodes_what_is_there() {
	b := float_wav([]f32{len: 100, init: 0.5}, 48000)
	d := decode(b[..44 + 40 * 4], default_max_samples, noscan)!
	assert d.frames == 40
}

fn test_empty_input_fails() {
	decode([]u8{}, default_max_samples, noscan) or {
		assert err.msg().contains('no data')
		return
	}
	assert false
}

fn test_garbage_fails() {
	g := []u8{len: 4096, init: u8(index * 7)}
	assert !is_wav(g)
	decode(g, default_max_samples, noscan) or {
		e := err as DecodeError
		assert e.code != 0
		return
	}
	assert false
}

fn test_header_without_data_fails() {
	b := float_wav([]f32{}, 48000)
	decode(b, default_max_samples, noscan) or { return }
	assert false
}

fn test_sample_limit() {
	b := float_wav([]f32{len: 100}, 48000)
	decode(b, 99, noscan) or {
		assert err.msg().contains('limit')
		return
	}
	assert false
}

fn test_allocation_failure() {
	b := float_wav([]f32{len: 10}, 48000)
	decode(b, default_max_samples, fn (n uint) voidptr {
		return unsafe { nil }
	}) or {
		assert err.msg().contains('out of memory')
		return
	}
	assert false
}
