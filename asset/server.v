module asset

import os
import sync
import time
import volery.app
import volery.ecs
import volery.reflect
import volery.tasks

// AssetPath is `source://path/file.ext#Label` (Bevy's `AssetPath`).
pub struct AssetPath {
pub:
	source string // empty for the default (file) source
	path   string
	label  string
}

// AssetPath.parse parses an asset path.
pub fn AssetPath.parse(s string) AssetPath {
	mut source := ''
	mut rest := s
	if s.contains('://') {
		source = s.all_before('://')
		rest = s.all_after('://')
	}
	mut label := ''
	if rest.contains('#') {
		label = rest.all_after('#')
		rest = rest.all_before('#')
	}
	return AssetPath{source, rest, label}
}

// str returns the path in Bevy's form.
pub fn (p AssetPath) str() string {
	mut s := if p.source != '' { '${p.source}://${p.path}' } else { p.path }
	if p.label != '' {
		s += '#${p.label}'
	}
	return s
}

// extension returns the full extension (`scn.ron` for `a.scn.ron`).
pub fn (p AssetPath) extension() string {
	base := os.base(p.path)
	if !base.contains('.') {
		return ''
	}
	return base.all_after('.')
}

// LoadState is an asset's load state (Bevy's `LoadState`).
pub enum LoadState {
	not_loaded
	loading
	loaded
	failed
}

// LoadContext is what a loader sees (Bevy's `LoadContext`): the path,
// labelled sub-assets and nested reads.
pub struct LoadContext {
pub:
	path AssetPath
mut:
	server  &ServerState = unsafe { nil }
	labeled []Labeled
	deps    []string
}

struct Labeled {
	label    string
	type_idx int
	value    voidptr
}

// add_labeled_asset adds a sub-asset reachable as `path#label`.
pub fn (mut c LoadContext) add_labeled_asset[B](label string, value B) Handle[B] {
	mut p := &B{
		...value
	}
	c.labeled << Labeled{label, typeof[B]().idx, voidptr(p)}
	sub := AssetPath{c.path.source, c.path.path, label}
	mut st := c.server
	idx := st.reserve_path(sub.str(), typeof[B]().idx)
	return Handle[B]{AssetId[B]{
		index: idx
	}}
}

// read_asset_bytes reads another asset's bytes, inline (Bevy's nested
// immediate load; runs on the same IO thread, D12).
pub fn (mut c LoadContext) read_asset_bytes(path string) ![]u8 {
	c.deps << path
	return c.server.read_bytes(AssetPath.parse(path))!
}

// load requests another asset as a dependency and returns its handle.
pub fn (mut c LoadContext) load[B](path string) Handle[B] {
	c.deps << path
	mut st := c.server
	return st.load_typed[B](path)
}

type LoaderRun = fn (bytes []u8, meta ?reflect.Value, mut ctx LoadContext) !voidptr

struct LoaderEntry {
	type_idx   int
	type_path  string
	extensions []string
	run        LoaderRun = unsafe { nil }
}

struct AssetType {
	type_idx int
	insert   fn (index AssetIndex, value voidptr) = unsafe { nil }
	alloc    &IndexAllocator                      = unsafe { nil }
}

struct PathInfo {
mut:
	type_idx int
	index    AssetIndex
	state    LoadState
	mtime    i64
	from_dir bool
}

struct LoadResult {
	path     string
	type_idx int
	index    AssetIndex
	value    voidptr
	err      string
	labeled  []Labeled
}

// ServerState is the shared state of the asset server.
@[heap]
pub struct ServerState {
mut:
	mu        &sync.Mutex = sync.new_mutex()
	root      string
	embedded  map[string][]u8
	loaders   []LoaderEntry
	types     map[int]AssetType
	paths     map[string]PathInfo
	done      []LoadResult
	watch     bool
	last_scan i64
}

// AssetServer loads assets (Bevy's `AssetServer` resource).
pub struct AssetServer {
pub mut:
	state &ServerState = &ServerState{}
}

// load starts loading `path` as an `A` and returns its handle at once. A
// path already requested returns the same handle.
pub fn (s &AssetServer) load[A](path string) Handle[A] {
	mut st := s.state
	return st.load_typed[A](path)
}

