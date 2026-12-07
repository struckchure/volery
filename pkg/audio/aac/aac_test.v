module aac

import math
import os
import encoding.binary

// Fixtures (testdata/): a 0.4 s stereo 44.1 kHz tone mix with clicks every
// 100 ms (so the encoder switches to short windows) and a mono 22.05 kHz
// one, encoded by macOS `afconvert` (Apple's AAC-LC encoder) as M4A
// (128 kbit/s) and ADTS (64 kbit/s), and afconvert's own decodes of those
// files as 16-bit WAV references.

fn fixture(name string) []u8 {
	return os.read_bytes(os.join_path(os.dir(@FILE), 'testdata', name)) or { panic(err) }
}

struct Wav {
	channels int
	rate     int
	samples  []f32
}

// read_wav reads a 16-bit PCM WAV (afconvert's output).
fn read_wav(b []u8) Wav {
	mut p := 12
	mut channels := 0
	mut rate := 0
	for p + 8 <= b.len {
		id := b[p..p + 4].bytestr()
		size := int(binary.little_endian_u32_at(b, p + 4))
		if id == 'fmt ' {
			channels = int(binary.little_endian_u16_at(b, p + 10))
			rate = int(binary.little_endian_u32_at(b, p + 12))
		} else if id == 'data' {
			mut s := []f32{len: size / 2}
			for i in 0 .. s.len {
				s[i] = f32(i16(binary.little_endian_u16_at(b, p + 8 + i * 2))) / 32768.0
			}
			return Wav{channels, rate, s}
		}
		p += 8 + size + (size & 1)
	}
	panic('no data chunk')
}

// snr_db compares `got` with `want` (interleaved, `ch` channels) after
// shifting `got` by `offset` frames.
fn snr_db(got []f32, want []f32, ch int, offset int) f64 {
	mut sig := 0.0
	mut noise := 0.0
	for i in 0 .. want.len {
		j := i + offset * ch
		// The references are 16-bit: clip as they were.
		g := if j >= 0 && j < got.len {
			math.clamp(f64(got[j]), -1.0, 32767.0 / 32768.0)
		} else {
			0.0
		}
		w := f64(want[i])
		sig += w * w
		noise += (g - w) * (g - w)
	}
	return 10.0 * math.log10(sig / math.max(noise, 1e-20))
}

// best_offset finds the frame shift of `got` that matches `want` best.
fn best_offset(got []f32, want []f32, ch int, max_shift int) (int, f64) {
	mut best := 0
	mut best_snr := -1000.0
	for off in 0 .. max_shift + 1 {
		s := snr_db(got, want, ch, off)
		if s > best_snr {
			best_snr = s
			best = off
		}
	}
	return best, best_snr
}

fn test_dct4_matches_its_definition() {
	m := 128
	d := Dct4.new(m)
	mut x := []f32{len: m}
	for i in 0 .. m {
		x[i] = f32(math.sin(f64(i) * 0.37) + 0.25 * math.cos(f64(i * i) * 0.011))
	}
	mut u := []f64{len: m}
	d.dct4(x, mut u)
	for n in 0 .. m {
		mut want := 0.0
		for k in 0 .. m {
			want += f64(x[k]) * math.cos(math.pi / f64(m) * (f64(n) + 0.5) * (f64(k) + 0.5))
		}
		assert math.abs(u[n] - want) < 1e-3, 'n=${n}: ${u[n]} vs ${want}'
	}
}

fn test_parse_asc() {
	// AAC-LC, 44.1 kHz (index 4), stereo: 00010 0100 0010 0 0 0
	c := parse_asc([u8(0x12), 0x10])!
	assert c.object_type == 2
	assert c.sample_rate == 44100
	assert c.channels == 2
	// HE-AAC (5) at 24 kHz core, stereo, extension 48 kHz, core LC
	he := parse_asc([u8(0x2b), 0x11, 0x88, 0x00])!
	assert he.object_type == 2
	assert he.sample_rate == 24000
	parse_asc([u8(0x0a), 0x10]) or {
		assert err.msg().contains('object type 1')
		return
	}
	assert false
}

fn test_decode_mp4_matches_afconvert() {
	got := decode_mp4(fixture('stereo.m4a'))!
	want := read_wav(fixture('stereo_ref.wav'))
	assert got.channels == 2
	assert got.sample_rate == 44100
	assert want.channels == 2
	// The edit list trims the encoder's 2112 priming frames and the padding.
	assert got.samples.len == want.samples.len, '${got.samples.len / 2} vs ${want.samples.len / 2} frames'
	s := snr_db(got.samples, want.samples, 2, 0)
	println('m4a SNR ${s:.1f} dB')
	assert s > 80.0
}

fn test_decode_adts_matches_afconvert() {
	got := decode_adts(fixture('mono.aac'))!
	want := read_wav(fixture('mono_ref.wav'))
	assert got.channels == 1
	assert got.sample_rate == 22050
	off, s := best_offset(got.samples, want.samples, 1, 2112)
	println('adts SNR ${s:.1f} dB at offset ${off}')
	// ADTS has no gapless info: afconvert's decode keeps the priming too.
	assert off == 0
	assert s > 80.0
}

fn test_malformed_input_fails_cleanly() {
	m4a := fixture('stereo.m4a')
	decode_mp4(m4a[..m4a.len / 2]) or { assert err.msg().starts_with('aac: ') }
	decode_mp4([]u8{len: 64, init: u8(index * 37)}) or { assert err.msg().starts_with('aac: ') }
	adts := fixture('mono.aac')
	decode_adts(adts[..adts.len - 5]) or { assert err.msg().contains('truncated') }
	mut broken := adts.clone()
	for i := 40; i < broken.len; i += 13 {
		broken[i] ^= 0x5a
	}
	decode_adts(broken) or { assert err.msg().starts_with('aac: ') }
	assert !is_adts(m4a)
	assert is_adts(adts)
	assert is_mp4(m4a)
	assert !is_mp4(adts)
}
