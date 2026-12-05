module asset

import os
import sync
import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.reflect

// The asset processor (Bevy's `processor` module): before the app reads its
// assets, every source asset is turned into its processed form under
// `processed_file_path`, with a `.meta` that loads it, and the server reads
// only processed assets (`AssetMode.processed`).
//
// Per asset, as Bevy: its `.meta` (or, without one, the default processor
// for its extension, else its loader's default settings, else it is
// ignored) says what to do. `Process` runs the processor (load, transform,
// save) and writes the output with a `Load` meta; `Load` copies the asset
// and its meta. `processed_info` records the hash of the source meta and
// bytes and of the dependencies the loader read, so an asset whose hashes
// did not change is skipped. A transaction log (`imported_assets/log`)
// marks each asset's start and end; an interrupted run's assets are
// processed again.
//
// Volery: processing runs on one thread started in `Startup`, dependencies
// first (Bevy processes in parallel and gates the readers); the server waits
// for the whole run instead of per asset.

// AssetMode chooses what the server reads (Bevy's `AssetMode`).
pub enum AssetMode {
	// unprocessed: the source assets.
	unprocessed
	// processed: the processor's output.
	processed
}

// ProcessorState is where processing is (Bevy's enum).
pub enum ProcessorState {
	initializing
	processing
	finished
}

// ProcessResult is one asset's outcome (Bevy's enum).
pub enum ProcessResult {
	processed
	skipped_not_changed
	ignored
}

// ProcessorEntry is a registered processor, type-erased (Bevy's
// `ErasedProcessor`).
struct ProcessorEntry {
	type_path  string
	short_path string
	// default_settings returns the processor's default settings value.
	default_settings fn () reflect.Value = unsafe { nil }
	// run processes an asset's bytes with its settings.
	run fn (bytes []u8, settings reflect.Value, mut ctx LoadContext) !SaveOutput = unsafe { nil }
}

// AssetProcessor processes assets (Bevy's resource).
@[heap]
pub struct AssetProcessor {
mut:
	mu               &sync.Mutex  = sync.new_mutex()
	server           &ServerState = unsafe { nil }
	reader           AssetReader
	processed_reader AssetReader
	writer           AssetWriter
	log_path         string
	processors       []ProcessorEntry
	defaults         map[string]string // extension → processor type path
	state            ProcessorState
	results          map[string]ProcessResult
	full_hashes      map[string]AssetHash
	dependencies     map[string][]string // asset → its process dependencies
	in_progress      map[string]bool
	errors           map[string]string
	watch            bool
	mtimes           map[string]i64
	stopped          bool
}

// state returns where processing is.
pub fn (p &AssetProcessor) get_state() ProcessorState {
	mut m := p.mu
	m.lock()
	defer {
		m.unlock()
	}
	return p.state
}

// result returns the outcome of `path` in the last run, if processed.
pub fn (p &AssetProcessor) result(path string) ?ProcessResult {
	mut m := p.mu
	m.lock()
	defer {
		m.unlock()
	}
	return p.results[path] or { return none }
}

// error_of returns why `path` failed, if it did.
pub fn (p &AssetProcessor) error_of(path string) ?string {
	mut m := p.mu
	m.lock()
	defer {
		m.unlock()
	}
	return p.errors[path] or { return none }
}

// AssetProcessorHandle is the app's processor (resource).
pub struct AssetProcessorHandle {
pub:
	processor &AssetProcessor = unsafe { nil }
}

fn (mut p AssetProcessor) find_processor(path string) ?ProcessorEntry {
	for e in p.processors {
		if e.type_path == path || e.short_path == path {
			return e
		}
	}
	return none
}

fn (mut p AssetProcessor) default_processor(path string) ?ProcessorEntry {
	ext := AssetPath.parse(path).extension()
	mut e := ext
	for {
		if name := p.defaults[e] {
			return p.find_processor(name)
		}
		if !e.contains('.') {
			break
		}
		e = e.all_after('.')
	}
	return none
}