// load_state returns the load state of a path.
pub fn (s &AssetServer) load_state(path string) LoadState {
	mut st := s.state
	st.mu.lock()
	defer {
		st.mu.unlock()
	}
	info := st.paths[path] or { return .not_loaded }
	return info.state
}

// is_loaded reports whether a path finished loading.
pub fn (s &AssetServer) is_loaded(path string) bool {
	return s.load_state(path) == .loaded
}

// get_handle returns the handle of an already requested path.
pub fn (s &AssetServer) get_handle[A](path string) ?Handle[A] {
	mut st := s.state
	st.mu.lock()
	defer {
		st.mu.unlock()
	}
	info := st.paths[path] or { return none }
	return Handle[A]{AssetId[A]{
		index: info.index
	}}
}

// reload requests `path` again (Bevy's `AssetServer::reload`).
pub fn (s &AssetServer) reload(path string) {
	mut st := s.state
	st.mu.lock()
	info := st.paths[path] or {
		st.mu.unlock()
		return
	}
	st.mu.unlock()
	st.spawn_load(path, info.type_idx, info.index)
}

// embed registers bytes under `embedded://path` (Bevy's
// `embedded_asset!`; pass `$embed_file('…').to_bytes()`).
pub fn (s &AssetServer) embed(path string, bytes []u8) {
	mut st := s.state
	st.mu.lock()
	st.embedded[path] = bytes
	st.mu.unlock()
}

fn (mut st ServerState) reserve_path(path string, type_idx int) AssetIndex {
	st.mu.lock()
	defer {
		st.mu.unlock()
	}
	if info := st.paths[path] {
		return info.index
	}
	t := st.types[type_idx] or { panic('asset: type ${type_idx} not initialised; call asset.init_asset first') }
	mut alloc := t.alloc
	idx := alloc.reserve()
	st.paths[path] = PathInfo{
		type_idx: type_idx
		index:    idx
		state:    .loading
	}
	return idx
}

fn (mut st ServerState) load_typed[A](path string) Handle[A] {
	type_idx := typeof[A]().idx
	st.mu.lock()
	if info := st.paths[path] {
		st.mu.unlock()
		return Handle[A]{AssetId[A]{
			index: info.index
		}}
	}
	st.mu.unlock()
	if path == '' {
		return Handle[A]{}
	}
	idx := st.reserve_path(path, type_idx)
	if AssetPath.parse(path).label == '' {
		st.spawn_load(path, type_idx, idx)
	}
	return Handle[A]{AssetId[A]{
		index: idx
	}}
}

fn (st &ServerState) file_path(p AssetPath) string {
	return os.join_path(st.root, p.path)
}

fn (st &ServerState) read_bytes(p AssetPath) ![]u8 {
	if p.source == 'embedded' {
		mut m := st.mu
		m.lock()
		b := st.embedded[p.path] or {
			m.unlock()
			return error('Path not found: embedded://${p.path}')
		}
		m.unlock()
		return b
	}
	if p.source != '' {
		return error('Asset source `${p.source}` does not exist')
	}
	return os.read_bytes(st.file_path(p)) or {
		return error('Path not found: ${st.file_path(p)}')
	}
}

fn (st &ServerState) find_loader(path AssetPath, type_idx int, meta ?reflect.Value) ?LoaderEntry {
	if m := meta {
		if asset := m.field('asset') {
			if loader := asset.field('loader') {
				for l in st.loaders {
					if l.type_path == loader.text {
						return l
					}
				}
			}
		}
	}
	ext := path.extension()
	mut found := ?LoaderEntry(none)
	// Full extension first, then shorter suffixes; last registered wins.
	mut e := ext
	for {
		for l in st.loaders {
			if e in l.extensions && (l.type_idx == type_idx || type_idx < 0) {
				found = l
			}
		}
		if found != none || !e.contains('.') {
			break
		}
		e = e.all_after('.')
	}
	return found
}

