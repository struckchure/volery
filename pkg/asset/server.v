module asset

import os
import sync
import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.reflect
import volery.pkg.tasks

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
	server &ServerState = unsafe { nil }
	// settings_transform changes the loader's settings after the `.meta`
	// ones are read (`load_with_settings`).
	settings_transform ?fn (settings voidptr)
	// settings_value replaces the loader's settings with a given value
	// (`LoadContext.load_with_settings_value`).
	settings_value ?SettingsValue
	// processor is set while the processor runs the loader; `load_value`
	// then processes dependencies first and records them.
	processor            &AssetProcessor = unsafe { nil }
	process_dependencies []ProcessDependencyInfo
	labeled              []Labeled
	deps                 []string
	request              u64
}

struct Labeled {
	label    string
	type_idx int
	value    voidptr
	index    AssetIndex
}

// add_labeled_asset adds a sub-asset reachable as `path#label`.
// Empty labels return the default handle, never a root self-claim.
pub fn (mut c LoadContext) add_labeled_asset[B](label string, value B) Handle[B] {
	idx := c.reserve_label(label, typeof[B]().idx) or { return Handle[B]{} }
	mut p := &B{
		...value
	}
	c.labeled << Labeled{label, typeof[B]().idx, voidptr(p), idx}
	return Handle[B]{AssetId[B]{
		index: idx
	}}
}

// reserve_label reserves the index of the sub-asset `path#label` of type
// `type_idx` and holds it for this request; none when the request is no
// longer live or the label is empty.
fn (mut c LoadContext) reserve_label(label string, type_idx int) ?AssetIndex {
	if label == '' {
		return none
	}
	sub := AssetPath{c.path.source, c.path.path, label}
	mut st := c.server
	st.mu.lock()
	if !st.request_live_locked(c.path.str(), c.request) {
		st.mu.unlock()
		return none
	}
	if sub.str() !in st.paths && !st.request_live_mode_locked(c.path.str(), c.request, false) {
		st.mu.unlock()
		return none
	}
	mut idx := AssetIndex{}
	for {
		idx = st.reserve_path_locked(sub.str(), type_idx)
		entry := st.types[type_idx] or { panic('asset: label type unregistered') }
		mut allocator := entry.alloc
		if hold := allocator.hold(idx) {
			st.publish_pending_locked(PendingDependency{
				parent:  c.path.str()
				request: c.request
				id:      UntypedAssetId{
					type_idx: type_idx
					index:    idx
				}
				hold:    hold
			})
			break
		}
		st.paths.delete(sub.str())
		st.index_paths.delete('${type_idx}:${idx.to_bits()}')
	}
	mut info := st.paths[sub.str()]
	if info.producer != c.request {
		st.request_labels[c.request] << sub.str()
	}
	info.producer = c.request
	st.paths[sub.str()] = info
	st.mu.unlock()
	return idx
}

// read_asset_bytes reads another asset's bytes, inline (Bevy's nested
// immediate load; runs on the same IO thread, D12).
pub fn (mut c LoadContext) read_asset_bytes(path string) ![]u8 {
	c.deps << path
	return c.server.read_bytes(AssetPath.parse(path))!
}

// load requests another asset as a dependency and returns its handle.
// Self-root loads cannot keep abandoned jobs alive via pending self-claims.
pub fn (mut c LoadContext) load[B](path string) Handle[B] {
	if path == c.path.str() {
		return Handle[B]{}
	}
	c.deps << path
	mut st := c.server
	if !st.request_live(c.path.str(), c.request) {
		return Handle[B]{}
	}
	return st.load_dependency[B](path, c.path.str(), c.request, false)
}

// load_with_settings_value requests another asset as a dependency, loaded
// with `settings` as its loader's settings (Bevy's nested
// `load_builder().with_settings(..)`, as a value: a glTF file passes its
// texture's sampler and colour space this way). The first request of a path
// decides its settings, as in Bevy.
pub fn (mut c LoadContext) load_with_settings_value[B, S](path string, settings S) Handle[B] {
	if path == c.path.str() {
		return Handle[B]{}
	}
	mut st := c.server
	st.mu.lock()
	if path !in st.settings_values {
		st.settings_values[path] = SettingsValue{
			data:  voidptr(&S{
				...settings
			})
			apply: assign_settings[S]
		}
	}
	st.mu.unlock()
	return c.load[B](path)
}

