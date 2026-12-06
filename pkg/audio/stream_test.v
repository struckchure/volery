module audio

import math
import os

// A streamed Ogg Vorbis clip (decoded while it plays) sounds the same as the
// decoded clip: plain, looping across its end, slowed down (a frame read
// again after the next one) and after a seek.

const stream_fixture = os.join_path(@DIR, '..', '..', 'assets', 'fixtures', 'audio', 'sine440.ogg')

fn render_both(o PlayOptions, frames int, seek_to f64) ([]f32, []f32) {
	bytes := os.read_bytes(stream_fixture) or { panic(err) }
	decoded := decode_vorbis(bytes) or { panic(err) }
	streamed := load_vorbis_streaming_after(bytes, 0) or { panic(err) }
	assert !decoded.is_streamed()
	assert streamed.is_streamed()
	assert streamed.frames == decoded.frames
	mut outs := [][]f32{}
	for src in [decoded, streamed] {
		mut m := Mixer.new() or { panic(err) }
		id := m.play_with(&src, 1, o) or { panic(err) }
		mut out := []f32{len: frames * 2}
		if seek_to > 0 {
			mut first := []f32{len: 256 * 2}
			m.render(mut first)
			m.seek(id, seek_to)
		}
		m.render(mut out)
		m.poll()
		m.shutdown()
		outs << out
	}
	return outs[0], outs[1]
}

fn assert_same(a []f32, b []f32) {
	assert a.len == b.len
	mut nonzero := false
	for i in 0 .. a.len {
		assert math.abs(a[i] - b[i]) < 1e-5, 'sample ${i}: ${b[i]} != ${a[i]}'
		nonzero = nonzero || a[i] != 0
	}
	assert nonzero
}

fn test_streamed_clip_plays_like_decoded() {
	a, b := render_both(PlayOptions{}, 30000, 0)
	assert_same(a, b)
}

fn test_streamed_clip_loops_like_decoded() {
	a, b := render_both(PlayOptions{ looping: true }, 60000, 0)
	assert_same(a, b)
}

fn test_streamed_clip_slowed_down_like_decoded() {
	a, b := render_both(PlayOptions{ speed: 0.37 }, 20000, 0)
	assert_same(a, b)
}

fn test_streamed_clip_seeks_like_decoded() {
	a, b := render_both(PlayOptions{}, 8000, 0.3)
	assert_same(a, b)
}
