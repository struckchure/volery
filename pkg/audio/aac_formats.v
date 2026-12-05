module audio

import volery.pkg.audio.aac

// AAC clips (Phase 14 T14d): ADTS `.aac` with `-d volery_aac` and MP4 / M4A
// with `-d volery_mp4` (Bevy's `aac` and `mp4` features, off by default;
// `-d volery_audio_all_formats` turns both on). Decoded by
// `volery.pkg.audio.aac` (AAC-LC, as symphonia). Bevy's `AudioLoader` lists
// no extension for either; Volery registers `aac`, `m4a` and `mp4`.

const aac_on = $if volery_aac ?|| volery_audio_all_formats ? { true } $else { false }
const mp4_on = $if volery_mp4 ?|| volery_audio_all_formats ? { true } $else { false }

// aac_extensions returns the extensions `AudioLoader` adds for AAC.
fn aac_extensions() []string {
	mut e := []string{}
	if aac_on {
		e << 'aac'
	}
	if mp4_on {
		e << ['m4a', 'mp4']
	}
	return e
}

// decode_aac decodes a whole ADTS (`.aac`) stream into a source. ADTS has
// no gapless info, so the clip starts with the encoder's priming samples
// (about 2112 frames for Apple's and FFmpeg's encoders).
pub fn decode_aac(bytes []u8) !AudioSource {
	if !aac_on {
		return error('audio: AAC support is off; build with `-d volery_aac`')
	}
	return source_from_aac(aac.decode_adts(bytes)!)!
}

// decode_mp4 decodes the AAC track of an MP4 / M4A file into a source,
// trimmed of priming and padding (edit list or `iTunSMPB`).
pub fn decode_mp4(bytes []u8) !AudioSource {
	if !mp4_on {
		return error('audio: MP4 support is off; build with `-d volery_mp4`')
	}
	return source_from_aac(aac.decode_mp4(bytes)!)!
}

fn source_from_aac(d aac.Decoded) !AudioSource {
	return AudioSource.from_pcm(d.samples, d.channels, d.sample_rate) or {
		return error('audio: AAC clip: ${err.msg()}')
	}
}

// looks_like_aac reports which enabled AAC format `b` starts like: `.adts`,
// `.mp4` or `.none`.
fn looks_like_aac(b []u8) AacFormat {
	if mp4_on && aac.is_mp4(b) {
		return .mp4
	}
	if aac_on && aac.is_adts(b) {
		return .adts
	}
	return .none
}

enum AacFormat {
	none
	adts
	mp4
}
