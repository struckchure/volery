module asset

import os
import sync
import volery.pkg.app

// Asset I/O (Bevy's `bevy_asset::io`): readers and writers behind named
// sources. A path's source is the part before `://` (`""`, the default
// source, for a plain path). Bevy's readers are async; these are blocking
// and run on the IO pool's threads (D12).

// AssetReader reads assets and their `.meta` files from a source (Bevy's
// `AssetReader`).
pub interface AssetReader {
	// read returns the bytes at `path`.
	read(path string) ![]u8
	// read_meta returns the bytes of `path`'s `.meta` file.
	read_meta(path string) ![]u8
	// read_directory lists the paths in directory `path` (relative to the
	// source's root, like `path`).
	read_directory(path string) ![]string
	// is_directory reports whether `path` is a directory.
	is_directory(path string) bool
}

// AssetWriter writes assets and their `.meta` files to a source (Bevy's
// `AssetWriter`).
pub interface AssetWriter {
	write(path string, bytes []u8) !
	write_meta(path string, bytes []u8) !
	remove(path string) !
	remove_meta(path string) !
	rename(old_path string, new_path string) !
	create_directory(path string) !
	remove_directory(path string) !
}

// meta_path returns the `.meta` path of `path`.
pub fn meta_path(path string) string {
	return path + '.meta'
}

// not_found is Bevy's `AssetReaderError::NotFound` message.
fn not_found(path string) IError {
	return error('Path not found: ${path}')
}

// FileAssetReader reads from a directory (Bevy's `FileAssetReader`).
pub struct FileAssetReader {
pub:
	root string
}

// FileAssetReader.new reads from `path`; a relative path is taken from
// `VOLERY_ASSET_ROOT` or the working directory, as `AssetPlugin` does.
pub fn FileAssetReader.new(path string) FileAssetReader {
	return FileAssetReader{absolute_root(path)}
}

fn absolute_root(path string) string {
	if os.is_abs_path(path) {
		return path
	}
	base := os.getenv_opt('VOLERY_ASSET_ROOT') or { os.getwd() }
	return os.join_path(base, path)
}

fn (r FileAssetReader) full(path string) string {
	return os.join_path(r.root, path)
}

pub fn (r FileAssetReader) read(path string) ![]u8 {
	return os.read_bytes(r.full(path)) or { return not_found(r.full(path)) }
}

pub fn (r FileAssetReader) read_meta(path string) ![]u8 {
	p := r.full(meta_path(path))
	return os.read_bytes(p) or { return not_found(p) }
}

pub fn (r FileAssetReader) read_directory(path string) ![]string {
	full := r.full(path)
	if !os.is_dir(full) {
		return not_found(full)
	}
	mut names := os.ls(full)!
	names.sort()
	return names.filter(!it.ends_with('.meta')).map(if path == '' { it } else { '${path}/${it}' })
}

pub fn (r FileAssetReader) is_directory(path string) bool {
	return os.is_dir(r.full(path))
}

// FileAssetWriter writes to a directory (Bevy's `FileAssetWriter`); parent
// directories are created as needed.
pub struct FileAssetWriter {
pub:
	root string
}

// FileAssetWriter.new writes to `path` (relative paths as for the reader).
pub fn FileAssetWriter.new(path string) FileAssetWriter {
	return FileAssetWriter{absolute_root(path)}
}

fn (w FileAssetWriter) full(path string) string {
	return os.join_path(w.root, path)
}

fn write_file_atomic(path string, bytes []u8) ! {
	os.mkdir_all(os.dir(path))!
	tmp := path + '.tmp'
	os.write_file_array(tmp, bytes)!
	os.mv(tmp, path)!
}

pub fn (w FileAssetWriter) write(path string, bytes []u8) ! {
	write_file_atomic(w.full(path), bytes)!
}

pub fn (w FileAssetWriter) write_meta(path string, bytes []u8) ! {
	write_file_atomic(w.full(meta_path(path)), bytes)!
}

pub fn (w FileAssetWriter) remove(path string) ! {
	os.rm(w.full(path))!
}

pub fn (w FileAssetWriter) remove_meta(path string) ! {
	os.rm(w.full(meta_path(path)))!
}

pub fn (w FileAssetWriter) rename(old_path string, new_path string) ! {
	os.mkdir_all(os.dir(w.full(new_path)))!
	os.mv(w.full(old_path), w.full(new_path))!
}

