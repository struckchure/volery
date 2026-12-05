module asset

import volery.pkg.reflect

// Savers (Bevy's `saver.rs`): turn an asset back into bytes, together with
// the loader (and its settings) that reads those bytes back.

// SaveOutput is what a saver returns: the bytes to write and the `Load`
// action of the `.meta` written next to them (Bevy's `AssetSaver::save`
// returns the output loader's settings; the loader is `OutputLoader`).
pub struct SaveOutput {
pub:
	bytes           []u8
	loader          string // the output loader's type path
	loader_settings reflect.Value = reflect.unit()
}

// AssetSaver is implemented by savers of asset `A` with settings `S`:
//
//	fn (s &MySaver) save(asset &A, settings &S, path AssetPath) !SaveOutput
//
// (Bevy's trait; V reads the method at compile time, so this interface only
// documents it).

// save_using_saver saves `asset` at `path` with `saver` and `settings`,
// writing the bytes and a `.meta` that loads them back (Bevy's
// `save_using_saver`). The path's source must have a writer.
pub fn save_using_saver[V, A, S](server &AssetServer, saver &V, path string, asset &A, settings &S) ! {
	ap := AssetPath.parse(path)
	src := server.get_source(ap.source)!
	writer := src.writer or {
		return error('Asset source `${ap.source}` has no writer')
	}
	out := saver.save(asset, settings, ap)!
	writer.write(ap.path, out.bytes)!
	meta := AssetMeta.load(out.loader, out.loader_settings)
	writer.write_meta(ap.path, meta.serialize().bytes())!
}
