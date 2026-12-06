module stb_vorbis

// Streaming decode, for long clips that play while they decode (Bevy keeps
// a clip's encoded bytes and rodio decodes as it plays). A `Stream` is a
// stb_vorbis decoder over bytes the caller keeps alive, and a window of
// decoded frames. `frame` refills the window in place and seeks only on a
// jump, so after `open` it allocates nothing, takes no locks and touches no
// GC memory: the audio callback calls it. Everything is C-allocated; free it
// with `close` on the thread that no longer reads it.

#include "volery_stb_vorbis_stream.h"

@[typedef]
struct C.stb_vorbis {}

@[typedef]
struct C.volery_stb_vorbis_info {
	sample_rate u32
	channels    int
}

@[typedef]
struct C.volery_stb_vorbis_alloc {}

fn C.stb_vorbis_open_memory(data &u8, len int, error &int, alloc &C.volery_stb_vorbis_alloc) &C.stb_vorbis
fn C.stb_vorbis_get_info(f &C.stb_vorbis) C.volery_stb_vorbis_info
fn C.stb_vorbis_stream_length_in_samples(f &C.stb_vorbis) u32
fn C.stb_vorbis_seek(f &C.stb_vorbis, sample_number u32) int
fn C.stb_vorbis_seek_start(f &C.stb_vorbis) int
fn C.stb_vorbis_get_samples_float_interleaved(f &C.stb_vorbis, channels int, buffer &f32, num_floats int) int
fn C.stb_vorbis_close(f &C.stb_vorbis)

// Info is a stream's format, read without decoding it.
pub struct Info {
pub:
	channels    int
	sample_rate int
	frames      i64
}

// probe reads the format of the Ogg Vorbis stream in `b`.
pub fn probe(b []u8) !Info {
	mut err := 0
	f := C.stb_vorbis_open_memory(b.data, b.len, &err, unsafe { nil })
	if isnil(f) {
		return DecodeError{
			code:    err
			message: 'not a decodable Ogg Vorbis stream'
		}
	}
	defer {
		C.stb_vorbis_close(f)
	}
	info := C.stb_vorbis_get_info(f)
	return Info{
		channels:    info.channels
		sample_rate: int(info.sample_rate)
		frames:      i64(C.stb_vorbis_stream_length_in_samples(f))
	}
}

// Stream decodes `frames` frames of `channels` interleaved samples on demand.
pub struct Stream {
pub:
	channels int
	frames   i64
mut:
	dec  &C.stb_vorbis = unsafe { nil }
	buf  &f32          = unsafe { nil }
	cap  int // frames the window holds
	base i64 // first frame in the window
	len  int // frames in the window
}

// Stream.open opens a stream over `len` bytes at `data`, which must stay
// alive and unchanged until `close`, with a window of `window` frames.
pub fn Stream.open(data &u8, len int, window int) !&Stream {
	mut err := 0
	dec := C.stb_vorbis_open_memory(data, len, &err, unsafe { nil })
	if isnil(dec) {
		return DecodeError{
			code:    err
			message: 'not a decodable Ogg Vorbis stream'
		}
	}
	info := C.stb_vorbis_get_info(dec)
	if info.channels < 1 || window < 2 {
		C.stb_vorbis_close(dec)
		return DecodeError{
			code:    -1
			message: 'unsupported stream'
		}
	}
	unsafe {
		mut s := &Stream(C.calloc(1, sizeof(Stream)))
		buf := &f32(C.calloc(uint(window * info.channels), sizeof(f32)))
		if isnil(s) || isnil(buf) {
			C.free(s)
			C.free(buf)
			C.stb_vorbis_close(dec)
			return DecodeError{
				code:    -1
				message: 'out of memory'
			}
		}
		*s = Stream{
			channels: info.channels
			frames:   i64(C.stb_vorbis_stream_length_in_samples(dec))
			dec:      dec
			buf:      buf
			cap:      window
		}
		return s
	}
}

// frame returns frame `i` (`channels` samples), decoding as needed, or nil
// past the end. The pointer is valid until the next call.
@[direct_array_access]
pub fn (mut s Stream) frame(i i64) &f32 {
	if i >= s.base && i < s.base + s.len {
		return unsafe { &s.buf[int(i - s.base) * s.channels] }
	}
	if i < 0 || i >= s.frames {
		return unsafe { nil }
	}
	if i == s.base + s.len && s.len > 0 {
		// The next frames: keep the last one first in the window (the mixer
		// interpolates between a frame and the next, and at speeds below 1
		// reads a frame again after its successor), decode after it.
		unsafe {
			vmemcpy(s.buf, &s.buf[(s.len - 1) * s.channels], s.channels * int(sizeof(f32)))
		}
		n := C.stb_vorbis_get_samples_float_interleaved(s.dec, s.channels, unsafe { &s.buf[s.channels] },
			(s.cap - 1) * s.channels)
		s.base = i - 1
		s.len = if n > 0 { n + 1 } else { 0 }
		if n <= 0 {
			return unsafe { nil }
		}
		return unsafe { &s.buf[s.channels] }
	}
	// A jump (a loop back to the start, a seek, the first read): move the
	// decoder.
	ok := if i == 0 {
		C.stb_vorbis_seek_start(s.dec)
	} else {
		C.stb_vorbis_seek(s.dec, u32(i))
	}
	if ok == 0 {
		s.len = 0
		return unsafe { nil }
	}
	n := C.stb_vorbis_get_samples_float_interleaved(s.dec, s.channels, s.buf, s.cap * s.channels)
	s.base = i
	s.len = if n > 0 { n } else { 0 }
	if s.len == 0 {
		return unsafe { nil }
	}
	return s.buf
}

// close frees the decoder and the window.
pub fn (mut s Stream) close() {
	unsafe {
		C.stb_vorbis_close(s.dec)
		C.free(s.buf)
		C.free(s)
	}
}