// register_load_transform_and_save registers Bevy's `LoadTransformAndSave`
// processor: load with `L` (asset `A`, settings `X`), transform with `T`
// (to `B`, settings `Y`), save with `S` (settings `Z`). Its `.meta` name
// is `LoadTransformAndSave<L, T, S>` with the short type names, as Bevy's.
// V cannot read the asset and settings types from the loader, transformer
// and saver, hence the eight type parameters.
pub fn register_load_transform_and_save[L, X, A, T, Y, B, S, Z](mut a app.App, loader L, transformer T, saver S) {
	short := 'LoadTransformAndSave<${reflect.short_path_of(reflect.type_path[L]())}, ${reflect.short_path_of(reflect.type_path[T]())}, ${reflect.short_path_of(reflect.type_path[S]())}>'
	full := 'LoadTransformAndSave<${reflect.type_path[L]()}, ${reflect.type_path[T]()}, ${reflect.type_path[S]()}>'
	l := &L{
		...loader
	}
	t := &T{
		...transformer
	}
	s := &S{
		...saver
	}
	entry := ProcessorEntry{
		type_path:        full
		short_path:       short
		default_settings: fn [X, Y, Z]() reflect.Value {
			ls := X{}
			ts := Y{}
			ss := Z{}
			return reflect.struct_value('', [
				reflect.Field{'loader_settings', reflect.to_value(&ls)},
				reflect.Field{'transformer_settings', reflect.to_value(&ts)},
				reflect.Field{'saver_settings', reflect.to_value(&ss)},
			])
		}
		run:              fn [l, t, s] [L, X, A, T, Y, B, S, Z](bytes []u8, settings reflect.Value, mut ctx LoadContext) !SaveOutput {
			mut ls := X{}
			if v := settings.field('loader_settings') {
				ls = reflect.from_value[X](v)!
			}
			mut ts := Y{}
			if v := settings.field('transformer_settings') {
				ts = reflect.from_value[Y](v)!
			}
			mut ss := Z{}
			if v := settings.field('saver_settings') {
				ss = reflect.from_value[Z](v)!
			}
			value := l.load(bytes, &ls, mut ctx)!
			transformed := t.transform(TransformedAsset.new[A](value), &ts)!
			return s.save(&transformed.value, &ss, ctx.path)!
		}
	}
	mut p := processor_of(mut a) or {
		panic('register a processor after `AssetPlugin{ mode: .processed }`')
	}
	p.mu.lock()
	p.processors << entry
	p.mu.unlock()
}

// set_default_processor processes assets with extension `ext` that have no
// `.meta` with the processor named `processor` (Bevy's
// `set_default_asset_processor`).
pub fn set_default_processor(mut a app.App, processor string, ext string) {
	mut p := processor_of(mut a) or {
		panic('set a default processor after `AssetPlugin{ mode: .processed }`')
	}
	p.mu.lock()
	p.defaults[ext] = processor
	p.mu.unlock()
}

// has_processor reports whether the app processes assets (`AssetPlugin`
// in processed mode), so plugins register processors only then.
pub fn has_processor(mut a app.App) bool {
	return processor_of(mut a) != none
}

fn processor_of(mut a app.App) ?&AssetProcessor {
	w := a.world()
	if !w.contains_resource[AssetProcessorHandle]() {
		return none
	}
	return w.resource[AssetProcessorHandle]().processor
}

// new_processor makes the processor of `AssetPlugin`'s processed mode.
fn new_processor(server &ServerState, source string, processed string, watch bool) &AssetProcessor {
	return &AssetProcessor{
		server:           server
		reader:           FileAssetReader{source}
		processed_reader: FileAssetReader{processed}
		writer:           FileAssetWriter{processed}
		log_path:         os.join_path(os.dir(processed), 'log')
		watch:            watch
	}
}

struct StartProcessor {
mut:
	handle ecs.Res[AssetProcessorHandle]
}

fn (mut s StartProcessor) run() ! {
	p := s.handle.get().processor
	spawn run_processor(p)
}

fn run_processor(proc &AssetProcessor) {
	mut p := unsafe { proc }
	p.mu.lock()
	p.state = .processing
	p.mu.unlock()
	p.process_all()
	p.mu.lock()
	p.state = .finished
	p.mu.unlock()
	for p.watch && !p.stopped {
		time.sleep(300 * time.millisecond)
		p.reprocess_changed()
	}
}

// stop ends the watching loop.
pub fn (mut p AssetProcessor) stop() {
	p.mu.lock()
	p.stopped = true
	p.mu.unlock()
}

// recover_from_log reprocesses assets an interrupted run left half-written:
// their outputs are removed so they are processed again (Bevy's
// `validate_transaction_log`).
fn (mut p AssetProcessor) recover_from_log() {
	text := os.read_file(p.log_path) or { return }
	mut open := map[string]bool{}
	for line in text.split_into_lines() {
		if line == 'UnrecoverableError' {
			// Everything may be inconsistent: start from nothing.
			for f in os.walk_ext(os.dir(p.log_path), '') {
				if f != p.log_path {
					os.rm(f) or {}
				}
			}
			return
		}
		if line.starts_with('Begin ') {
			open[line['Begin '.len..]] = true
		} else if line.starts_with('End ') {
			open.delete(line['End '.len..])
		}
	}
	for path, _ in open {
		p.writer.remove(path) or {}
		p.writer.remove_meta(path) or {}
	}
}

