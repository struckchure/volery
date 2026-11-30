module audio

import math

// The kernel offline: the same `MixerCore.mix` the device callback runs,
// driven through `Mixer.render`.

fn new_mixer(cfg MixerConfig) &Mixer {
	return Mixer.new(cfg) or { panic(err) }
}

fn mono(samples []f32, rate int) AudioSource {
	return AudioSource.from_pcm(samples, 1, rate) or { panic(err) }
}

fn render(mut m Mixer, frames int) []f32 {
	mut out := []f32{len: frames * 2}
	m.render(mut out)
	return out
}

fn test_silence_without_voices() {
	mut m := new_mixer()
	out := render(mut m, 256)
	for x in out {
		assert x == 0
	}
	m.shutdown()
}

fn test_mono_plays_on_both_channels_with_exact_end() {
	mut m := new_mixer()
	src := mono([f32(0.1), 0.2, 0.3, 0.4, 0.5], 48000)
	id := m.play(&src, 1, 1, 7)!
	assert m.active_voices() == 1
	out := render(mut m, 8)
	assert out[..10] == [f32(0.1), 0.1, 0.2, 0.2, 0.3, 0.3, 0.4, 0.4, 0.5, 0.5]
	for x in out[10..] {
		assert x == 0
	}
	// Retired in the callback that rendered its last frame.
	r := m.poll()
	assert r.len == 1
	assert r[0].voice == id
	assert r[0].owner == 7
	assert !r[0].stopped
	assert m.active_voices() == 0
	assert m.is_retired(id)
	m.shutdown()
}

fn test_end_boundary_across_callbacks() {
	mut m := new_mixer()
	src := mono([]f32{len: 10, init: f32(index + 1) / 100}, 48000)
	m.play(&src, 1, 1, 0)!
	a := render(mut m, 4)
	assert m.poll().len == 0
	b := render(mut m, 4)
	assert m.poll().len == 0
	c := render(mut m, 4)
	assert a[6] == f32(0.04) && b[0] == f32(0.05) && c[2] == f32(0.10)
	assert c[4] == 0 && c[6] == 0
	assert m.poll().len == 1
	m.shutdown()
}

fn test_stereo_keeps_channels() {
	mut m := new_mixer()
	src := AudioSource.from_pcm([f32(0.25), -0.25, 0.5, -0.5], 2, 48000)!
	m.play(&src, 1, 1, 0)!
	out := render(mut m, 3)
	assert out == [f32(0.25), -0.25, 0.5, -0.5, 0, 0]
	m.shutdown()
}

fn test_gain() {
	mut m := new_mixer()
	src := mono([f32(0.5), 0.5], 48000)
	m.play(&src, 0.5, 1, 0)!
	out := render(mut m, 2)
	assert out == [f32(0.25), 0.25, 0.25, 0.25]
	m.shutdown()
}

fn test_two_voices_sum_and_clamp() {
	mut m := new_mixer()
	a := mono([f32(0.75), 0.25, -0.75], 48000)
	b := mono([f32(0.5), 0.25, -0.5], 48000)
	m.play(&a, 1, 1, 1)!
	m.play(&b, 1, 1, 2)!
	out := render(mut m, 3)
	// 1.25 clamps to 1, 0.5 passes, -1.25 clamps to -1.
	assert out == [f32(1), 1, 0.5, 0.5, -1, -1]
	assert m.poll().len == 2
	m.shutdown()
}

fn test_linear_resampling_upsamples() {
	// A 24 kHz clip on a 48 kHz output: every other frame is a midpoint.
	mut m := new_mixer()
	src := mono([f32(0), 0.5, 1, 0.5], 24000)
	m.play(&src, 1, 1, 0)!
	out := render(mut m, 10)
	left := []f32{len: 10, init: out[2 * index]}
	assert left[..8] == [f32(0), 0.25, 0.5, 0.75, 1, 0.75, 0.5, 0.5]
	assert left[8] == 0 && left[9] == 0
	m.shutdown()
}

fn test_linear_resampling_downsamples_and_speed() {
	// 96 kHz on 48 kHz takes every other frame; speed 2 at 48 kHz does too.
	for rate_speed in [[96000, 1], [48000, 2]] {
		mut m := new_mixer()
		src := mono([f32(0), 0.1, 0.2, 0.3, 0.4, 0.5], rate_speed[0])
		m.play(&src, 1, f32(rate_speed[1]), 0)!
		out := render(mut m, 4)
		assert out == [f32(0), 0, 0.2, 0.2, 0.4, 0.4, 0, 0]
		assert m.poll().len == 1
		m.shutdown()
	}
}

