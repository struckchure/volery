module audio

import volery.internal.dr_wav

// WAV clips through dr_wav, built with `-d volery_wav` (Bevy's `wav`
// feature; D21). Without the flag, wav_notd_volery_wav.v stands in.

// wav_extensions returns the extensions `AudioLoader` adds for WAV.
fn wav_extensions() []string {
	return ['wav']
}

// decode_wav decodes a whole WAV file into a source.
pub fn decode_wav(bytes []u8) !AudioSource {
	d := dr_wav.decode(bytes, dr_wav.default_max_samples, fn (n uint) voidptr {
		return unsafe { malloc_noscan(int(n)) }
	})!
	check_format(d.channels, d.sample_rate)!
	return AudioSource{
		frames:      d.frames
		channels:    d.channels
		sample_rate: d.sample_rate
		samples:     d.samples
	}
}
