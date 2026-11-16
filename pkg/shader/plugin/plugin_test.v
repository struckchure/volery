module plugin

import os
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.shader

fn wait_loaded(mut a app.App, path string) {
	for _ in 0 .. 500 {
		a.update()
		server := a.world().resource[asset.AssetServer]()
		if server.load_state(path) in [.loaded, .failed] {
			return
		}
		time.sleep(2 * time.millisecond)
	}
}

fn test_shader_loader_loads_imports() {
	dir := os.join_path(os.temp_dir(), 'volery_shader_plugin_test')
	os.rmdir_all(dir) or {}
	os.mkdir_all(os.join_path(dir, 'shaders'))!
	os.write_file(os.join_path(dir, 'shaders', 'lib.glsl'), 'float twice(float x) { return x * 2.0; }')!
	os.write_file(os.join_path(dir, 'shaders', 'root.glsl'), 'import package::shaders::lib::twice;\nfloat k() { return twice(1.0); }')!
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{
		file_path: dir
	})
	a.add_plugins(ShaderPlugin{})
	server := a.world().resource[asset.AssetServer]()
	h := server.load[shader.Shader]('shaders/root.glsl')
	server.pin(h.id)!
	defer {
		server.unpin(h.id) or { panic(err) }
	}
	wait_loaded(mut a, 'shaders/root.glsl')
	wait_loaded(mut a, 'shaders/lib.glsl')
	shaders := a.world().resource[asset.Assets[shader.Shader]]()
	root := shaders.get_handle(h) or { panic('root shader not loaded') }
	assert root.import_path == shader.import_asset('/shaders/root')
	assert root.file_dependencies == ['shaders/lib.glsl']
	assert server.load_state('shaders/lib.glsl') == .loaded
	for _ in 0 .. 4 {
		a.update()
		assert server.load_state('shaders/lib.glsl') == .loaded
		assert shaders.len() == 2
		server.audit(a.world())!
	}
	server.unpin(h.id)!
	for _ in 0 .. 4 {
		a.update()
	}
	assert shaders.is_empty()
	assert server.load_state('shaders/root.glsl') == .not_loaded
	assert server.load_state('shaders/lib.glsl') == .not_loaded
	// The deferred unpin is safe after collection invalidates the root's claims.
}
