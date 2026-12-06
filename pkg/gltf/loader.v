module gltf

import os
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.image
import volery.pkg.mesh

// GltfConvertCoordinates converts glTF's coordinates (+Z forward) to
// Volery's (-Z forward), as Bevy's: `rotate_scene_entity` turns the scene
// root 180° about Y; `rotate_meshes` negates x and z of the mesh assets
// (positions, normals, tangents, morph targets and inverse bind poses) and
// gives the mesh entities the opposite turn, so they keep their place in
// the node hierarchy.
pub struct GltfConvertCoordinates {
pub:
	rotate_scene_entity bool
	rotate_meshes       bool
}

// GltfLoaderSettings are a load's settings (Bevy's, as far as Volery's
// loader reads them; from the asset's `.meta` file). Runtime handlers
// belong to the loader/plugin.
pub struct GltfLoaderSettings {
pub:
	// convert_coordinates overrides the plugin's default conversion when
	// either flag is set. Bevy's is an `Option` (`None`: the plugin's
	// default); Volery's reflect reads no optional structs, so a load
	// cannot turn a plugin-wide conversion off.
	convert_coordinates GltfConvertCoordinates
}

pub struct GltfLoader {
pub:
	handlers []ExtensionHandler
}

// extensions lists the JSON and binary container extensions.
pub fn (l &GltfLoader) extensions() []string {
	return ['gltf', 'glb']
}

// load tracks external reads through the AssetServer and publishes only after
// the complete document has passed validation. Scene labels are GltfScene,
// not DynamicWorld: the latter needs renderer/component registration policy.
pub fn (l &GltfLoader) load(bytes []u8, _ &GltfLoaderSettings, mut ctx asset.LoadContext) !Gltf {
	mut g := read_asset(bytes, l.handlers, mut ctx)!
	publish_assets(mut g, mut ctx)!
	return g
}

// read_asset resolves external bytes with source-relative LoadContext reads,
// without publishing labels. Integration loaders can choose typed scene labels
// after performing their own conversion and validation.
pub fn read_asset(bytes []u8, handlers []ExtensionHandler, mut ctx asset.LoadContext) !Gltf {
	root, _ := document(bytes)!
	mut resources := map[string][]u8{}
	for uri in external_uris(root)! {
		resources[uri] = ctx.read_asset_bytes(resolve_uri(ctx.path, uri)!)!
	}
	return parse_with_handlers(bytes, resources, handlers)!
}

// resolve_uri is the asset path of a relative glTF URI next to `base`.
pub fn resolve_uri(base asset.AssetPath, uri string) !string {
	relative := local_uri(uri)!
	return asset.AssetPath{
		source: base.source
		path:   os.join_path(os.dir(base.path), relative)
	}.str()
}

// publish_assets publishes the reader's renderer-neutral labels.
pub fn publish_assets(mut g Gltf, mut ctx asset.LoadContext) ! {
	for i, m in g.meshes {
		handle := ctx.add_labeled_asset[gltf.GltfMesh]('Mesh${i}', m)
		g.asset_dependencies << asset.ExplicitDependency{handle.id.untyped()}
		for j, primitive in m.primitives {
			primitive_handle := ctx.add_labeled_asset[mesh.Mesh]('Mesh${i}/Primitive${j}', primitive.mesh)
			g.asset_dependencies << asset.ExplicitDependency{primitive_handle.id.untyped()}
		}
	}
	for i, m in g.materials {
		handle := ctx.add_labeled_asset[gltf.GltfMaterial]('Material${i}', m)
		g.asset_dependencies << asset.ExplicitDependency{handle.id.untyped()}
	}
	for i, im in g.images {
		handle := ctx.add_labeled_asset[image.Image]('Image${i}', im.image)
		g.asset_dependencies << asset.ExplicitDependency{handle.id.untyped()}
	}
	for i, texture in g.textures {
		if texture.source != -1 {
			handle := ctx.add_labeled_asset[image.Image]('Texture${i}', g.texture_image(i, false)!)
			g.asset_dependencies << asset.ExplicitDependency{handle.id.untyped()}
		}
	}
	for i, scene in g.scenes {
		handle := ctx.add_labeled_asset[gltf.GltfScene]('Scene${i}', scene)
		g.asset_dependencies << asset.ExplicitDependency{handle.id.untyped()}
	}
}

// GltfPlugin requires AssetPlugin first. No PBR, light or render plugin is
// needed. Load the parent Gltf path before requesting its labelled sub-assets.
pub struct GltfPlugin {
pub:
	handlers []ExtensionHandler
}

// GltfLoaderRoute prevents competing gltf/glb root-type registrations. Engine
// integration loaders reserve the same route before registering their loader.
pub struct GltfLoaderRoute {
pub:
	name string
}

// reserve_loader_route rejects competing gltf/glb root-type loader plugins.
pub fn reserve_loader_route(mut application app.App, name string) {
	if previous := application.world().get_resource[GltfLoaderRoute]() {
		panic('gltf: ${name} conflicts with ${previous.name}; use one gltf/glb loader plugin')
	}
	application.insert_resource(GltfLoaderRoute{name})
}

// build registers the root asset, labelled asset types and loader.
pub fn (p GltfPlugin) build(mut a app.App) {
	reserve_loader_route(mut a, 'GltfPlugin')
	asset.init_asset[Gltf](mut a)
	asset.init_asset[GltfMesh](mut a)
	asset.init_asset[mesh.Mesh](mut a)
	asset.init_asset[GltfMaterial](mut a)
	asset.init_asset[image.Image](mut a)
	asset.init_asset[GltfScene](mut a)
	asset.register_loader[GltfLoader, Gltf, GltfLoaderSettings](mut a, GltfLoader{
		handlers: p.handlers
	})
}

// texture_image returns pixels with the texture's sampler. The caller supplies
// slot colour space: true for base colour/emissive, false for normal/ORM data.
pub fn (g &Gltf) texture_image(index int, is_srgb bool) !image.Image {
	check_index(index, g.textures.len, 'texture')!
	t := g.textures[index]
	check_index(t.source, g.images.len, 'texture.source')!
	mut out := g.images[t.source].image
	out.format = if is_srgb { .rgba8_unorm_srgb } else { .rgba8_unorm }
	if t.sampler != -1 {
		check_index(t.sampler, g.samplers.len, 'texture.sampler')!
	}
	s := if t.sampler == -1 { GltfSampler{} } else { g.samplers[t.sampler] }
	out.sampler = image.ImageSampler{
		is_default: false
		descriptor: image.ImageSamplerDescriptor{
			address_mode_u: sampler_address(s.wrap_s)
			address_mode_v: sampler_address(s.wrap_t)
			mag_filter:     if s.mag_filter == 9728 { .nearest } else { .linear }
			min_filter:     if s.min_filter in [9728, 9984, 9986] { .nearest } else { .linear }
			mipmap_filter:  if s.min_filter in [9984, 9985] { .nearest } else { .linear }
			lod_max_clamp:  if s.min_filter in [9728, 9729] { 0 } else { 32 }
		}
	}
	return out
}

fn sampler_address(value int) image.AddressMode {
	return match value {
		33071 { .clamp_to_edge }
		33648 { .mirror_repeat }
		else { .repeat }
	}
}
