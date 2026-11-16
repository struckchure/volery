module gltf

import x.json2
import time
import volery.pkg.app
import volery.pkg.asset

struct TestExtension {}

fn (_ TestExtension) name() string {
	return 'TEST_material'
}

fn (_ TestExtension) process(document map[string]json2.Any, mut output Gltf) ! {
	extensions := meta_obj(document, 'extensions')!
	payload := meta_obj(extensions, 'TEST_material')!
	output.materials[0].metallic_factor = meta_float(payload, 'metallic', 1)!
}

fn test_extension_handler_accepts_required_and_changes_typed_output() {
	bytes := '{"asset":{"version":"2.0"},"extensionsUsed":["TEST_material"],"extensionsRequired":["TEST_material"],
		"extensions":{"TEST_material":{"metallic":0.25}},"materials":[{}]}'.bytes()
	if _ := parse(bytes, {}) {
		assert false
	}
	g := parse_with_handlers(bytes, {}, [ExtensionHandler(TestExtension{})])!
	assert g.materials[0].metallic_factor == 0.25
	if _ := parse_with_handlers(bytes, {}, [ExtensionHandler(TestExtension{}), TestExtension{}]) {
		assert false
	}
	bad := '{"asset":{"version":"2.0"},"extensions":{"TEST_material":{"metallic":"bad"}},"materials":[{}]}'
	if _ := parse_with_handlers(bad.bytes(), {}, [ExtensionHandler(TestExtension{})]) {
		assert false
	}
}

fn test_asset_server_handlers_run_before_label_publication() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(GltfPlugin{ handlers: [ExtensionHandler(TestExtension{})] })
	server := application.world().resource[asset.AssetServer]()
	for value in ['0.25', '"invalid"'] {
		path := 'embedded://handler-${value.len}.gltf'
		server.embed(path.all_after('embedded://'), ('{"asset":{"version":"2.0"},
			"extensionsUsed":["TEST_material"],"extensionsRequired":["TEST_material"],
			"extensions":{"TEST_material":{"metallic":${value}}},"materials":[{}]}').bytes())
		handle := server.load[Gltf](path)
		mut assets := asset.Assets[Gltf]{ store: application.world().resource[asset.Assets[Gltf]]().store }
		owner := assets.retain(handle)!
		for _ in 0 .. 500 {
			application.update()
			if server.load_state(path) in [.loaded, .failed] {
				break
			}
			time.sleep(2 * time.millisecond)
		}
		if value == '0.25' {
			assert server.load_state(path) == .loaded
			model := application.world().resource[asset.Assets[Gltf]]().get_handle(handle)?
			assert model.materials[0].metallic_factor == 0.25
			label := server.get_handle[GltfMaterial]('${path}#Material0')?
			assert application.world().resource[asset.Assets[GltfMaterial]]().get_handle(label)?.metallic_factor == 0.25
		} else {
			assert server.load_state(path) == .failed
			assert server.get_handle[GltfMaterial]('${path}#Material0') == none
		}
		owner.release()!
	}
}
