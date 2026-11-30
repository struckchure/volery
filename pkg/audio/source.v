module audio

import volery.pkg.asset
import volery.internal.stb_vorbis

// max_sample_rate is the highest source rate accepted (384 kHz).
pub const max_sample_rate = 384_000

// AudioSource is a decoded audio clip (Bevy's `AudioSource`, which keeps the
// encoded bytes for rodio; Volery decodes once, on the asset IO pool, D21).
// The samples are immutable interleaved f32, mono or stereo, in a
// `malloc_noscan` block (D7): the GC never scans them, and this value plus
// the mixer's main-thread voice table keep the block alive. A clip that is
// playing stays valid after its asset is removed or reloaded.
pub struct AudioSource {
pub:
	frames      int
	channels    int
	sample_rate int
mut:
	samples &f32 = unsafe { nil }
}

// AudioSource.from_pcm copies interleaved f32 samples into a new source,
// for procedural or test clips. `samples.len` must be a multiple of
// `channels` (1 or 2).
pub fn AudioSource.from_pcm(samples []f32, channels int, sample_rate int) !AudioSource {
	check_format(channels, sample_rate)!
	if samples.len == 0 || samples.len % channels != 0 {
		return error('audio: ${samples.len} samples do not make whole ${channels}-channel frames')
	}
	bytes := samples.len * int(sizeof(f32))
	p := unsafe { malloc_noscan(bytes) }
	unsafe { vmemcpy(p, samples.data, bytes) }
	return AudioSource{
		frames:      samples.len / channels
		channels:    channels
		sample_rate: sample_rate
		samples:     unsafe { &f32(p) }
	}
}

fn check_format(channels int, sample_rate int) ! {
	if channels < 1 || channels > 2 {
		return error('audio: ${channels} channels are not supported (mono and stereo only)')
	}
	if sample_rate < 1 || sample_rate > max_sample_rate {
		return error('audio: sample rate ${sample_rate} Hz is out of range')
	}
}

// duration_secs returns the clip's length in seconds.
pub fn (s &AudioSource) duration_secs() f64 {
	return if s.sample_rate > 0 { f64(s.frames) / f64(s.sample_rate) } else { 0 }
}

// sample returns interleaved sample `i` (frame `i / channels`).
pub fn (s &AudioSource) sample(i int) f32 {
	if i < 0 || i >= s.frames * s.channels {
		panic('audio: sample index ${i} out of range')
	}
	return unsafe { s.samples[i] }
}

// decode_vorbis decodes a whole Ogg Vorbis file into a source.
pub fn decode_vorbis(bytes []u8) !AudioSource {
	d := stb_vorbis.decode(bytes, stb_vorbis.default_max_samples, fn (n uint) voidptr {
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

// AudioLoaderSettings is the `.meta` settings shape of `AudioLoader` (Bevy's
// is `()`).
pub struct AudioLoaderSettings {}

// AudioLoader loads Ogg Vorbis clips (Bevy's `AudioLoader` with its default
// `vorbis` feature). WAV, FLAC and MP3 come later behind flags (D21).
pub struct AudioLoader {}

// extensions lists the supported extensions.
pub fn (l &AudioLoader) extensions() []string {
	return ['ogg', 'oga']
}

// load decodes a clip fully; it runs on the asset IO pool.
pub fn (l &AudioLoader) load(bytes []u8, s &AudioLoaderSettings, mut ctx asset.LoadContext) !AudioSource {
	return decode_vorbis(bytes)!
}
