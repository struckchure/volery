module audio

import os

fn aac_fixture(name string) []u8 {
	return os.read_bytes(os.join_path(os.dir(@FILE), 'aac', 'testdata', name)) or { panic(err) }
}

// Without the flags the formats are off; with them, `AudioLoader` probes
// the bytes. Run with `-d volery_aac -d volery_mp4` for the second half.
fn test_aac_formats() {
	m4a := aac_fixture('stereo.m4a')
	adts := aac_fixture('mono.aac')
	$if volery_mp4 ?|| volery_audio_all_formats ? {
		assert 'm4a' in AudioLoader{}.extensions()
		assert looks_like_aac(m4a) == .mp4
		s := decode_mp4(m4a)!
		assert s.channels == 2
		assert s.sample_rate == 44100
		assert s.frames == 17640
	} $else {
		assert 'm4a' !in AudioLoader{}.extensions()
		assert looks_like_aac(m4a) == .none
		decode_mp4(m4a) or { assert err.msg().contains('volery_mp4') }
	}
	$if volery_aac ?|| volery_audio_all_formats ? {
		assert 'aac' in AudioLoader{}.extensions()
		assert looks_like_aac(adts) == .adts
		s := decode_aac(adts)!
		assert s.channels == 1
		assert s.sample_rate == 22050
		assert s.frames % 1024 == 0
	} $else {
		assert looks_like_aac(adts) == .none
		decode_aac(adts) or { assert err.msg().contains('volery_aac') }
	}
}