fn (mut p AssetProcessor) log_line(line string) {
	mut f := os.open_append(p.log_path) or { return }
	f.write_string(line + '\n') or {}
	f.close()
}

fn source_files(r AssetReader, dir string) []string {
	mut out := []string{}
	entries := r.read_directory(dir) or { return out }
	for e in entries {
		if r.is_directory(e) {
			out << source_files(r, e)
		} else {
			out << e
		}
	}
	return out
}

// process_all processes every source asset.
pub fn (mut p AssetProcessor) process_all() {
	os.mkdir_all(os.dir(p.log_path)) or {}
	p.recover_from_log()
	os.write_file(p.log_path, '') or {}
	for path in source_files(p.reader, '') {
		p.process_path(path) or {}
		if p.watch {
			p.mtimes[path] = p.mtime(path)
		}
	}
}

fn (p &AssetProcessor) mtime(path string) i64 {
	if p.reader is FileAssetReader {
		r := p.reader as FileAssetReader
		return os.file_last_mod_unix(r.full(path)) + os.file_last_mod_unix(r.full(meta_path(path)))
	}
	return 0
}

// reprocess_changed processes the sources edited since the last look, and
// the assets that depend on them.
fn (mut p AssetProcessor) reprocess_changed() {
	mut changed := []string{}
	for path in source_files(p.reader, '') {
		m := p.mtime(path)
		if p.mtimes[path] or { -1 } != m {
			p.mtimes[path] = m
			changed << path
		}
	}
	if changed.len == 0 {
		return
	}
	p.mu.lock()
	// The changed assets and, transitively, the assets that read them are
	// checked again; their hashes decide whether they are reprocessed.
	mut stale := map[string]bool{}
	for path in changed {
		stale[path] = true
	}
	mut grew := true
	for grew {
		grew = false
		for path, deps in p.dependencies {
			if !stale[path] && deps.any(stale[it]) {
				stale[path] = true
				grew = true
			}
		}
	}
	for path, _ in stale {
		p.results.delete(path)
	}
	p.mu.unlock()
	for path in source_files(p.reader, '') {
		p.process_path(path) or {}
	}
}

fn (mut p AssetProcessor) set_result(path string, r ProcessResult, full_hash ?AssetHash, deps []string) {
	p.mu.lock()
	p.results[path] = r
	if h := full_hash {
		p.full_hashes[path] = h
	}
	p.dependencies[path] = deps
	p.in_progress.delete(path)
	p.errors.delete(path)
	p.mu.unlock()
}

// FullHash is a processed asset's full hash, or `ignored` when the
// processor left the asset alone (V has no `!?T`).
struct FullHash {
	ignored bool
	hash    AssetHash
}

const ignored_hash = FullHash{
	ignored: true
}

// process_path processes one asset, its dependencies first, and returns
// its full hash.
fn (mut p AssetProcessor) process_path(path string) !FullHash {
	p.mu.lock()
	if r := p.results[path] {
		h := p.full_hashes[path] or { AssetHash{} }
		p.mu.unlock()
		return FullHash{r == .ignored, h}
	}
	if p.in_progress[path] {
		p.mu.unlock()
		return error('dependency cycle through `${path}`')
	}
	p.in_progress[path] = true
	p.mu.unlock()
	result := p.process_one(path) or {
		p.mu.lock()
		p.in_progress.delete(path)
		p.errors[path] = err.msg()
		p.results[path] = .ignored
		p.mu.unlock()
		p.server.log_processing_error(path, err.msg())
		return err
	}
	return result
}