// has_loader_for reports whether a loader of `B` is registered for `path`'s
// extension, so a loader can choose between loading a file as its own asset
// and keeping a copy of its own.
pub fn (c &LoadContext) has_loader_for[B](path string) bool {
	st := c.server
	if st == unsafe { nil } {
		return false
	}
	st.mu.lock()
	defer {
		st.mu.unlock()
	}
	_ := st.find_loader(AssetPath.parse(path), typeof[B]().idx, none) or { return false }
	return true
}

// SettingsValue is a loader settings value and how to copy it, without a
// closure (closures are a fixed pool on the web).
struct SettingsValue {
	data  voidptr
	apply fn (dst voidptr, src voidptr) = unsafe { nil }
}

fn assign_settings[S](dst voidptr, src voidptr) {
	unsafe {
		*(&S(dst)) = *(&S(src))
	}
}

// load_owned loads a dependency retained by the successfully inserted root,
// even when its payload has no handle field. Each call owns one claim, including
// repeated paths. Claims end on replacement, removal or store detach; failed
// reloads preserve the previous root's claims. Like field dependencies, these
// are reference counted: cycles require explicit removal to break them.
// Self-root requests are invalid. Ordinary load retains its temporary semantics.
pub fn (mut c LoadContext) load_owned[B](path string) Handle[B] {
	if path == c.path.str() {
		return Handle[B]{}
	}
	c.deps << path
	mut st := c.server
	if !st.request_live(c.path.str(), c.request) {
		return Handle[B]{}
	}
	return st.load_dependency[B](path, c.path.str(), c.request, true)
}

type LoaderRun = fn (bytes []u8, meta ?reflect.Value, mut ctx LoadContext) !voidptr

struct LoaderEntry {
	type_idx   int
	type_path  string
	extensions []string
	run        LoaderRun = unsafe { nil }
	// default_settings returns the loader's default settings as a value
	// (the processor writes them into the `.meta` of copied assets).
	default_settings fn () reflect.Value = unsafe { nil }
}

// AssetType is a registered asset type as the server sees it: its store
// (see the methods in dependencies.v).
struct AssetType {
	type_idx int
	alloc    &IndexAllocator = unsafe { nil }
	store    &Store          = unsafe { nil }
}

struct PathInfo {
mut:
	type_idx int
	index    AssetIndex
	state    LoadState
	mtime    i64
	from_dir bool
	request  u64
	producer u64
}

struct LoadResult {
	path     string
	type_idx int
	index    AssetIndex
	value    voidptr
	err      string
	labeled  []Labeled
	request  u64
}

