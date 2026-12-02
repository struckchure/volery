module audio

// Without `-d volery_wav` there is no WAV decoder (Bevy's `wav` feature is
// off by default too); wav_d_volery_wav.v has the real one.

// wav_extensions returns no extensions: WAV is off.
fn wav_extensions() []string {
	return []
}

// decode_wav fails: build with `-d volery_wav` for WAV clips.
pub fn decode_wav(bytes []u8) !AudioSource {
	return error('audio: WAV support is off; build with `-d volery_wav`')
}
