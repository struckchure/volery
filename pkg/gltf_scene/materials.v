module gltf_scene

import volery.pkg.asset
import volery.pkg.gltf
import volery.pkg.image
import volery.pkg.pbr
import x.json2

// Scene loading publishes images from glTF texture info, not handles captured
// from another World/store. Validate callback output before temporary ids exist
// so a foreign image id cannot accidentally alias a conversion image id.
struct SceneMaterialHandler {
	inner pbr.GltfMaterialHandler
}

fn (handler SceneMaterialHandler) name() string {
	return handler.inner.name()
}

fn (handler SceneMaterialHandler) convert(source &gltf.GltfMaterial, payload map[string]json2.Any, mut material pbr.StandardMaterial) ! {
	handler.inner.convert(source, payload, mut material)!
	$for field in pbr.StandardMaterial.fields {
		$if field.typ is ?pbr.MaterialTexture {
			reject_handler_texture(material.$(field.name))!
		}
	}
}

fn reject_handler_texture(texture ?pbr.MaterialTexture) ! {
	if _ := texture {
		return error('gltf_scene: material handlers cannot capture external texture handles; use typed glTF texture inputs')
	}
}

// publish_gltf_materials uses the same strict converter as explicit insertion,
// but remaps all material inputs to AssetServer labels before publication.
// Callers register Image/StandardMaterial stores before loading the parent.
fn publish_gltf_materials(g &gltf.Gltf, mut ctx asset.LoadContext, handlers []pbr.GltfMaterialHandler) ![]asset.Handle[pbr.StandardMaterial] {
	mut materials := asset.Assets.new[pbr.StandardMaterial]()
	mut images := asset.Assets.new[image.Image]()
	wrapped := handlers.map(pbr.GltfMaterialHandler(SceneMaterialHandler{it}))
	converted := pbr.insert_gltf_materials(g, mut materials, mut images, wrapped)!
	defer {
		converted.release() or { panic(err) }
	}
	mut remapped := map[string]asset.Handle[image.Image]{}
	for label, original in converted.images {
		pixels := images.get_handle(original) or { return error('pbr: missing converted pixels') }
		remapped[original.id.str()] = ctx.add_labeled_asset[image.Image](label, *pixels)
	}
	mut handles := []asset.Handle[pbr.StandardMaterial]{}
	for index, handle in converted.materials {
		source := materials.get_handle(handle) or { return error('pbr: missing converted material') }
		mut value := *source
		$for field in pbr.StandardMaterial.fields {
			$if field.typ is ?pbr.MaterialTexture {
				if texture := value.$(field.name) {
					value.$(field.name) = remap_gltf_texture(texture, remapped)!
				}
			}
		}
		handles << ctx.add_labeled_asset[pbr.StandardMaterial]('PbrMaterial${index}', value)
	}
	return handles
}

fn remap_gltf_texture(source pbr.MaterialTexture, remapped map[string]asset.Handle[image.Image]) !pbr.MaterialTexture {
	handle := remapped[source.handle.id.str()] or {
		return error('pbr: material handler supplied an external texture without a published label')
	}
	return pbr.MaterialTexture{ ...source, handle: handle }
}