pub fn (w FileAssetWriter) create_directory(path string) ! {
	os.mkdir_all(w.full(path))!
}

pub fn (w FileAssetWriter) remove_directory(path string) ! {
	os.rmdir_all(w.full(path))!
}

// MemoryDir is an in-memory directory tree of files (Bevy's `memory::Dir`),
// shared by a `MemoryAssetReader` and a `MemoryAssetWriter`.
@[heap]
pub struct MemoryDir {
mut:
	mu    &sync.Mutex = sync.new_mutex()
	files map[string][]u8
}

// insert_asset adds or replaces the file at `path`.
pub fn (mut d MemoryDir) insert_asset(path string, bytes []u8) {
	d.mu.lock()
	d.files[path] = bytes.clone()
	d.mu.unlock()
}

// insert_meta adds or replaces `path`'s `.meta` file.
pub fn (mut d MemoryDir) insert_meta(path string, bytes []u8) {
	d.insert_asset(meta_path(path), bytes)
}

// get returns the file at `path`.
pub fn (d &MemoryDir) get(path string) ?[]u8 {
	mut m := d.mu
	m.lock()
	defer {
		m.unlock()
	}
	b := d.files[path] or { return none }
	return b.clone()
}

fn (mut d MemoryDir) remove(path string) bool {
	d.mu.lock()
	defer {
		d.mu.unlock()
	}
	if path in d.files {
		d.files.delete(path)
		return true
	}
	return false
}

fn (d &MemoryDir) paths() []string {
	mut m := d.mu
	m.lock()
	defer {
		m.unlock()
	}
	return d.files.keys()
}

// MemoryAssetReader reads from a `MemoryDir` (Bevy's `MemoryAssetReader`).
pub struct MemoryAssetReader {
pub:
	root &MemoryDir
}

pub fn (r MemoryAssetReader) read(path string) ![]u8 {
	return r.root.get(path) or { return not_found(path) }
}

pub fn (r MemoryAssetReader) read_meta(path string) ![]u8 {
	return r.root.get(meta_path(path)) or { return not_found(meta_path(path)) }
}

pub fn (r MemoryAssetReader) read_directory(path string) ![]string {
	prefix := if path == '' { '' } else { path + '/' }
	mut out := map[string]bool{}
	for p in r.root.paths() {
		if !p.starts_with(prefix) || p.ends_with('.meta') {
			continue
		}
		rest := p[prefix.len..]
		child := if rest.contains('/') { rest.all_before('/') } else { rest }
		out[prefix + child] = true
	}
	if out.len == 0 {
		return not_found(path)
	}
	mut names := out.keys()
	names.sort()
	return names
}

pub fn (r MemoryAssetReader) is_directory(path string) bool {
	prefix := if path == '' { '' } else { path + '/' }
	return r.root.paths().any(it.starts_with(prefix) && it.len > prefix.len)
}

// MemoryAssetWriter writes to a `MemoryDir`.
pub struct MemoryAssetWriter {
pub:
	root &MemoryDir
}

pub fn (w MemoryAssetWriter) write(path string, bytes []u8) ! {
	mut d := unsafe { w.root }
	d.insert_asset(path, bytes)
}

pub fn (w MemoryAssetWriter) write_meta(path string, bytes []u8) ! {
	mut d := unsafe { w.root }
	d.insert_meta(path, bytes)
}

pub fn (w MemoryAssetWriter) remove(path string) ! {
	mut d := unsafe { w.root }
	if !d.remove(path) {
		return not_found(path)
	}
}

pub fn (w MemoryAssetWriter) remove_meta(path string) ! {
	w.remove(meta_path(path))!
}

pub fn (w MemoryAssetWriter) rename(old_path string, new_path string) ! {
	b := w.root.get(old_path) or { return not_found(old_path) }
	mut d := unsafe { w.root }
	d.remove(old_path)
	d.insert_asset(new_path, b)
}

pub fn (w MemoryAssetWriter) create_directory(_ string) ! {}

pub fn (w MemoryAssetWriter) remove_directory(path string) ! {
	prefix := path + '/'
	mut d := unsafe { w.root }
	for p in d.paths() {
		if p.starts_with(prefix) {
			d.remove(p)
		}
	}
}

// EmbeddedAssetReader reads the server's embedded assets (`embedded://`,
// Bevy's `EmbeddedAssetRegistry`).
struct EmbeddedAssetReader {
	state &ServerState = unsafe { nil }
}

