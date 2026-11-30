module audio

import time
import volery.internal.sdl3

// The device callback without a device (through an SDL conversion stream
// that calls it on read), SDL's dummy driver, and the no-device policy.

fn ramp(frames int) AudioSource {
	return AudioSource.from_pcm([]f32{len: frames, init: f32(index % 1000) / 1000}, 1, 48000) or {
		panic(err)
	}
}

fn test_callback_matches_offline_render_for_variable_demand() {
	src := ramp(5000)
	// Reference: the kernel offline.
	mut ref := Mixer.new(chunk_frames: 256)!
	ref.play(&src, 0.5, 1, 0)!
	mut want := []f32{len: 6000 * 2}
	ref.render(mut want)
	ref.shutdown()
	// The callback, reading odd-sized pieces larger and smaller than its
	// 256-frame chunk.
	mut m := Mixer.new(chunk_frames: 256)!
	m.play(&src, 0.5, 1, 0)!
	spec := sdl3.AudioSpec{
		format:   sdl3.audio_f32
		channels: 2
		freq:     48000
	}
	stream := sdl3.create_audio_stream(&spec, &spec)
	assert stream != unsafe { nil }, sdl3.get_error()
	defer {
		sdl3.destroy_audio_stream(stream)
	}
	assert sdl3.set_audio_stream_get_callback(stream, audio_callback, m.core)
	mut got := []f32{}
	for n in [1, 100, 1000, 257, 3, 2639, 2000] {
		mut buf := []f32{len: n * 2}
		assert sdl3.get_audio_stream_data(stream, mut buf) == n * 8
		got << buf
	}
	assert got.len == want.len
	assert got == want
	assert m.poll().len == 1
	m.shutdown()
}

fn test_callback_ignores_zero_demand() {
	mut m := Mixer.new()!
	audio_callback(m.core, unsafe { nil }, 0, 4096)
	audio_callback(unsafe { nil }, unsafe { nil }, 4096, 4096)
	m.shutdown()
}

fn wait_retired(mut m Mixer, id VoiceId, timeout time.Duration) bool {
	deadline := time.now().add(timeout)
	for time.now() < deadline {
		m.poll()
		if m.is_retired(id) {
			return true
		}
		time.sleep(5 * time.millisecond)
	}
	return false
}

fn test_dummy_device_plays_to_completion_and_shuts_down() {
	sdl3.set_hint('SDL_AUDIO_DRIVER', 'dummy')
	mut m := Mixer.new_device()!
	assert m.output_state() == .device_pending
	src := ramp(2400) // 50 ms
	id := m.play(&src, 1, 1, 9)!
	assert m.output_state() == .playing
	assert m.device_driver() == 'dummy'
	assert wait_retired(mut m, id, 3 * time.second)
	// A long clip, stopped while playing on the device thread.
	long := ramp(48000 * 10)
	id2 := m.play(&long, 1, 1, 0)!
	time.sleep(20 * time.millisecond)
	m.stop(id2)
	assert wait_retired(mut m, id2, 3 * time.second)
	// Shutdown with a voice still playing waits out the callback first.
	m.play(&long, 1, 1, 0)!
	m.shutdown()
	assert m.is_shut_down()
	assert sdl3.was_init(sdl3.init_audio) == 0
	m.play(&src, 1, 1, 0) or {
		assert (err as PlayError).reason == .closed
		return
	}
	assert false
}

fn test_no_device_disables_output_without_completion() {
	sdl3.set_hint('SDL_AUDIO_DRIVER', 'volery_no_such_driver')
	defer {
		sdl3.set_hint('SDL_AUDIO_DRIVER', 'dummy')
	}
	mut m := Mixer.new_device()!
	src := ramp(100)
	m.play(&src, 1, 1, 0) or {
		e := err as PlayError
		assert e.reason == .no_output
		assert m.output_state() == .disabled
		// Stays disabled: no retry, no fake completion.
		m.play(&src, 1, 1, 0) or { assert (err as PlayError).reason == .no_output }
		assert m.poll().len == 0
		assert m.active_voices() == 0
		m.shutdown()
		assert sdl3.was_init(sdl3.init_audio) == 0
		return
	}
	assert false
}