fn test_fractional_step_interpolates() {
	// 44.1 kHz on 48 kHz: step 0.91875.
	mut m := new_mixer()
	src := mono([]f32{len: 100, init: f32(index) / 100}, 44100)
	m.play(&src, 1, 1, 0)!
	out := render(mut m, 8)
	for f in 0 .. 8 {
		want := f64(f) * 44100.0 / 48000.0 / 100.0
		assert math.abs(f64(out[2 * f]) - want) < 1e-6
	}
	m.shutdown()
}

fn test_stop_retires_and_is_idempotent() {
	mut m := new_mixer()
	src := mono([]f32{len: 1000, init: 0.5}, 48000)
	id := m.play(&src, 1, 1, 3)!
	render(mut m, 10)
	m.stop(id)
	m.stop(id)
	assert m.poll().len == 0 // not acknowledged yet
	out := render(mut m, 10)
	for x in out {
		assert x == 0
	}
	r := m.poll()
	assert r.len == 1 && r[0].stopped && r[0].owner == 3
	// A stale id does nothing to the recycled slot.
	id2 := m.play(&src, 1, 1, 4)!
	assert id2.slot == id.slot && id2.generation != id.generation
	m.stop(id)
	out2 := render(mut m, 4)
	assert out2[0] == 0.5
	assert m.poll().len == 0
	m.shutdown()
}

fn test_voice_pool_saturation_rejects_play() {
	mut m := new_mixer(voices: 2)
	src := mono([]f32{len: 100, init: 0.1}, 48000)
	m.play(&src, 1, 1, 0)!
	m.play(&src, 1, 1, 0)!
	m.play(&src, 1, 1, 0) or {
		assert (err as PlayError).reason == .voices_full
		m.shutdown()
		return
	}
	assert false
}

fn test_queue_saturation_rejects_play_but_never_drops_stop() {
	mut m := new_mixer(voices: 8, command_capacity: 2)
	src := mono([]f32{len: 1000, init: 0.1}, 48000)
	a := m.play(&src, 1, 1, 0)!
	b := m.play(&src, 1, 1, 0)!
	m.play(&src, 1, 1, 0) or { assert (err as PlayError).reason == .queue_full }
	// The ring is full: both stops go to the ledger.
	m.stop(a)
	m.stop(b)
	assert m.pending_stop_count() == 2
	render(mut m, 1) // drains the two plays
	assert m.poll().len == 0
	assert m.pending_stop_count() == 0 // both stops now in the ring
	render(mut m, 1)
	r := m.poll()
	assert r.len == 2 && r.all(it.stopped)
	assert m.active_voices() == 0
	m.shutdown()
}

fn test_natural_finish_while_stop_is_ledgered() {
	mut m := new_mixer(voices: 4, command_capacity: 2)
	short := mono([f32(0.1)], 48000)
	long := mono([]f32{len: 100, init: 0.1}, 48000)
	a := m.play(&short, 1, 1, 0)!
	m.play(&long, 1, 1, 0)!
	m.stop(a)
	assert m.pending_stop_count() == 1
	render(mut m, 4)
	r := m.poll()
	assert r.len == 1 && r[0].voice == a
	assert m.pending_stop_count() == 0
	m.shutdown()
}

fn test_invalid_play_is_rejected() {
	mut m := new_mixer()
	src := mono([f32(0.1)], 48000)
	m.play(&src, 1, 0, 0) or { assert (err as PlayError).reason == .invalid }
	m.play(&AudioSource{}, 1, 1, 0) or { assert (err as PlayError).reason == .invalid }
	assert m.active_voices() == 0
	m.shutdown()
}

fn test_shutdown_is_idempotent_and_one_shot() {
	mut m := new_mixer()
	src := mono([]f32{len: 100, init: 0.1}, 48000)
	id := m.play(&src, 1, 1, 0)!
	m.shutdown()
	m.shutdown()
	assert m.is_shut_down()
	assert m.active_voices() == 0
	m.stop(id)
	assert m.poll().len == 0
	mut out := []f32{len: 4, init: 9}
	m.render(mut out)
	assert out[0] == 9
	m.play(&src, 1, 1, 0) or {
		assert (err as PlayError).reason == .closed
		return
	}
	assert false
}

fn test_config_is_validated() {
	Mixer.new(voices: 0) or { return }
	assert false
}

fn test_kernel_does_not_allocate() {
	mut m := new_mixer()
	src := mono([]f32{len: 48000, init: f32(index % 100) / 100}, 44100)
	for _ in 0 .. 8 {
		m.play(&src, 0.5, 1.5, 0)!
	}
	mut out := []f32{len: 2048}
	m.render(mut out)
	before := gc_heap_usage().total_bytes
	for _ in 0 .. 200 {
		m.core.mix(out.data, 1024)
	}
	after := gc_heap_usage().total_bytes
	assert after == before, 'the kernel allocated ${after - before} bytes'
	m.shutdown()
}
