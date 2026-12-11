module asset

// Folder loading (Bevy's `bevy_asset::folder` and
// `AssetServer::load_folder`): every loadable file under a directory, as one
// asset that holds their handles.

// UntypedHandle is a handle whose asset type is a value (Bevy's
// `UntypedHandle`). Like `Handle`, it is a plain id; stored in an asset it
// counts as one dependency claim.
pub struct UntypedHandle {
pub:
	id UntypedAssetId
	// path is the asset path the handle was loaded from.
	path string
}

// asset_dependency marks `UntypedHandle` as AssetDependency; it is never called.
pub fn (_ UntypedHandle) asset_dependency() {}

// dependency_id returns the handle's id for automatic dependency tracking.
pub fn (h UntypedHandle) dependency_id() UntypedAssetId {
	return h.id
}

// typed returns the handle as a `Handle[A]`, or none when the asset is of
// another type (Bevy's `UntypedHandle::try_typed`).
pub fn (h UntypedHandle) typed[A]() ?Handle[A] {
	if h.id.type_idx != typeof[A]().idx {
		return none
	}
	return Handle[A]{AssetId[A]{
		index: h.id.index
		uuid:  h.id.uuid
	}}
}

// LoadedFolder holds the handles of all assets stored in a folder (Bevy's
// `LoadedFolder`). The folder owns its assets: they stay loaded while the
// folder does.
pub struct LoadedFolder {
pub mut:
	// handles are sorted by path within each directory, a directory's
	// files where the directory sorts among its siblings.
	handles []UntypedHandle
}

// load_folder loads all assets under the folder `path`, recursively, and
// returns the handle of its `LoadedFolder` (Bevy's
// `AssetServer::load_folder`). Files without a loader are skipped. The same
// folder requested again returns the same handle.
//
// The `LoadedFolder` is added once every file in it has finished loading (or
// failed), so its `added` and `loaded_with_dependencies` events both mean
// that the folder's assets are ready. Bevy adds the folder as soon as it is
// listed and reports the files with `LoadedWithDependencies` later.
pub fn (s &AssetServer) load_folder(path string) Handle[LoadedFolder] {
	mut st := s.state
	return st.load_typed[LoadedFolder](path)
}

// run_folder_load lists the folder on the IO pool and requests each file as
// a dependency of the folder's request.
fn (mut st ServerState) run_folder_load(path string, idx AssetIndex, request u64) LoadResult {
	type_idx := typeof[LoadedFolder]().idx
	ap := AssetPath.parse(path)
	src := st.source(ap.source) or {
		return LoadResult{
			path:     path
			type_idx: type_idx
			index:    idx
			err:      'Failed to load folder `${path}`: ${err.msg()}'
		}
	}
	mut listed := []string{}
	list_folder(src.reader, ap.path, mut listed) or {
		return LoadResult{
			path:     path
			type_idx: type_idx
			index:    idx
			err:      'Failed to load folder `${path}`: ${err.msg()}'
		}
	}
	mut folder := &LoadedFolder{}
	for file in listed {
		child := AssetPath{ap.source, file, ''}
		// A file no loader reads is skipped, as in Bevy.
		loader := st.find_loader(child, -1, st.read_meta(child)) or { continue }
		id := st.load_dependency_erased(child.str(), loader.type_idx, path, request) or { continue }
		folder.handles << UntypedHandle{
			id:   id
			path: child.str()
		}
	}
	return LoadResult{
		path:     path
		type_idx: type_idx
		index:    idx
		value:    voidptr(folder)
	}
}

// list_folder appends the files under directory `path`, depth first.
fn list_folder(reader AssetReader, path string, mut out []string) ! {
	for child in reader.read_directory(path)! {
		if reader.is_directory(child) {
			list_folder(reader, child, mut out)!
		} else {
			out << child
		}
	}
}

// load_erased requests `path` as the asset type `type_idx` and returns its
// index. A path already requested keeps the type it was requested with.
fn (mut st ServerState) load_erased(path string, type_idx int) ?AssetIndex {
	st.mu.lock()
	if info := st.paths[path] {
		st.mu.unlock()
		return info.index
	}
	if type_idx !in st.types {
		st.mu.unlock()
		return none
	}
	idx := st.reserve_path_locked(path, type_idx)
	st.mu.unlock()
	st.spawn_load(path, type_idx, idx)
	return idx
}

// load_dependency_erased is `load_dependency` for a type known only as a
// value: the running request `parent` holds the asset until the folder's
// handles take the claim over.
fn (mut st ServerState) load_dependency_erased(path string, type_idx int, parent string, request u64) ?UntypedAssetId {
	for {
		index := st.load_erased(path, type_idx)?
		st.mu.lock()
		if !st.request_live_locked(parent, request) {
			st.mu.unlock()
			return none
		}
		info := st.paths[path] or {
			st.mu.unlock()
			continue
		}
		entry := st.types[info.type_idx] or {
			st.mu.unlock()
			return none
		}
		mut allocator := entry.alloc
		if info.index == index {
			if hold := allocator.hold(info.index) {
				id := UntypedAssetId{
					type_idx: info.type_idx
					index:    info.index
				}
				// Linearize the hold against collection before publication.
				st.publish_pending_locked(PendingDependency{parent, request, id, hold})
				st.mu.unlock()
				return id
			}
			st.paths.delete(path)
			st.index_paths.delete('${info.type_idx}:${info.index.to_bits()}')
		}
		st.mu.unlock()
	}
	return none
}

// folder_still_loading reports whether a listed folder has a file whose
// load has not finished; its result waits until none has.
fn (mut st ServerState) folder_still_loading(folder &LoadedFolder) bool {
	st.mu.lock()
	defer {
		st.mu.unlock()
	}
	for h in folder.handles {
		info := st.paths[h.path] or { continue }
		if info.index == h.id.index && info.type_idx == h.id.type_idx && info.state == .loading {
			return true
		}
	}
	return false
}
