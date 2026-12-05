module asset

import os
import time
import volery.pkg.app

struct IoText {
pub mut:
	text string
}

struct IoTextSettings {}

struct IoTextLoader {}

fn (l &IoTextLoader) extensions() []string {
	return ['txt']
}

fn (l &IoTextLoader) load(bytes []u8, _ &IoTextSettings, mut _ LoadContext) !IoText {
	return IoText{bytes.bytestr()}
}

fn io_wait(mut a app.App, path string) LoadState {
	for _ in 0 .. 500 {
		a.update()
		st := a.world().resource[AssetServer]().load_state(path)
		if st in [.loaded, .failed] {
			return st
		}
		time.sleep(2 * time.millisecond)
	}
	return .loading
}

fn test_memory_reader_and_writer() {
	mut dir := &MemoryDir{}
	w := MemoryAssetWriter{dir}
	r := MemoryAssetReader{dir}
	w.write('a/b.txt', 'hi'.bytes())!
	w.write_meta('a/b.txt', '(meta)'.bytes())!
	w.write('a/c/d.txt', 'deep'.bytes())!
	assert r.read('a/b.txt')!.bytestr() == 'hi'
	assert r.read_meta('a/b.txt')!.bytestr() == '(meta)'
	assert r.read_directory('a')! == ['a/b.txt', 'a/c']
	assert r.is_directory('a/c') && !r.is_directory('a/b.txt')
	w.rename('a/b.txt', 'x.txt')!
	assert r.read('x.txt')!.bytestr() == 'hi'
	r.read('a/b.txt') or { assert err.msg() == 'Path not found: a/b.txt' }
	w.remove_directory('a')!
	assert !r.is_directory('a')
}

fn test_file_reader_and_writer() {
	root := os.join_path(os.temp_dir(), 'volery_io_test_${os.getpid()}')
	defer {
		os.rmdir_all(root) or {}
	}
	w := FileAssetWriter{root}
	r := FileAssetReader{root}
	w.write('sub/one.txt', '1'.bytes())!
	w.write_meta('sub/one.txt', 'm'.bytes())!
	assert r.read('sub/one.txt')!.bytestr() == '1'
	assert r.read_meta('sub/one.txt')!.bytestr() == 'm'
	// `.meta` files are not listed.
	assert r.read_directory('sub')! == ['sub/one.txt']
	assert r.is_directory('sub')
}

// Bevy's `extra_source` example: a named source next to the default one.
fn test_extra_source_registered_before_the_plugin() {
	root := os.join_path(os.temp_dir(), 'volery_extra_source_${os.getpid()}')
	os.mkdir_all(root)!
	defer {
		os.rmdir_all(root) or {}
	}
	os.write_file(os.join_path(root, 'hello.txt'), 'from the extra source')!
	mut a := app.App.new()
	register_asset_source(mut a, 'example_files', AssetSourceBuilder.platform_default(root,
		none))
	a.add_plugins(AssetPlugin{})
	init_asset[IoText](mut a)
	register_loader[IoTextLoader, IoText, IoTextSettings](mut a, IoTextLoader{})
	server := a.world().resource[AssetServer]()
	h := server.load[IoText]('example_files://hello.txt')
	server.pin(h.id)!
	assert io_wait(mut a, 'example_files://hello.txt') == .loaded
	assert a.world().resource[Assets[IoText]]().get_handle(h)?.text == 'from the extra source'
	missing := server.load[IoText]('nowhere://x.txt')
	server.pin(missing.id)!
	assert io_wait(mut a, 'nowhere://x.txt') == .failed
}

// CountingReader wraps another reader (Bevy's `custom_asset_reader`
// example logs each read).
struct CountingReader {
	inner AssetReader
mut:
	reads &int
}

fn (r CountingReader) read(path string) ![]u8 {
	unsafe {
		*r.reads += 1
	}
	return r.inner.read(path)!
}

fn (r CountingReader) read_meta(path string) ![]u8 {
	return r.inner.read_meta(path)!
}

fn (r CountingReader) read_directory(path string) ![]string {
	return r.inner.read_directory(path)!
}

fn (r CountingReader) is_directory(path string) bool {
	return r.inner.is_directory(path)
}

fn test_custom_default_reader_and_memory_source() {
	mut dir := &MemoryDir{}
	dir.insert_asset('m.txt', 'memory'.bytes())
	mut reads := &int(unsafe { malloc(sizeof(int)) })
	unsafe {
		*reads = 0
	}
	mut a := app.App.new()
	register_asset_source(mut a, '', AssetSourceBuilder{
		reader: fn [dir, reads] () AssetReader {
			return CountingReader{
				inner: MemoryAssetReader{dir}
				reads: reads
			}
		}
	})
	a.add_plugins(AssetPlugin{})
	init_asset[IoText](mut a)
	register_loader[IoTextLoader, IoText, IoTextSettings](mut a, IoTextLoader{})
	server := a.world().resource[AssetServer]()
	h := server.load[IoText]('m.txt')
	server.pin(h.id)!
	assert io_wait(mut a, 'm.txt') == .loaded
	assert a.world().resource[Assets[IoText]]().get_handle(h)?.text == 'memory'
	assert *reads == 1
	// A source added after the plugin works too.
	mut other := &MemoryDir{}
	other.insert_asset('o.txt', 'other'.bytes())
	register_asset_source(mut a, 'mem', AssetSourceBuilder{
		reader: fn [other] () AssetReader {
			return MemoryAssetReader{other}
		}
	})
	ho := server.load[IoText]('mem://o.txt')
	server.pin(ho.id)!
	assert io_wait(mut a, 'mem://o.txt') == .loaded
	assert server.get_source('mem')!.id == 'mem'
}
