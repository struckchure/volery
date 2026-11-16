module gltf

import encoding.base64
import os
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.image
import volery.pkg.mesh

fn test_local_fixture_load() ! {
	g := load(os.join_path(os.dir(@FILE), 'testdata', 'triangle.gltf'))!
	assert g.meshes[0].name == 'Triangle'
}

fn test_asset_server_embedded_source_external_buffers_and_labels() ! {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(GltfPlugin{})
	server := a.world().resource[asset.AssetServer]()
	// Resolve sibling resources through the same embedded source, preserving
	// the URI's encoded path for parse() while decoding the actual read path.
	fixture_bytes := os.read_bytes(os.join_path(os.dir(@FILE), 'testdata', 'triangle.gltf'))!
	text := fixture_bytes.bytestr().replace('data:application/octet-stream;base64,AAAAAAAAAAAAAAAAAACAPwAAAAAAAAAAAAAAAAAAgD8AAAAA',
		'tiny%20buffer.bin').replace('"scene": 0,',
		'"scene": 0, "images":[{"uri":"pixel.png"}], "textures":[{"source":0,"sampler":0}], "samplers":[{"magFilter":9728,"wrapS":33071}], "materials":[{}],')
	server.embed('models/tiny.gltf', text.bytes())
	server.embed('models/tiny buffer.bin',
		base64.decode('AAAAAAAAAAAAAAAAAACAPwAAAAAAAAAAAAAAAAAAgD8AAAAA'))
	pixel := image.Image.new_fill(1, 1, [u8(255), 127, 0, 255], .rgba8_unorm)
	server.embed('models/pixel.png', image.encode_png(&pixel)!)
	path := 'embedded://models/tiny.gltf'
	handle := server.load[Gltf](path)
	mut assets := asset.Assets[Gltf]{ store: a.world().resource[asset.Assets[Gltf]]().store }
	owner := assets.retain(handle)!
	defer { owner.release() or { panic(err) } }
	for _ in 0 .. 500 {
		a.update()
		if server.load_state(path) in [.loaded, .failed] {
			break
		}
		time.sleep(2 * time.millisecond)
	}
	assert server.load_state(path) == .loaded
	g := a.world().resource[asset.Assets[Gltf]]().get_handle(handle) or { panic('not loaded') }
	assert g.meshes[0].primitives[0].mesh.count_vertices() == 3
	mh := server.get_handle[mesh.Mesh]('${path}#Mesh0/Primitive0') or { panic('missing mesh label') }
	m := a.world().resource[asset.Assets[mesh.Mesh]]().get_handle(mh) or { panic('mesh absent') }
	assert m.count_vertices() == 3
	sh := server.get_handle[GltfScene]('${path}#Scene0') or { panic('missing scene label') }
	scene := a.world().resource[asset.Assets[GltfScene]]().get_handle(sh) or { panic('scene absent') }
	assert scene.nodes == [0]
	th := server.get_handle[image.Image]('${path}#Texture0') or { panic('missing texture label') }
	texture := a.world().resource[asset.Assets[image.Image]]().get_handle(th) or { panic('texture absent') }
	assert texture.pixel_rgba8(0, 0) == [u8(255), 127, 0, 255]!
	assert texture.sampler.descriptor.address_mode_u == .clamp_to_edge
	assert texture.sampler.descriptor.mag_filter == .nearest
	assert g.texture_image(0, true)!.format == .rgba8_unorm_srgb
	material_handle := server.get_handle[GltfMaterial]('${path}#Material0') or { panic('missing material label') }
	material := a.world().resource[asset.Assets[GltfMaterial]]().get_handle(material_handle) or { panic('material absent') }
	assert material.metallic_factor == 1
}

fn test_png_sources_and_material_colour_space_policy() ! {
	pixel := image.Image.new_fill(1, 1, [u8(255), 127, 0, 255], .rgba8_unorm)
	png := image.encode_png(&pixel)!
	data := base64.encode(png)
	for text in [
		'{"asset":{"version":"2.0"},"images":[{"uri":"data:image/png;base64,${data}"}],"textures":[{"source":0}],"materials":[{"pbrMetallicRoughness":{"baseColorTexture":{"index":0}},"normalTexture":{"index":0}}]}',
		'{"asset":{"version":"2.0"},"images":[{"uri":"pixel.png"}]}',
		'{"asset":{"version":"2.0"},"images":[{"uri":"pixel%2Epng"}]}',
		'{"asset":{"version":"2.0"},"images":[{"uri":"extensionless"}]}',
		'{"asset":{"version":"2.0"},"buffers":[{"uri":"pixels.bin","byteLength":${png.len}}],"bufferViews":[{"buffer":0,"byteLength":${png.len}}],"images":[{"bufferView":0,"mimeType":"image/png"}]}',
	] {
		g := parse(text.bytes(), {
			'pixel.png':     png
			'pixel%2Epng':   png
			'extensionless': png
			'pixels.bin':    png
		})!
		assert g.images.len == 1
		assert g.images[0].image.pixel_rgba8(0, 0) == [u8(255), 127, 0, 255]!
		assert g.images[0].image.format == .rgba8_unorm
	}
}
