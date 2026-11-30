module audio

import math
import os
import time
import volery.pkg.app
import volery.pkg.asset

// The fixture through the asset machinery (decoded on the IO pool), then
// through the production mixer offline. Reference statistics:
// assets/fixtures/audio/README.md.

const assets_dir = os.real_path(os.join_path(@DIR, '..', '..', 'assets'))
const fixture_path = 'fixtures/audio/sine440.ogg'

fn loader_app(dir string) &app.App {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{
		file_path: dir
	})
	asset.init_asset[AudioSource](mut a)
	asset.register_loader[AudioLoader, AudioSource, AudioLoaderSettings](mut a, AudioLoader{})
	return a
}

fn wait_for(mut a app.App, path string) asset.LoadState {
	for _ in 0 .. 1000 {
		a.update()
		st := a.world().resource[asset.AssetServer]().load_state(path)
		if st in [.loaded, .failed] {
			return st
		}
		time.sleep(2 * time.millisecond)
	}
	return .loading
}

fn stats(x []f32) (f64, f64) {
	mut peak := f64(0)
	mut sum := f64(0)
	for s in x {
		peak = math.max(peak, math.abs(f64(s)))
		sum += f64(s) * f64(s)
	}
	return peak, math.sqrt(sum / f64(x.len))
}

fn test_fixture_loads_through_asset_server() {
	mut a := loader_app(assets_dir)
	server := a.world().resource[asset.AssetServer]()
	h := server.load[AudioSource](fixture_path)
	server.pin(h.id)!
	assert wait_for(mut a, fixture_path) == .loaded
	src := a.world().resource[asset.Assets[AudioSource]]().get_handle(h)?
	assert src.frames == 24000
	assert src.channels == 2
	assert src.sample_rate == 48000
	assert math.abs(src.duration_secs() - 0.5) < 1e-9
}

fn test_corrupt_file_fails_the_load() {
	dir := os.join_path(os.temp_dir(), 'volery_audio_source_test')
	os.rmdir_all(dir) or {}
	os.mkdir_all(dir)!
	os.write_file(os.join_path(dir, 'bad.ogg'), 'not an ogg stream at all')!
	mut a := loader_app(dir)
	server := a.world().resource[asset.AssetServer]()
	h := server.load[AudioSource]('bad.ogg')
	server.pin(h.id)!
	assert wait_for(mut a, 'bad.ogg') == .failed
	assert a.world().resource[asset.Assets[AudioSource]]().get_handle(h) == none
}

fn test_fixture_mixes_offline_to_reference_stats() {
	src := decode_vorbis(os.read_bytes(os.join_path(assets_dir, fixture_path))!)!
	mut m := Mixer.new()!
	id := m.play(&src, 1, 1, 0)!
	mut out := []f32{}
	mut chunk := []f32{len: 1024 * 2}
	mut rendered := 0
	for !m.is_retired(id) {
		m.render(mut chunk)
		out << chunk
		rendered += 1024
		m.poll()
		assert rendered < 48000
	}
	// 24000 frames in 1024-frame callbacks: 24 callbacks, the last one
	// partly silent.
	assert rendered == 24 * 1024
	for x in out[24000 * 2..] {
		assert x == 0
	}
	peak, rms := stats(out[..24000 * 2])
	assert math.abs(peak - 0.505354) < 1e-5, '${peak}'
	assert math.abs(rms - 0.353457) < 1e-5, '${rms}'
	m.shutdown()
}

fn test_fixture_resamples_to_44100() {
	src := decode_vorbis(os.read_bytes(os.join_path(assets_dir, fixture_path))!)!
	mut m := Mixer.new(sample_rate: 44100)!
	m.play(&src, 1, 1, 0)!
	mut out := []f32{len: 23000 * 2}
	m.render(mut out)
	assert m.poll().len == 1
	// 24000 frames at 48 kHz last 22050 frames at 44.1 kHz (one more when
	// the f64 position lands just under the end).
	mut last := 0
	for f in 0 .. 23000 {
		if out[2 * f] != 0 {
			last = f
		}
	}
	assert last in [22049, 22050], '${last}'
	peak, rms := stats(out[..22050 * 2])
	assert math.abs(peak - 0.5) < 0.02
	assert math.abs(rms - 0.35355) < 0.01
	m.shutdown()
}

fn test_from_pcm_validates() {
	AudioSource.from_pcm([f32(0)], 3, 48000) or {
		AudioSource.from_pcm([f32(0), 0, 0], 2, 48000) or {
			AudioSource.from_pcm([f32(0)], 1, 0) or { return }
		}
	}
	assert false
}
