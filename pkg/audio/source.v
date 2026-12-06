module audio

import math
import time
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
	// encoded holds a streamed clip's Ogg Vorbis bytes instead of
	// `samples`: clips longer than `stream_after_secs` are decoded while
	// they play, as rodio does for every Bevy clip.
	encoded []u8
}

// stream_after_secs is the length from which an Ogg Vorbis clip is streamed
// rather than decoded on load: a minute of 44.1 kHz stereo is 21 MB decoded
// and about 1 MB encoded, while short effects are cheaper to keep decoded.
pub const stream_after_secs = 10.0

// is_streamed reports whether the clip is decoded while it plays.
pub fn (s &AudioSource) is_streamed() bool {
	return s.encoded.len > 0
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

// sample returns interleaved sample `i` (frame `i / channels`). For a
// streamed clip it decodes up to that frame (slow; for tests and tools).
pub fn (s &AudioSource) sample(i int) f32 {
	if i < 0 || i >= s.frames * s.channels {
		panic('audio: sample index ${i} out of range')
	}
	if s.is_streamed() {
		mut st := stb_vorbis.Stream.open(s.encoded.data, s.encoded.len, 4096) or {
			panic('audio: ${err.msg()}')
		}
		defer {
			st.close()
		}
		f := st.frame(i / s.channels)
		return if isnil(f) { f32(0) } else { unsafe { f[i % s.channels] } }
	}
	return unsafe { s.samples[i] }
}

// load_vorbis decodes a short Ogg Vorbis clip, or keeps a long one
// (`stream_after_secs`) encoded, to be decoded as it plays.
pub fn load_vorbis(bytes []u8) !AudioSource {
	return load_vorbis_streaming_after(bytes, stream_after_secs)!
}

// load_vorbis_streaming_after is `load_vorbis` streaming clips longer than
// `secs` seconds.
pub fn load_vorbis_streaming_after(bytes []u8, secs f64) !AudioSource {
	info := stb_vorbis.probe(bytes)!
	check_format(info.channels, info.sample_rate)!
	if info.frames > 0 && f64(info.frames) / f64(info.sample_rate) > secs {
		return AudioSource{
			frames:      int(info.frames)
			channels:    info.channels
			sample_rate: info.sample_rate
			encoded:     bytes.clone()
		}
	}
	return decode_vorbis(bytes)!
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
// `vorbis` feature), WAV clips with `-d volery_wav` (Bevy's `wav` feature)
// and AAC clips with `-d volery_aac` / `-d volery_mp4` (Bevy's `aac` and
// `mp4`; aac_formats.v). FLAC and MP3 are deferred (D21).
pub struct AudioLoader {}

// extensions lists the supported extensions.
pub fn (l &AudioLoader) extensions() []string {
	mut exts := ['ogg', 'oga']
	exts << wav_extensions()
	exts << aac_extensions()
	return exts
}

// load decodes a clip fully, choosing the decoder from the file's first
// bytes (as rodio's decoder probes); it runs on the asset IO pool.
pub fn (l &AudioLoader) load(bytes []u8, s &AudioLoaderSettings, mut ctx asset.LoadContext) !AudioSource {
	if looks_like_wav(bytes) {
		return decode_wav(bytes)!
	}
	match looks_like_aac(bytes) {
		.mp4 { return decode_mp4(bytes)! }
		.adts { return decode_aac(bytes)! }
		.none {}
	}
	return load_vorbis(bytes)!
}

// looks_like_wav reports whether `b` starts like a WAV stream: RIFF, RIFX
// or RF64 with a WAVE form, or Wave64.
fn looks_like_wav(b []u8) bool {
	if b.len < 12 {
		return false
	}
	id := b[..4].bytestr()
	if id in ['RIFF', 'RIFX', 'RF64'] {
		return b[8..12].bytestr() == 'WAVE'
	}
	return id == 'riff'
}

// Pitch is a sine tone of `frequency` Hz lasting `duration` (Bevy's
// `Pitch`, rodio's `SineWave` at 48 kHz, amplitude 1, starting at phase
// 0). Bevy plays it as its own `Decodable` asset; here `source()` renders
// it to an `AudioSource`, which `AudioPlayer` plays like any clip.
pub struct Pitch {
pub:
	frequency f32
	duration  time.Duration
}

// Pitch.new returns a tone.
pub fn Pitch.new(frequency f32, duration time.Duration) Pitch {
	return Pitch{frequency, duration}
}

// pitch_rate is the rate `Pitch` is rendered at (rodio's `SineWave`).
pub const pitch_rate = 48000

// source renders the tone: mono, `pitch_rate` Hz, `duration` long (at
// least one frame).
pub fn (p Pitch) source() !AudioSource {
	if !(p.frequency > 0) {
		return error('audio: pitch frequency must be positive, not ${p.frequency}')
	}
	n := int(math.max(1, math.round(p.duration.seconds() * pitch_rate)))
	step := f64(p.frequency) / pitch_rate
	mut samples := []f32{len: n}
	mut phase := f64(0)
	for i in 0 .. n {
		samples[i] = f32(math.sin(2 * math.pi * phase))
		phase += step
		phase -= math.floor(phase)
	}
	return AudioSource.from_pcm(samples, 1, pitch_rate)!
}