fn (mut st ServerState) spawn_load(path string, type_idx int, idx AssetIndex) {
	mut pool := tasks.io_pool()
	// A pointer, not `mut s := st`: that copies the struct, and results
	// pushed to the copy are lost.
	mut s := unsafe { &st }
	pool.spawn(fn [mut s, path, type_idx, idx] (_ int) {
		res := s.run_load(path, type_idx, idx)
		s.mu.lock()
		s.done << res
		s.mu.unlock()
	})
}

fn (mut st ServerState) run_load(path string, type_idx int, idx AssetIndex) LoadResult {
	ap := AssetPath.parse(path)
	bytes := st.read_bytes(ap) or {
		return LoadResult{
			path:     path
			type_idx: type_idx
			index:    idx
			err:      err.msg()
		}
	}
	mut meta := ?reflect.Value(none)
	if ap.source == '' {
		mp := st.file_path(ap) + '.meta'
		if os.exists(mp) {
			if text := os.read_file(mp) {
				if v := reflect.parse_ron(text) {
					meta = v
				}
			}
		}
	}
	loader := st.find_loader(ap, type_idx, meta) or {
		return LoadResult{
			path:     path
			type_idx: type_idx
			index:    idx
			err:      'No loader for `${path}` (extension `${ap.extension()}`)'
		}
	}
	mut ctx := LoadContext{
		path:   ap
		server: st
	}
	value := loader.run(bytes, meta, mut ctx) or {
		return LoadResult{
			path:     path
			type_idx: type_idx
			index:    idx
			err:      'Failed to load asset `${path}` with loader `${loader.type_path}`: ${err.msg()}'
		}
	}
	return LoadResult{
		path:     path
		type_idx: type_idx
		index:    idx
		value:    value
		labeled:  ctx.labeled
	}
}

// apply_results moves finished loads into storage (Bevy's
// `handle_internal_asset_events`, on the main thread).
fn (mut st ServerState) apply_results() []string {
	st.mu.lock()
	results := st.done.clone()
	st.done.clear()
	st.mu.unlock()
	mut failed := []string{}
	for r in results {
		if r.err != '' {
			st.set_state(r.path, .failed)
			failed << r.err
			continue
		}
		for l in r.labeled {
			sub := AssetPath{AssetPath.parse(r.path).source, AssetPath.parse(r.path).path, l.label}.str()
			sidx := st.reserve_path(sub, l.type_idx)
			if t := st.types[l.type_idx] {
				t.insert(sidx, l.value)
			}
			st.set_state(sub, .loaded)
		}
		if t := st.types[r.type_idx] {
			t.insert(r.index, r.value)
		}
		st.set_state(r.path, .loaded)
		if r.path in st.paths {
			ap := AssetPath.parse(r.path)
			if ap.source == '' {
				mtime := os.file_last_mod_unix(st.file_path(ap))
				st.mu.lock()
				mut info := st.paths[r.path]
				info.mtime = mtime
				st.paths[r.path] = info
				st.mu.unlock()
			}
		}
	}
	return failed
}

fn (mut st ServerState) set_state(path string, s LoadState) {
	st.mu.lock()
	if mut info := st.paths[path] {
		info.state = s
		st.paths[path] = info
	}
	st.mu.unlock()
}

// scan_changes reloads files whose modification time changed, at most
// every 300 ms (Bevy's watcher debounce). Polling keeps the engine pure V.
fn (mut st ServerState) scan_changes() {
	now := time.now().unix_milli()
	if now - st.last_scan < 300 {
		return
	}
	st.last_scan = now
	st.mu.lock()
	mut changed := []string{}
	for path, info in st.paths {
		ap := AssetPath.parse(path)
		if ap.source != '' || ap.label != '' || info.state != .loaded {
			continue
		}
		m := os.file_last_mod_unix(st.file_path(ap))
		if m != info.mtime {
			changed << path
		}
	}
	st.mu.unlock()
	for path in changed {
		st.mu.lock()
		mut info := st.paths[path]
		info.state = .loading
		st.paths[path] = info
		st.mu.unlock()
		st.spawn_load(path, info.type_idx, info.index)
	}
}

// AssetPlugin sets up the server (Bevy's `AssetPlugin`).
pub struct AssetPlugin {
pub:
	file_path         string = 'assets'
	watch_for_changes bool
}