// ServerState is the shared state of the asset server.
@[heap]
pub struct ServerState {
mut:
	mu                   &sync.Mutex = sync.new_mutex()
	root                 string
	embedded             map[string][]u8
	sources              map[string]AssetSource
	processor            &AssetProcessor = unsafe { nil }
	settings_transforms  map[string]fn (settings voidptr)
	settings_values      map[string]SettingsValue
	loaders              []LoaderEntry
	types                map[int]AssetType
	paths                map[string]PathInfo
	done                 []LoadResult
	watch                bool
	last_scan            i64
	next_request         u64
	jobs                 map[string]u64
	pending_dependencies []PendingDependency
	pending_claims       map[u64][]ecs.ComponentClaim
	pending_parents      map[u64]string
	pending_ids          map[u64][]UntypedAssetId
	index_paths          map[string]string
	audit_done           bool
	request_labels       map[u64][]string
	request_holds        map[string]int
	pending_owned_ids    map[u64][]UntypedAssetId
	pending_loader_ids   map[u64][]UntypedAssetId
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

// load_with_settings loads `path` with the loader's settings changed by
// `f` after its `.meta` settings are read (Bevy's
// `load_builder().with_settings(f).load(path)`).
pub fn (s &AssetServer) load_with_settings[A, S](path string, f fn (mut settings S)) Handle[A] {
	mut st := s.state
	st.mu.lock()
	st.settings_transforms[path] = fn [f] [S](p voidptr) {
		mut settings := unsafe { &S(p) }
		f(mut settings)
	}
	st.mu.unlock()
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
	if info.type_idx != typeof[A]().idx {
		return none
	}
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
	return st.reserve_path_locked(path, type_idx)
}

fn (mut st ServerState) reserve_path_locked(path string, type_idx int) AssetIndex {
	if info := st.paths[path] {
		assert info.type_idx == type_idx, 'asset: path requested with a different asset type'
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
	st.index_paths['${type_idx}:${idx.to_bits()}'] = path
	return idx
}

fn (mut st ServerState) load_typed[A](path string) Handle[A] {
	return Handle[A]{AssetId[A]{
		index: st.load_index(path, typeof[A]().idx)
	}}
}

// load_index starts loading `path` as an asset of type `type_idx` (once per
// path) and returns its index; zero for an empty path.
fn (mut st ServerState) load_index(path string, type_idx int) AssetIndex {
	st.mu.lock()
	if info := st.paths[path] {
		assert info.type_idx == type_idx, 'asset: path requested with a different asset type'
		st.mu.unlock()
		return info.index
	}
	st.mu.unlock()
	if path == '' {
		return AssetIndex{}
	}
	idx := st.reserve_path(path, type_idx)
	parsed := AssetPath.parse(path)
	if parsed.label == '' {
		st.spawn_load(path, type_idx, idx)
	} else {
		parent_path := AssetPath{parsed.source, parsed.path, ''}.str()
		loader := st.find_loader(parsed, -1, none) or { return idx }
		parent_index := st.reserve_path(parent_path, loader.type_idx)
		st.mu.lock()
		running := parent_path in st.jobs
		st.mu.unlock()
		if !running {
			st.spawn_load(parent_path, loader.type_idx, parent_index)
		}
		st.mu.lock()
		mut info := st.paths[path]
		info.producer = st.jobs[parent_path]
		st.request_labels[info.producer] << path
		st.paths[path] = info
		st.mu.unlock()
	}
	return idx
}

fn (st &ServerState) file_path(p AssetPath) string {
	return os.join_path(st.root, p.path)
}

fn (st &ServerState) read_bytes(p AssetPath) ![]u8 {
	src := st.source(p.source)!
	return src.reader.read(p.path)!
}

// read_meta returns the parsed `.meta` of `p`, if it has one.
fn (st &ServerState) read_meta(p AssetPath) ?reflect.Value {
	src := st.source(p.source) or { return none }
	bytes := src.reader.read_meta(p.path) or { return none }
	return reflect.parse_ron(bytes.bytestr()) or { return none }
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
	st.mu.lock()
	mut info := st.paths[path] or {
		st.mu.unlock()
		return
	}
	if info.index != idx || info.type_idx != type_idx {
		st.mu.unlock()
		return
	}
	st.next_request++
	request := st.next_request
	info.request = request
	info.state = .loading
	st.paths[path] = info
	st.jobs[path] = request
	st.mu.unlock()
	mut pool := tasks.io_pool()
	// A pointer, not `mut s := st`: that copies the struct, and results
	// pushed to the copy are lost.
	s := unsafe { &st }
	// A function and its data, not a closure: one job per load, and on
	// wasm32 every live closure holds a slot of a fixed pool.
	pool.spawn_data(load_job, &LoadJob{
		s:        s
		path:     path
		type_idx: type_idx
		idx:      idx
		request:  request
	})
}

// LoadJob is one queued load on the IO pool.
struct LoadJob {
	s        &ServerState
	path     string
	type_idx int
	idx      AssetIndex
	request  u64
}

fn load_job(data voidptr, _ int) {
	job := unsafe { &LoadJob(data) }
	mut s := job.s
	result := s.run_load(job.path, job.type_idx, job.idx, job.request)
	res := LoadResult{
		...result
		request: job.request
	}
	s.mu.lock()
	s.done << res
	s.mu.unlock()
}

fn (mut st ServerState) run_load(path string, type_idx int, idx AssetIndex, request u64) LoadResult {
	ap := AssetPath.parse(path)
	// Processed assets are read once the processor is done (Bevy gates each
	// asset; here the whole run).
	if st.processor != unsafe { nil } && ap.source == '' {
		for st.processor.get_state() != .finished {
			time.sleep(2 * time.millisecond)
		}
	}
	if type_idx == typeof[LoadedFolder]().idx {
		return st.run_folder_load(path, idx, request)
	}
	bytes := st.read_bytes(ap) or {
		return LoadResult{
			path:     path
			type_idx: type_idx
			index:    idx
			err:      err.msg()
		}
	}
	meta := st.read_meta(ap)
	loader := st.find_loader(ap, type_idx, meta) or {
		return LoadResult{
			path:     path
			type_idx: type_idx
			index:    idx
			err:      'No loader for `${path}` (extension `${ap.extension()}`)'
		}
	}
	st.mu.lock()
	transform := st.settings_transforms[path] or { unsafe { nil } }
	settings_value := st.settings_values[path] or { SettingsValue{} }
	st.mu.unlock()
	mut ctx := LoadContext{
		path:    ap
		server:  st
		request: request
	}
	if transform != unsafe { nil } {
		ctx.settings_transform = transform
	}
	if settings_value.data != unsafe { nil } {
		ctx.settings_value = settings_value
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
	mut waiting := []LoadResult{}
	folder_type := typeof[LoadedFolder]().idx
	for r in results {
		st.mu.lock()
		requested := st.paths[r.path] or { PathInfo{} }
		current := requested.index == r.index && requested.type_idx == r.type_idx
			&& requested.request == r.request && r.request != 0
		if current && r.type_idx == folder_type && r.err == '' && r.value != unsafe { nil } {
			st.mu.unlock()
			// A listed folder is added when its files have finished loading.
			if st.folder_still_loading(unsafe { &LoadedFolder(r.value) }) {
				waiting << r
				continue
			}
			st.mu.lock()
		}
		producer_current := current || (requested.request == 0 && r.request != 0
			&& st.jobs[r.path] == r.request)
		st.mu.unlock()
		// Independently owned labels can finish after parent cancellation.
		for l in r.labeled {
			sub := AssetPath{AssetPath.parse(r.path).source, AssetPath.parse(r.path).path, l.label}.str()
			st.mu.lock()
			sub_info := st.paths[sub] or { PathInfo{} }
			valid := producer_current && sub_info.index == l.index && sub_info.type_idx == l.type_idx
				&& sub_info.producer == r.request
			st.mu.unlock()
			if valid {
				if t := st.types[l.type_idx] {
					t.insert(l.index, l.value)
				}
				st.set_state(sub, .loaded)
			}
		}
		if !current {
			st.finish_job(r.path, r.request)
			continue
		}
		if r.err != '' {
			st.set_state(r.path, .failed)
			failed << r.err
			st.finish_job(r.path, r.request)
			continue
		}
		if t := st.types[r.type_idx] {
			t.insert(r.index, r.value)
			st.mu.lock()
			loader_ids := st.pending_loader_ids[r.request].clone()
			st.mu.unlock()
			// Pending holds remain live until the sidecar has acquired its claims.
			t.own_dependencies(r.index, loader_ids)
		}
		st.set_state(r.path, .loaded)
		st.finish_job(r.path, r.request)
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
	if waiting.len > 0 {
		st.mu.lock()
		st.done.prepend(waiting)
		st.mu.unlock()
	}
	return failed
}

fn (mut st ServerState) finish_job(path string, request u64) {
	st.mu.lock()
	if st.jobs[path] == request {
		st.jobs.delete(path)
	}
	st.request_labels.delete(request)
	st.mu.unlock()
	st.release_pending_claims(request)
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
	file_path string = 'assets'
	// processed_file_path is where the processor writes (`processed` mode).
	processed_file_path string = 'imported_assets/Default'
	watch_for_changes   bool
	// mode chooses whether the server reads the source assets or the
	// processor's output (Bevy's `AssetMode`).
	mode AssetMode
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
	processed_root := absolute_root(p.processed_file_path)
	mut state := &ServerState{
		root:  if p.mode == .processed { processed_root } else { root }
		watch: watch
	}
	// The default source reads `file_path`, `embedded://` the embedded
	// assets; registered builders add or replace sources (Bevy builds them
	// from `AssetSourceBuilders` here).
	state.sources[''] = if p.mode == .processed {
		AssetSource{
			id:               ''
			reader:           FileAssetReader{processed_root}
			processed_reader: FileAssetReader{processed_root}
			processed_writer: FileAssetWriter{processed_root}
			watch:            watch
		}
	} else {
		AssetSource{
			id:     ''
			reader: FileAssetReader{root}
			writer: FileAssetWriter{root}
			watch:  watch
		}
	}
	state.sources['embedded'] = AssetSource{
		id:     'embedded'
		reader: EmbeddedAssetReader{state}
	}
	mut w := a.world_mut()
	if w.contains_resource[AssetSourceBuilders]() {
		bs := w.resource[AssetSourceBuilders]()
		for id in bs.order {
			state.sources[id] = bs.builders[id].build(id, id == '' && watch)
		}
	}
	server := AssetServer{
		state: state
	}
	a.insert_resource(server)
	init_asset[LoadedFolder](mut a)
	if p.mode == .processed {
		processor := new_processor(state, root, processed_root, watch)
		state.processor = processor
		a.insert_resource(AssetProcessorHandle{processor})
		a.add_systems(app.startup, ecs.system(StartProcessor{}))
		a.add_shutdown_hook('volery.asset.processor', fn [processor] (mut _ app.App) {
			mut pr := unsafe { processor }
			pr.stop()
		}) or {}
	}
	a.add_systems(app.pre_update, ecs.system(HandleInternalAssetEvents{}))
}

// HandleInternalAssetEvents applies finished loads and hot reloads.
pub struct HandleInternalAssetEvents {
mut:
	world ecs.WorldAccess
}

// run applies the results of finished loads.
pub fn (mut s HandleInternalAssetEvents) run() ! {
	mut world := s.world.get_mut()
	world.flush_component_references()
	mut st := world.resource[AssetServer]().state
	for _, entry in st.types {
		entry.begin_frame()
	}
	for _, entry in st.types {
		entry.flush_dependencies()
	}
	st.reconcile_pending_dependencies()
	for msg in st.apply_results() {
		eprintln('ERROR volery.asset: ${msg}')
	}
	$if !prod {
		if !st.audit_done && os.getenv('VOLERY_ASSET_AUDIT') == '1' {
			world.resource[AssetServer]().audit(world)!
			st.audit_done = true
		}
	}
	// Cascade until removals stop releasing dependencies, independent of
	// registry iteration order.
	for {
		st.reconcile_pending_dependencies()
		mut removed := 0
		for _, entry in st.types {
			removed += entry.collect()
		}
		if removed == 0 {
			break
		}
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
	server := w.resource[AssetServer]()
	mut st := server.state
	bind_store(mut st, assets.store)
	a.insert_resource(assets)
	a.add_message[AssetEvent[A]]()
	a.add_systems(app.post_update, ecs.system(AssetEvents[A]{}))
}

// AssetEvents writes queued asset events as messages (Bevy's
// `Assets::asset_events`).
pub struct AssetEvents[A] {
mut:
	assets ecs.Res[Assets[A]] @[optional]
	writer ecs.MessageWriter[AssetEvent[A]]
}

// run writes the events.
pub fn (mut s AssetEvents[A]) run() ! {
	assets := s.assets.opt() or { return }
	mut store := assets.store
	for ev in store.take_events() {
		id := AssetId[A]{
			index: ev.id.index
			uuid:  ev.id.uuid
		}
		s.writer.write(AssetEvent[A]{ev.kind, id})
		if ev.kind == .added {
			s.writer.write(AssetEvent[A]{.loaded_with_dependencies, id})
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
		type_idx:         typeof[A]().idx
		type_path:        reflect.type_path[L]()
		extensions:       l.extensions()
		default_settings: fn [S]() reflect.Value {
			s := S{}
			return reflect.to_value(&s)
		}
		run:              fn [l] [L, A, S](bytes []u8, meta ?reflect.Value, mut ctx LoadContext) !voidptr {
			mut settings := S{}
			if m := meta {
				if asset := m.field('asset') {
					if sv := asset.field('settings') {
						settings = reflect.from_value[S](sv) or { S{} }
					}
				}
			}
			if f := ctx.settings_transform {
				f(voidptr(&settings))
			}
			if sv := ctx.settings_value {
				sv.apply(voidptr(&settings), sv.data)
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