fn (r EmbeddedAssetReader) read(path string) ![]u8 {
	mut m := r.state.mu
	m.lock()
	defer {
		m.unlock()
	}
	return r.state.embedded[path] or { return not_found('embedded://${path}') }
}

fn (r EmbeddedAssetReader) read_meta(path string) ![]u8 {
	return r.read(meta_path(path))!
}

fn (r EmbeddedAssetReader) read_directory(_ string) ![]string {
	return error('embedded assets have no directories')
}

fn (r EmbeddedAssetReader) is_directory(_ string) bool {
	return false
}

// AssetSource is a named place assets come from (Bevy's `AssetSource`):
// its reader, an optional writer, and the reader and writer of its
// processed assets (the processor, `AssetMode.processed`).
pub struct AssetSource {
pub:
	id               string
	reader           AssetReader
	writer           ?AssetWriter
	processed_reader ?AssetReader
	processed_writer ?AssetWriter
	// watch: the server polls the source's files for changes (file sources
	// only).
	watch bool
}

// AssetSourceBuilder makes an `AssetSource` when the asset plugin builds
// (Bevy's `AssetSourceBuilder`).
pub struct AssetSourceBuilder {
pub:
	reader           fn () AssetReader @[required]
	writer           ?fn () AssetWriter
	processed_reader ?fn () AssetReader
	processed_writer ?fn () AssetWriter
}

// AssetSourceBuilder.platform_default reads (and writes) files under
// `path`, and the processed files under `processed_path` when given (Bevy's
// `platform_default`).
pub fn AssetSourceBuilder.platform_default(path string, processed_path ?string) AssetSourceBuilder {
	mut b := AssetSourceBuilder{
		reader: fn [path] () AssetReader {
			return FileAssetReader.new(path)
		}
		writer: fn [path] () AssetWriter {
			return FileAssetWriter.new(path)
		}
	}
	if pp := processed_path {
		b = AssetSourceBuilder{
			...b
			processed_reader: fn [pp] () AssetReader {
				return FileAssetReader.new(pp)
			}
			processed_writer: fn [pp] () AssetWriter {
				return FileAssetWriter.new(pp)
			}
		}
	}
	return b
}

// default_reader returns a function making the default file reader of
// `path` (Bevy's `AssetSource::get_default_reader`).
pub fn default_reader(path string) fn () AssetReader {
	return fn [path] () AssetReader {
		return FileAssetReader.new(path)
	}
}

fn (b AssetSourceBuilder) build(id string, watch bool) AssetSource {
	mut writer := ?AssetWriter(none)
	if f := b.writer {
		writer = f()
	}
	mut processed_reader := ?AssetReader(none)
	if f := b.processed_reader {
		processed_reader = f()
	}
	mut processed_writer := ?AssetWriter(none)
	if f := b.processed_writer {
		processed_writer = f()
	}
	return AssetSource{
		id:               id
		reader:           b.reader()
		writer:           writer
		processed_reader: processed_reader
		processed_writer: processed_writer
		watch:            watch
	}
}

// AssetSourceBuilders holds the sources registered before the asset plugin
// builds (Bevy's resource).
pub struct AssetSourceBuilders {
mut:
	builders map[string]AssetSourceBuilder
	order    []string
}

// register_asset_source adds a source named `id` (`""` replaces the
// default source), before or after `AssetPlugin` (Bevy's
// `App::register_asset_source`, which must come before it).
pub fn register_asset_source(mut a app.App, id string, b AssetSourceBuilder) {
	mut w := a.world_mut()
	if w.contains_resource[AssetServer]() {
		mut st := w.resource[AssetServer]().state
		st.add_source(b.build(id, false))
		return
	}
	if !w.contains_resource[AssetSourceBuilders]() {
		a.init_resource[AssetSourceBuilders]()
	}
	mut res := w.resource_mut[AssetSourceBuilders]()
	mut bs := res.get_mut()
	if id !in bs.builders {
		bs.order << id
	}
	bs.builders[id] = b
}

fn (mut st ServerState) add_source(s AssetSource) {
	st.mu.lock()
	st.sources[s.id] = s
	st.mu.unlock()
}

fn (st &ServerState) source(id string) !AssetSource {
	mut m := st.mu
	m.lock()
	defer {
		m.unlock()
	}
	return st.sources[id] or { return error('Asset source `${id}` does not exist') }
}

// get_source returns the source named `id` (`""` for the default).
pub fn (s &AssetServer) get_source(id string) !AssetSource {
	return s.state.source(id)!
}
