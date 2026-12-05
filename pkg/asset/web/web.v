// Package web adds the `http` and `https` asset sources (Bevy's
// `bevy_asset::io::web`): an asset path that starts with `http://` or
// `https://` is downloaded with `net.http`.
//
// Like Bevy's `http`, `https` and `web_asset_cache` cargo features, the
// sources are compiled in with `-d volery_http` and `-d volery_https`, and
// `-d volery_web_asset_cache` keeps downloads in `.web-asset-cache/` (never
// invalidated). The module is separate from `asset` so that only programs
// that use it build `net.http`.
module web

import hash.fnv1a
import net.http
import os
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.log as vlog

const logger = vlog.target('volery.asset.web')

// cache_dir is where `-d volery_web_asset_cache` keeps downloads (Bevy's
// `CACHE_DIR`), relative to the working directory.
pub const cache_dir = '.web-asset-cache'

// WebAssetPlugin adds the `http` and `https` asset sources (Bevy's
// plugin). It may come before or after `AssetPlugin`.
//
// Be careful where URLs come from: a URL can point the asset loaders at
// hostile data or at an enormous download.
pub struct WebAssetPlugin {
pub:
	// silence_startup_warning drops the warning above.
	silence_startup_warning bool
}

pub fn (p WebAssetPlugin) build(mut a app.App) {
	if !p.silence_startup_warning {
		logger.warn("WebAssetPlugin is potentially insecure! Make sure to verify asset URLs are safe to load before loading them. If you promise you know what you're doing, you can silence this warning by setting silence_startup_warning: true in the WebAssetPlugin construction.")
	}
	$if volery_http ? {
		register(mut a, .http)
	}
	$if volery_https ? {
		register(mut a, .https)
	}
}

// register adds the source for `scheme`, reading and processed-reading
// from the web (Bevy registers the same reader for both).
pub fn register(mut a app.App, scheme Scheme) {
	asset.register_asset_source(mut a, scheme.str(), asset.AssetSourceBuilder{
		reader:           fn [scheme] () asset.AssetReader {
			return WebAssetReader{scheme}
		}
		processed_reader: fn [scheme] () asset.AssetReader {
			return WebAssetReader{scheme}
		}
	})
}

// Scheme is the URL scheme of a web source.
pub enum Scheme {
	http
	https
}

// WebAssetReader reads asset paths as URLs (Bevy's reader).
pub struct WebAssetReader {
pub:
	scheme Scheme
}

fn (r WebAssetReader) uri(path string) string {
	return '${r.scheme}://${path}'
}

pub fn (r WebAssetReader) read(path string) ![]u8 {
	return get(r.uri(path))
}

pub fn (r WebAssetReader) read_meta(path string) ![]u8 {
	return get(r.uri(asset.meta_path(path)))
}

// read_directory fails: the web has no directories to list.
pub fn (r WebAssetReader) read_directory(path string) ![]string {
	return error('Path not found: ${r.uri(path)}')
}

pub fn (r WebAssetReader) is_directory(_ string) bool {
	return false
}

// get downloads `uri` (Bevy's `get`): 404 is "not found", other statuses
// of 400 and above are HTTP errors.
fn get(uri string) ![]u8 {
	$if volery_web_asset_cache ? {
		if data := try_load_from_cache(cache_dir, uri) {
			return data
		}
	}
	resp := http.get(uri) or {
		return error('unexpected error while loading asset ${uri}: ${err.msg()}')
	}
	if resp.status_code == 404 {
		return error('Path not found: ${uri}')
	}
	if resp.status_code >= 400 {
		return error('Encountered HTTP status ${resp.status_code} when loading asset')
	}
	data := resp.body.bytes()
	$if volery_web_asset_cache ? {
		save_to_cache(cache_dir, uri, data) or {
			logger.warn('could not cache ${uri}: ${err.msg()}')
		}
	}
	return data
}

// url_to_hash names a cached download (Bevy hashes with Rust's
// `DefaultHasher`; here FNV-1a, also as hex).
fn url_to_hash(url string) string {
	return fnv1a.sum64_string(url).hex()
}

fn try_load_from_cache(dir string, url string) ?[]u8 {
	return os.read_bytes(os.join_path(dir, url_to_hash(url))) or { return none }
}

fn save_to_cache(dir string, url string, data []u8) ! {
	os.mkdir_all(dir)!
	os.write_file_array(os.join_path(dir, url_to_hash(url)), data)!
}