// build inserts the `AssetServer` and its systems.
pub fn (p AssetPlugin) build(mut a app.App) {
	mut root := p.file_path
	if !os.is_abs_path(root) {
		base := os.getenv_opt('VOLERY_ASSET_ROOT') or { os.getwd() }
		root = os.join_path(base, root)
	}
	mut watch := p.watch_for_changes
	$if volery_hot_reload ? {
		watch = true
	}
	server := AssetServer{
		state: &ServerState{
			root:  root
			watch: watch
		}
	}
	a.insert_resource(server)
	a.add_systems(app.pre_update, ecs.system(HandleInternalAssetEvents{}))
}

// HandleInternalAssetEvents applies finished loads and hot reloads.
pub struct HandleInternalAssetEvents {
mut:
	server ecs.Res[AssetServer]
}

// run applies the results of finished loads.
pub fn (mut s HandleInternalAssetEvents) run() ! {
	mut st := s.server.get().state
	for msg in st.apply_results() {
		eprintln('ERROR volery.asset: ${msg}')
	}
	if st.watch {
		st.scan_changes()
	}
}

// init_asset registers asset type `A`: its `Assets[A]` resource, its
// `AssetEvent[A]` messages and the event system (Bevy's
// `App::init_asset`). V cannot add methods to `App` from this module.
pub fn init_asset[A](mut a app.App) {
	mut w := a.world_mut()
	if w.contains_resource[Assets[A]]() {
		return
	}
	assets := Assets.new[A]()
	store_ptr := voidptr(assets.store)
	server := w.resource[AssetServer]()
	mut st := server.state
	st.mu.lock()
	st.types[typeof[A]().idx] = AssetType{
		type_idx: typeof[A]().idx
		// The store is captured as a `voidptr`: a closure capturing a
		// generic pointer miscompiles on the pinned V.
		insert:   fn [store_ptr] [A](index AssetIndex, value voidptr) {
			mut store := unsafe { &Store[A](store_ptr) }
			v := unsafe { *(&A(value)) }
			store.insert_at(index, v)
		}
		alloc:    assets.store.allocator
	}
	st.mu.unlock()
	a.insert_resource(assets)
	a.add_message[AssetEvent[A]]()
	a.add_systems(app.post_update, ecs.system(AssetEvents[A]{}))
}

// AssetEvents writes queued asset events as messages (Bevy's
// `Assets::asset_events`).
pub struct AssetEvents[A] {
mut:
	assets ecs.Res[Assets[A]]
	writer ecs.MessageWriter[AssetEvent[A]]
}

// run writes the events.
pub fn (mut s AssetEvents[A]) run() ! {
	mut store := s.assets.get().store
	for ev in store.take_events() {
		s.writer.write(ev)
		if ev.kind == .added {
			s.writer.write(AssetEvent[A]{.loaded_with_dependencies, ev.id})
		}
	}
}

// register_loader registers a loader for asset type `A` with settings `S`.
// `L` has `fn (l &L) extensions() []string` and
// `fn (l &L) load(bytes []u8, settings &S, mut ctx LoadContext) !A`
// (Bevy's `AssetLoader`, blocking, run on the IO pool, D12).
pub fn register_loader[L, A, S](mut a app.App, loader L) {
	mut w := a.world_mut()
	server := w.resource[AssetServer]()
	mut st := server.state
	l := &L{
		...loader
	}
	entry := LoaderEntry{
		type_idx:   typeof[A]().idx
		type_path:  reflect.type_path[L]()
		extensions: l.extensions()
		run:        fn [l] [L, A, S](bytes []u8, meta ?reflect.Value, mut ctx LoadContext) !voidptr {
			mut settings := S{}
			if m := meta {
				if asset := m.field('asset') {
					if sv := asset.field('settings') {
						settings = reflect.from_value[S](sv) or { S{} }
					}
				}
			}
			value := l.load(bytes, &settings, mut ctx)!
			mut p := &A{
				...value
			}
			return voidptr(p)
		}
	}
	st.mu.lock()
	st.loaders << entry
	st.mu.unlock()
}
