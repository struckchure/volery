// Audio streams. The mixer is ours (D21); SDL only converts and plays.
module sdl3

@[typedef]
pub struct C.SDL_AudioStream {}

// AudioStream converts and queues audio, optionally bound to a device.
pub type AudioStream = C.SDL_AudioStream

@[typedef]
pub struct C.SDL_AudioSpec {
pub mut:
	format   u32
	channels i32
	freq     i32
}

// AudioSpec is a sample format, channel count and rate.
pub type AudioSpec = C.SDL_AudioSpec

pub const audio_f32 = u32(C.SDL_AUDIO_F32)
pub const audio_s16 = u32(C.SDL_AUDIO_S16)
pub const audio_device_default_playback = u32(C.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK)

fn C.SDL_GetCurrentAudioDriver() &char
fn C.SDL_CreateAudioStream(src &C.SDL_AudioSpec, dst &C.SDL_AudioSpec) &C.SDL_AudioStream
fn C.SDL_OpenAudioDeviceStream(devid u32, spec &C.SDL_AudioSpec, callback voidptr, userdata voidptr) &C.SDL_AudioStream
fn C.SDL_PutAudioStreamData(stream &C.SDL_AudioStream, buf voidptr, len i32) bool
fn C.SDL_GetAudioStreamData(stream &C.SDL_AudioStream, buf voidptr, len i32) i32
fn C.SDL_GetAudioStreamAvailable(stream &C.SDL_AudioStream) i32
fn C.SDL_GetAudioStreamQueued(stream &C.SDL_AudioStream) i32
fn C.SDL_FlushAudioStream(stream &C.SDL_AudioStream) bool
fn C.SDL_ResumeAudioStreamDevice(stream &C.SDL_AudioStream) bool
fn C.SDL_DestroyAudioStream(stream &C.SDL_AudioStream)

// get_current_audio_driver returns the audio driver in use, or ''.
pub fn get_current_audio_driver() string {
	d := C.SDL_GetCurrentAudioDriver()
	return if d == unsafe { nil } { '' } else { unsafe { cstring_to_vstring(d) } }
}

// create_audio_stream makes a conversion stream not bound to a device.
pub fn create_audio_stream(src &AudioSpec, dst &AudioSpec) &AudioStream {
	return C.SDL_CreateAudioStream(src, dst)
}

// open_audio_device_stream opens a device (paused) with a stream bound to
// it. Without a callback, the caller pushes data with `put_audio_stream_data`.
pub fn open_audio_device_stream(device u32, spec &AudioSpec) &AudioStream {
	return C.SDL_OpenAudioDeviceStream(device, spec, unsafe { nil }, unsafe { nil })
}

// put_audio_stream_data queues `data` in the stream's input format.
pub fn put_audio_stream_data[T](stream &AudioStream, data []T) bool {
	return C.SDL_PutAudioStreamData(stream, data.data, i32(data.len * int(sizeof(T))))
}

// get_audio_stream_data reads converted audio into `buf`; returns the bytes
// read, or -1 on failure.
pub fn get_audio_stream_data[T](stream &AudioStream, mut buf []T) int {
	return C.SDL_GetAudioStreamData(stream, buf.data, i32(buf.len * int(sizeof(T))))
}

// get_audio_stream_available returns the converted bytes ready to read.
pub fn get_audio_stream_available(stream &AudioStream) int {
	return C.SDL_GetAudioStreamAvailable(stream)
}

// get_audio_stream_queued returns the input bytes not yet consumed.
pub fn get_audio_stream_queued(stream &AudioStream) int {
	return C.SDL_GetAudioStreamQueued(stream)
}

// flush_audio_stream converts any buffered input, for reading the tail.
pub fn flush_audio_stream(stream &AudioStream) bool {
	return C.SDL_FlushAudioStream(stream)
}

// resume_audio_stream_device starts playback of a device stream.
pub fn resume_audio_stream_device(stream &AudioStream) bool {
	return C.SDL_ResumeAudioStreamDevice(stream)
}

// destroy_audio_stream frees a stream (and closes its device, if opened
// with `open_audio_device_stream`).
pub fn destroy_audio_stream(stream &AudioStream) {
	C.SDL_DestroyAudioStream(stream)
}
