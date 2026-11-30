// volery.internal.stb_vorbis: Ogg Vorbis decoding with stb_vorbis
// (vendor/stb, Sean Barrett's single-file decoder, public domain or MIT).
// Only `audio` may import this module (docs/modules.md allowlist).
//
// The C side is volery_stb_vorbis.c, compiled with -O2 by
// `v run tools/deps.vsh` into vendor/bin/stb/<commit>/ (vendor/README.md),
// so decoding is fast in debug builds too. Keep the directory in step with
// `stb_commit` in tools/deps.vsh.
//
// Ownership: the decoder's buffer is C-allocated and freed inside `decode`
// once its samples are copied into the caller's allocation, so nothing C
// owns outlives a call. Each call has its own decoder; calls may run on any
// thread (the asset IO pool decodes clips, D12).
module stb_vorbis

#flag -I @DIR
#flag @DIR/../../vendor/bin/stb/6b5799ba/volery_stb_vorbis.o

#include "volery_stb_vorbis.h"

@[typedef]
struct C.volery_vorbis_pcm {
	samples     &f32
	frames      u64
	channels    u32
	sample_rate u32
	error       i32
	message     &char
}

fn C.volery_vorbis_decode(data &u8, len uint, max_samples u64) C.volery_vorbis_pcm
fn C.volery_vorbis_free(samples &f32)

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

// DecodeError is a failed decode: stb_vorbis's error code (`-1` for a
// Volery limit) and its message.
pub struct DecodeError {
	Error
pub:
	code    int
	message string
}

// msg returns the error message.
pub fn (e DecodeError) msg() string {
	return 'ogg vorbis: ${e.message}'
}

// code returns stb_vorbis's error code.
pub fn (e DecodeError) code() int {
	return e.code
}

// decode decodes a whole Ogg Vorbis stream into memory from `alloc(bytes)`,
// refusing more than `max_samples` interleaved samples. A stream truncated
// after its headers decodes to the frames before the cut; a stream whose
// headers are missing or corrupt is an error. `alloc` must return at least
// `bytes` bytes or nil.
pub fn decode(b []u8, max_samples u64, alloc fn (bytes uint) voidptr) !Decoded {
	if b.len == 0 {
		return DecodeError{
			code:    -1
			message: 'no data'
		}
	}
	r := C.volery_vorbis_decode(b.data, uint(b.len), max_samples)
	if isnil(r.samples) {
		return DecodeError{
			code:    int(r.error)
			message: unsafe { cstring_to_vstring(r.message) }
		}
	}
	n := r.frames * u64(r.channels)
	if n > max_samples || r.channels == 0 || r.sample_rate == 0 {
		C.volery_vorbis_free(r.samples)
		return DecodeError{
			code:    -1
			message: 'decoder returned an invalid stream'
		}
	}
	bytes := uint(n) * uint(sizeof(f32))
	dst := alloc(bytes)
	if isnil(dst) {
		C.volery_vorbis_free(r.samples)
		return DecodeError{
			code:    3
			message: 'out of memory'
		}
	}
	unsafe { vmemcpy(dst, r.samples, int(bytes)) }
	C.volery_vorbis_free(r.samples)
	return Decoded{
		frames:      int(r.frames)
		channels:    int(r.channels)
		sample_rate: int(r.sample_rate)
		samples:     unsafe { &f32(dst) }
	}
}
