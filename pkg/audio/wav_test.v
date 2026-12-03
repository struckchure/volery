module audio

import math
import os
import time
import volery.pkg.app
import volery.pkg.asset

// WAV through `AudioLoader` (T10k). With `-d volery_wav` the fixture loads
// and plays; without it, `.wav` is not claimed and decoding fails clearly.
//
//	v -nocache -d volery_wav test pkg/audio/wav_test.v

const wav_assets = os.real_path(os.join_path(@DIR, '..', '..', 'assets'))

fn test_wav_extension_follows_the_flag() {
	exts := AudioLoader{}.extensions()
	$if volery_wav ? {
		assert 'wav' in exts
	} $else {
		assert 'wav' !in exts
		b := os.read_bytes(os.join_path(wav_assets, 'fixtures', 'audio', 'sine440.wav'))!
		assert looks_like_wav(b)
		decode_wav(b) or {
			assert err.msg().contains('volery_wav')
			return
		}
		assert false
	}
}

fn test_wav_fixture_loads_and_plays() {
	$if volery_wav ? {
		mut a := app.App.new()
		a.add_plugins(asset.AssetPlugin{
			file_path: wav_assets
		})
		a.add_plugins(AudioPlugin{
			backend: .manual
		})
		server := a.world().resource[asset.AssetServer]()
		h := server.load[AudioSource]('fixtures/audio/sine440.wav')
		mut w := a.world_mut()
		e := w.spawn(AudioPlayer.new(h))
		for _ in 0 .. 2000 {
			a.update()
			if _ := a.world().get[AudioSink](e) {
				break
			}
			time.sleep(time.millisecond)
		}
		assert a.world().get[AudioSink](e) != none
		mut m := a.world().resource[AudioOutput]().mixer
		mut out := []f32{len: 12 * 1024 * 2}
		m.render(mut out)
		a.update()
		assert a.world().get[AudioSink](e)?.empty()
		mut peak := f64(0)
		mut sum := f64(0)
		for x in out[..12000 * 2] {
			peak = math.max(peak, math.abs(f64(x)))
			sum += f64(x) * f64(x)
		}
		assert math.abs(peak - 0.5) < 1e-6
		assert math.abs(math.sqrt(sum / 24000) - 0.353553) < 1e-6
		assert out[12000 * 2..].all(it == 0)
		// The Ogg fixture still loads by its content.
		ogg := decode_vorbis(os.read_bytes(os.join_path(wav_assets, 'fixtures', 'audio',
			'sine440.ogg'))!)!
		assert ogg.frames == 24000
		a.shutdown()
	}
}

// wav_test_imports uses the imports the `-d volery_wav` tests need, so the
// file builds with `-W` without the flag (V reports unused imports as errors).
fn wav_test_imports() {
	_ = math.pi
	_ = time.second
	_ = sizeof(app.App)
	_ = sizeof(asset.AssetPlugin)
}
