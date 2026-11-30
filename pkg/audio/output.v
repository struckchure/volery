module audio

import os
import volery.internal.sdl3

// SDL3 output (D21): a device stream whose callback runs the mixing kernel.
// SDL converts our f32 stereo at the mixer's rate to the device's format;
// it is not used as a second resampler for per-voice speed.
//
// Synchronisation, checked in SDL 3.4.20's source: SDL calls the callback on
// its device thread holding the device lock, and closing the device
// (`destroy_audio_stream` on a stream from `SDL_OpenAudioDeviceStream`)
// takes that lock, so once it returns no callback is running or will run.
// Only then is the kernel's memory freed (`Mixer.shutdown`).

// device_frames is the callback size requested from SDL (D21: 512–1024
// frames; SDL's default is 2048), unless SDL_AUDIO_DEVICE_SAMPLE_FRAMES is
// set in the environment.
const device_frames = '1024'

// audio_callback renders the demanded bytes in chunks of at most
// `scratch_frames` frames into the core's preallocated scratch buffer and
// queues each chunk. It allocates, locks, frees and logs nothing and
// touches only the C-allocated core and rooted `malloc_noscan` samples.
// (SDL's own queue inside `SDL_PutAudioStreamData` uses SDL's allocator.)
fn audio_callback(userdata voidptr, stream &sdl3.AudioStream, additional i32, _ i32) {
	if additional <= 0 || isnil(userdata) {
		return
	}
	mut c := unsafe { &MixerCore(userdata) }
	frame_bytes := out_channels * int(sizeof(f32))
	mut frames := (int(additional) + frame_bytes - 1) / frame_bytes
	for frames > 0 {
		n := if frames < c.scratch_frames { frames } else { c.scratch_frames }
		c.mix(c.scratch, n)
		sdl3.put_audio_stream_raw(stream, c.scratch, i32(n * frame_bytes))
		frames -= n
	}
}

// Mixer.new_device returns a mixer that opens the default playback device
// at its first `play` (lazily, so an app that never plays opens nothing).
pub fn Mixer.new_device(config MixerConfig) !&Mixer {
	mut m := Mixer.new(config)!
	m.state = .device_pending
	return m
}

// open_device initialises SDL's audio subsystem and opens the default
// playback device with the kernel as its callback. On failure the output
// is disabled for good (no hot-plug yet).
fn (mut m Mixer) open_device() ! {
	if os.getenv('SDL_AUDIO_DEVICE_SAMPLE_FRAMES') == '' {
		sdl3.set_hint('SDL_AUDIO_DEVICE_SAMPLE_FRAMES', device_frames)
	}
	if !sdl3.init_sub_system(sdl3.init_audio) {
		m.state = .disabled
		return error('SDL audio init failed: ${sdl3.get_error()}')
	}
	m.subsystem = true
	spec := sdl3.AudioSpec{
		format:   sdl3.audio_f32
		channels: out_channels
		freq:     m.config.sample_rate
	}
	stream := sdl3.open_audio_device_stream_callback(sdl3.audio_device_default_playback,
		&spec, audio_callback, m.core)
	if isnil(stream) {
		msg := sdl3.get_error()
		m.close_device()
		m.state = .disabled
		return error('no playback device: ${msg}')
	}
	m.device = stream
	m.state = .playing
	if !sdl3.resume_audio_stream_device(stream) {
		msg := sdl3.get_error()
		m.close_device()
		m.state = .disabled
		return error('cannot start the playback device: ${msg}')
	}
}

// close_device closes the device, which waits out any running callback,
// and releases the audio subsystem. If SDL's audio was already shut down
// (a custom runner quit SDL first), SDL has destroyed the stream and
// joined its thread itself, so the stream is only forgotten.
fn (mut m Mixer) close_device() {
	if !isnil(m.device) {
		if sdl3.was_init(sdl3.init_audio) != 0 {
			sdl3.destroy_audio_stream(unsafe { &sdl3.AudioStream(m.device) })
		}
		m.device = unsafe { nil }
	}
	if m.subsystem {
		if sdl3.was_init(sdl3.init_audio) != 0 {
			sdl3.quit_sub_system(sdl3.init_audio)
		}
		m.subsystem = false
	}
}

// device_driver returns SDL's current audio driver, or '' when none.
pub fn (m &Mixer) device_driver() string {
	return if m.state == .playing { sdl3.get_current_audio_driver() } else { '' }
}
