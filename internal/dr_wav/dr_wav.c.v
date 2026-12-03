// volery.internal.dr_wav: WAV decoding with dr_wav (vendor/dr_libs, David
// Reid's single-file decoder, public domain or MIT-0). Only `audio` may
// import this module (docs/modules.md allowlist), and it does so only when
// built with `-d volery_wav` (Bevy's `wav` feature).
//
// The C side is volery_dr_wav.c, compiled with -O2 by
// `v run tools/deps.vsh` into vendor/bin/dr_libs/<commit>/ (vendor/README.md).
// Keep the directory in step with `dr_libs_commit` in tools/deps.vsh.
//
// Ownership: the decoder's buffer is C-allocated and freed inside `decode`
// once its samples are copied into the caller's allocation, so nothing C
// owns outlives a call. Each call has its own decoder; calls may run on any
// thread (the asset IO pool decodes clips, D12).
module dr_wav

#flag -I @DIR
#flag @DIR/../../vendor/bin/dr_libs/35b5c392/volery_dr_wav.o

#include "volery_dr_wav.h"

@[typedef]
struct C.volery_wav_pcm {
	samples     &f32
	frames      u64
	channels    u32
	sample_rate u32
	error       i32
	message     &char
}

fn C.volery_wav_decode(data &u8, len uint, max_samples u64) C.volery_wav_pcm
fn C.volery_wav_free(samples &f32)

// default_max_samples caps a decoded clip at 2^26 interleaved samples
// (256 MiB of f32): about 11.6 minutes of 48 kHz stereo.
pub const default_max_samples = u64(1) << 26

// Decoded is a fully decoded stream: `frames * channels` interleaved f32
// samples, nominally in [-1, 1].
pub struct Decoded {
pub:
	frames      int
	channels    int
	sample_rate int
	// samples points at `frames * channels` f32 values allocated by the
	// `alloc` passed to `decode`; the caller owns it.
	samples &f32 = unsafe { nil }
}

// DecodeError is a failed decode: dr_wav's result code (`-1` for a Volery
// limit) and its message.
pub struct DecodeError {
	Error
pub:
	code    int
	message string
}

// msg returns the error message.
pub fn (e DecodeError) msg() string {
	return 'wav: ${e.message}'
}

// code returns dr_wav's result code.
pub fn (e DecodeError) code() int {
	return e.code
}

// is_wav reports whether `b` starts like a WAV stream dr_wav reads: RIFF,
// RIFX or RF64 with a WAVE form, or Wave64.
pub fn is_wav(b []u8) bool {
	if b.len < 12 {
		return false
	}
	id := b[..4].bytestr()
	if id in ['RIFF', 'RIFX', 'RF64'] {
		return b[8..12].bytestr() == 'WAVE'
	}
	return id == 'riff' // Wave64's GUID starts with "riff"
}

// decode decodes a whole WAV stream into memory from `alloc(bytes)`,
// refusing more than `max_samples` interleaved samples. A data chunk cut
// short decodes to the frames it has. `alloc` must return at least `bytes`
// bytes or nil.
pub fn decode(b []u8, max_samples u64, alloc fn (bytes uint) voidptr) !Decoded {
	if b.len == 0 {
		return DecodeError{
			code:    -1
			message: 'no data'
		}
	}
	r := C.volery_wav_decode(b.data, uint(b.len), max_samples)
	if isnil(r.samples) {
		return DecodeError{
			code:    int(r.error)
			message: unsafe { cstring_to_vstring(r.message) }
		}
	}
	n := r.frames * u64(r.channels)
	if n > max_samples || r.channels == 0 || r.sample_rate == 0 {
		C.volery_wav_free(r.samples)
		return DecodeError{
			code:    -1
			message: 'decoder returned an invalid stream'
		}
	}
	bytes := uint(n) * uint(sizeof(f32))
	dst := alloc(bytes)
	if isnil(dst) {
		C.volery_wav_free(r.samples)
		return DecodeError{
			code:    -4
			message: 'out of memory'
		}
	}
	unsafe { vmemcpy(dst, r.samples, int(bytes)) }
	C.volery_wav_free(r.samples)
	return Decoded{
		frames:      int(r.frames)
		channels:    int(r.channels)
		sample_rate: int(r.sample_rate)
		samples:     unsafe { &f32(dst) }
	}
}
