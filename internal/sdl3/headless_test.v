module sdl3

// No display or audio device needed: events, audio conversion streams and
// the version check run anywhere SDL3 is installed.

fn test_version_is_3_4_or_newer() {
	v := get_version()
	assert v / 1_000_000 == 3
	assert (v / 1000) % 1000 >= 4
}

fn test_events_round_trip() {
	assert init(init_events), get_error()
	defer {
		quit()
	}
	mut ev := Event{}
	for poll_event(mut ev) {
	}
	ev.type = event_quit
	assert push_event(&ev), get_error()
	mut got := Event{}
	assert poll_event(mut got)
	assert unsafe { got.type } == event_quit
	assert unsafe { got.common.timestamp } > 0
	assert !poll_event(mut got)
}

fn test_audio_stream_converts_s16_to_f32() {
	// Conversion streams need no audio device or subsystem.
	src := AudioSpec{
		format:   audio_s16
		channels: 2
		freq:     48000
	}
	dst := AudioSpec{
		format:   audio_f32
		channels: 2
		freq:     48000
	}
	stream := create_audio_stream(&src, &dst)
	assert stream != unsafe { nil }, get_error()
	defer {
		destroy_audio_stream(stream)
	}
	samples := []i16{len: 960, init: if index % 2 == 0 { i16(16384) } else { i16(-16384) }}
	assert put_audio_stream_data(stream, samples), get_error()
	assert flush_audio_stream(stream)
	assert get_audio_stream_available(stream) == 960 * 4
	mut out := []f32{len: 960}
	assert get_audio_stream_data(stream, mut out) == 960 * 4
	assert out[0] == 0.5 && out[1] == -0.5
	assert get_audio_stream_queued(stream) == 0
}

@[heap]
struct CallbackSeen {
mut:
	calls int
	asked i32
}

fn fill_half(userdata voidptr, stream &AudioStream, additional i32, _ i32) {
	mut seen := unsafe { &CallbackSeen(userdata) }
	seen.calls++
	seen.asked += additional
	buf := []f32{len: int(additional) / 4, init: 0.5}
	put_audio_stream_raw(stream, buf.data, additional)
}

fn test_get_callback_fills_a_stream_on_read() {
	spec := AudioSpec{
		format:   audio_f32
		channels: 2
		freq:     48000
	}
	stream := create_audio_stream(&spec, &spec)
	assert stream != unsafe { nil }, get_error()
	defer {
		destroy_audio_stream(stream)
	}
	mut seen := &CallbackSeen{}
	assert set_audio_stream_get_callback(stream, fill_half, seen), get_error()
	mut out := []f32{len: 2 * 300}
	assert get_audio_stream_data(stream, mut out) == 300 * 8
	assert seen.calls >= 1
	assert seen.asked == 300 * 8
	assert out.all(it == 0.5)
}
