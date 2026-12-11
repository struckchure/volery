module asset

import os
import time
import volery.pkg.app

// Folder loading tests (after Bevy's `load_folder` tests in bevy_asset's
// lib.rs).

struct FolderText {
	text string
}

struct FolderTextSettings {}

struct FolderTextLoader {}

fn (l &FolderTextLoader) extensions() []string {
	return ['txt']
}

fn (l &FolderTextLoader) load(bytes []u8, _ &FolderTextSettings, mut _ LoadContext) !FolderText {
	return FolderText{bytes.bytestr()}
}

fn folder_wait(mut a app.App, path string) LoadState {
	for _ in 0 .. 500 {
		a.update()
		state := a.world().resource[AssetServer]().load_state(path)
		if state in [.loaded, .failed] {
			return state
		}
		time.sleep(2 * time.millisecond)
	}
	return .loading
}

fn test_load_folder_lists_loadable_files_recursively_in_order() {
	dir := os.join_path(os.temp_dir(), 'volery_asset_folder_test')
	os.rmdir_all(dir) or {}
	os.mkdir_all(os.join_path(dir, 'tiles', 'nested'))!
	os.write_file(os.join_path(dir, 'tiles', 'b.txt'), 'bee')!
	os.write_file(os.join_path(dir, 'tiles', 'a.txt'), 'ay')!
	os.write_file(os.join_path(dir, 'tiles', 'nested', 'c.txt'), 'sea')!
	os.write_file(os.join_path(dir, 'tiles', 'skip.bin'), 'no loader')!
	os.write_file(os.join_path(dir, 'outside.txt'), 'not in the folder')!
	defer {
		os.rmdir_all(dir) or {}
	}
	mut a := app.App.new()
	a.add_plugins(AssetPlugin{
		file_path: dir
	})
	init_asset[FolderText](mut a)
	register_loader[FolderTextLoader, FolderText, FolderTextSettings](mut a, FolderTextLoader{})
	server := a.world().resource[AssetServer]()
	h := server.load_folder('tiles')
	assert server.load_folder('tiles') == h
	server.pin(h.id)!
	assert folder_wait(mut a, 'tiles') == .loaded
	folders := a.world().resource[Assets[LoadedFolder]]()
	folder := folders.get_handle(h)?
	assert folder.handles.map(it.path) == ['tiles/a.txt', 'tiles/b.txt', 'tiles/nested/c.txt']
	// The folder is added once its files have loaded: each is there.
	texts := a.world().resource[Assets[FolderText]]()
	mut got := []string{}
	for untyped in folder.handles {
		assert server.load_state(untyped.path) == .loaded
		assert untyped.typed[LoadedFolder]() == none
		typed := untyped.typed[FolderText]()?
		got << texts.get_handle(typed)?.text
	}
	assert got == ['ay', 'bee', 'sea']
}

fn test_load_folder_of_a_missing_directory_fails() {
	dir := os.join_path(os.temp_dir(), 'volery_asset_folder_missing_test')
	os.rmdir_all(dir) or {}
	os.mkdir_all(dir)!
	defer {
		os.rmdir_all(dir) or {}
	}
	mut a := app.App.new()
	a.add_plugins(AssetPlugin{
		file_path: dir
	})
	init_asset[FolderText](mut a)
	register_loader[FolderTextLoader, FolderText, FolderTextSettings](mut a, FolderTextLoader{})
	server := a.world().resource[AssetServer]()
	h := server.load_folder('nowhere')
	server.pin(h.id)!
	assert folder_wait(mut a, 'nowhere') == .failed
}