fn (mut p AssetProcessor) process_one(path string) !FullHash {
	asset_bytes := p.reader.read(path)!
	mut meta := AssetMeta{}
	mut meta_bytes := []u8{}
	mut processor := ?ProcessorEntry(none)
	if bytes := p.reader.read_meta(path) {
		meta_bytes = bytes.clone()
		meta = AssetMeta.parse(bytes.bytestr())!
		match meta.action {
			.ignore {
				p.set_result(path, .ignored, none, [])
				return ignored_hash
			}
			.process {
				processor = p.find_processor(meta.processor) or {
					return error('Asset processor `${meta.processor}` does not exist')
				}
			}
			.load {}
		}
	} else {
		if e := p.default_processor(path) {
			processor = e
			meta = AssetMeta.process(e.type_path, e.default_settings())
		} else if l := p.server.find_loader(AssetPath.parse(path), -1, none) {
			meta = AssetMeta.load(l.type_path, if l.default_settings != unsafe { nil } {
				l.default_settings()
			} else {
				reflect.unit()
			})
		} else {
			p.set_result(path, .ignored, none, [])
			return ignored_hash
		}
		meta_bytes = meta.serialize().bytes()
	}
	new_hash := get_asset_hash(meta_bytes, asset_bytes)
	// Skip when the source and every dependency are as last processed.
	if old_bytes := p.processed_reader.read_meta(path) {
		if old := AssetMeta.parse(old_bytes.bytestr()) {
			if info := old.processed_info {
				if info.hash == new_hash {
					mut same := true
					mut deps := []string{}
					for d in info.process_dependencies {
						deps << d.path
						live := p.process_path(d.path) or { ignored_hash }
						if live.ignored || live.hash != d.full_hash {
							same = false
						}
					}
					if same {
						p.set_result(path, .skipped_not_changed, info.full_hash, deps)
						return FullHash{false, info.full_hash}
					}
				}
			}
		}
	}
	p.log_line('Begin ${path}')
	mut info := ProcessedInfo{
		hash: new_hash
	}
	mut deps := []string{}
	mut processed_meta := meta
	if e := processor {
		mut ctx := LoadContext{
			path:      AssetPath.parse(path)
			server:    p.server
			processor: p
		}
		out := e.run(asset_bytes, meta.settings, mut ctx)!
		p.writer.write(path, out.bytes)!
		processed_meta = AssetMeta.load(out.loader, out.loader_settings)
		mut dep_hashes := []AssetHash{}
		for d in ctx.process_dependencies {
			info.process_dependencies << d
			dep_hashes << d.full_hash
			deps << d.path
		}
		info.full_hash = get_full_asset_hash(new_hash, dep_hashes)
	} else {
		p.writer.write(path, asset_bytes)!
		info.full_hash = get_full_asset_hash(new_hash, []AssetHash{})
	}
	processed_meta.processed_info = info
	p.writer.write_meta(path, processed_meta.serialize().bytes())!
	p.log_line('End ${path}')
	p.set_result(path, .processed, info.full_hash, deps)
	return FullHash{false, info.full_hash}
}

// load_value loads the asset at `path` now, on this thread, and returns
// its value (Bevy's `load_builder().load_value()`); it is a dependency of
// the asset being loaded. While processing, a default-source dependency is
// processed first and its processed form is read, and it is recorded in
// `processed_info`.
pub fn (mut c LoadContext) load_value[B](path string) !B {
	return c.load_value_with[B](path, unsafe { nil })
}

// load_value_with_settings is `load_value` with the loader's settings
// changed by `f` (Bevy's `with_settings(f).load_value()`).
pub fn (mut c LoadContext) load_value_with_settings[B, S](path string, f fn (mut settings S)) !B {
	return c.load_value_with[B](path, fn [f] [S](p voidptr) {
		mut settings := unsafe { &S(p) }
		f(mut settings)
	})
}

fn (mut c LoadContext) load_value_with[B](path string, transform fn (settings voidptr)) !B {
	ap := AssetPath.parse(path)
	c.deps << path
	mut bytes := []u8{}
	mut meta := ?reflect.Value(none)
	if c.processor != unsafe { nil } && ap.source == '' {
		mut p := c.processor
		full := p.process_path(ap.path)!
		if full.ignored {
			return error('`${path}` is ignored by the processor')
		}
		bytes = p.processed_reader.read(ap.path)!
		if mb := p.processed_reader.read_meta(ap.path) {
			meta = reflect.parse_ron(mb.bytestr()) or { none }
		}
		c.process_dependencies << ProcessDependencyInfo{
			full_hash: full.hash
			path:      path
		}
	} else {
		bytes = c.server.read_bytes(ap)!
		meta = c.server.read_meta(ap)
	}
	loader := c.server.find_loader(ap, typeof[B]().idx, meta) or {
		return error('No loader for `${path}`')
	}
	mut nested := LoadContext{
		path:      ap
		server:    c.server
		processor: c.processor
	}
	if transform != unsafe { nil } {
		nested.settings_transform = transform
	}
	p := loader.run(bytes, meta, mut nested)!
	c.process_dependencies << nested.process_dependencies
	return unsafe { *(&B(p)) }
}

fn (st &ServerState) log_processing_error(path string, msg string) {
	eprintln('Failed to process asset `${path}`: ${msg}')
}
