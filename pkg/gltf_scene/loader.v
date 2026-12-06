module gltf_scene

import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.gltf
import volery.pkg.image
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.transform
import volery.pkg.world_serialization

// GltfSceneAsset is the root for the opt-in engine integration loader.
// Load this parent first, then request #SceneN as WorldAsset. Do not request
// the same parent path as gltf.Gltf: the AssetServer keys roots by path.
pub struct GltfSceneAsset {
pub:
	source    gltf.Gltf
	scenes    []asset.Handle[world_serialization.WorldAsset]
	materials []asset.Handle[pbr.StandardMaterial]
	meshes    map[string]asset.Handle[mesh.Mesh]
	// animations are the `#AnimationN` clips; named_animations by glTF
	// name (Bevy's `Gltf::animations` / `named_animations`).
	animations       []asset.Handle[animation.AnimationClip]
	named_animations map[string]asset.Handle[animation.AnimationClip]
	// skins are the `#InverseBindMatricesN` assets.
	skins []asset.Handle[mesh.SkinnedMeshInverseBindposes]
}

pub struct GltfSceneLoader {
pub:
	options           SpawnOptions
	handlers          []gltf.ExtensionHandler
	material_handlers []pbr.GltfMaterialHandler
}

// extensions lists the standard JSON and binary glTF containers.
pub fn (_ &GltfSceneLoader) extensions() []string {
	return ['gltf', 'glb']
}

// load stages typed WorldAsset labels only after static scene conversion.
pub fn (loader &GltfSceneLoader) load(bytes []u8, settings &gltf.GltfLoaderSettings, mut ctx asset.LoadContext) !GltfSceneAsset {
	mut g := gltf.read_asset(bytes, loader.handlers, mut ctx)!
	options := SpawnOptions{
		...loader.options
		convert_coordinates: if settings.convert_coordinates.rotate_scene_entity
			|| settings.convert_coordinates.rotate_meshes {
			settings.convert_coordinates
		} else {
			loader.options.convert_coordinates
		}
	}
	rotate_meshes := options.convert_coordinates.rotate_meshes
	// Reject unsupported static content before staging any scene labels.
	mut prepared_scenes := [][]PreparedNode{}
	for index, _ in g.scenes {
		prepared_scenes << prepare_nodes(&g, index, options)!
	}
	materials := publish_gltf_materials(&g, mut ctx, loader.material_handlers)!
	mut meshes := map[string]asset.Handle[mesh.Mesh]{}
	for i, source in g.meshes {
		handle := ctx.add_labeled_asset[gltf.GltfMesh]('Mesh${i}', source)
		g.asset_dependencies << asset.ExplicitDependency{handle.id.untyped()}
		for j, primitive in source.primitives {
			label := 'Mesh${i}/Primitive${j}'
			if primitive.material < -1 || primitive.material >= g.materials.len {
				return error('gltf_scene: ${label} material index out of range')
			}
			material := if primitive.material == -1 {
				gltf.GltfMaterial{}
			} else {
				g.materials[primitive.material]
			}
			mut render_mesh := prepare_render_mesh(&primitive.mesh, material)!
			if rotate_meshes {
				convert_mesh_coordinates(mut render_mesh)
			}
			meshes[label] = ctx.add_labeled_asset[mesh.Mesh](label, render_mesh)
		}
	}
	for index, material in g.materials {
		handle := ctx.add_labeled_asset[gltf.GltfMaterial]('Material${index}', material)
		g.asset_dependencies << asset.ExplicitDependency{handle.id.untyped()}
	}
	for index, pixels in g.images {
		if pixels.uri != '' && shares_external_images(ctx) {
			// A file beside the glTF is its own asset (materials load it by
			// path), as in Bevy; no labelled copy per glTF file.
			continue
		}
		handle := ctx.add_labeled_asset[image.Image]('Image${index}', pixels.image)
		g.asset_dependencies << asset.ExplicitDependency{handle.id.untyped()}
	}
	mut skins := []asset.Handle[mesh.SkinnedMeshInverseBindposes]{}
	for index, skin in g.skins {
		skins << ctx.add_labeled_asset[mesh.SkinnedMeshInverseBindposes]('InverseBindMatrices${index}',
			mesh.SkinnedMeshInverseBindposes{if rotate_meshes {
				inverse_bindposes(skin).map(it.mul_mat4(gltf_conversion_mat4))
			} else {
				inverse_bindposes(skin)
			}})
	}
	clips, clip_names := animation_clips(&g)!
	mut animations := []asset.Handle[animation.AnimationClip]{}
	mut named_animations := map[string]asset.Handle[animation.AnimationClip]{}
	for index, clip in clips {
		h := ctx.add_labeled_asset[animation.AnimationClip]('Animation${index}', clip)
		animations << h
		if clip_names[index] != '' {
			named_animations[clip_names[index]] = h
		}
	}
	roots := animation_roots(&g)
	default_material := ctx.add_labeled_asset[pbr.StandardMaterial]('PbrDefaultMaterial',
		pbr.StandardMaterial{ metallic: 1, perceptual_roughness: 1 })
	g.asset_dependencies << asset.ExplicitDependency{default_material.id.untyped()}
	mut scenes := []asset.Handle[world_serialization.WorldAsset]{}
	for index, source in g.scenes {
		handle := ctx.add_labeled_asset[gltf.GltfScene]('SceneData${index}', source)
		g.asset_dependencies << asset.ExplicitDependency{handle.id.untyped()}
		mut scene_meshes := map[string]asset.Handle[mesh.Mesh]{}
		mut used := map[string]asset.ExplicitDependency{}
		mut implicit := ?asset.Handle[pbr.StandardMaterial](none)
		for entry in prepared_scenes[index] {
			node := g.nodes[entry.index]
			if node.skin != -1 {
				used['Skin${node.skin}'] = asset.ExplicitDependency{skins[node.skin].id.untyped()}
			}
			if node.mesh == -1 {
				continue
			}
			for primitive_index, primitive in g.meshes[node.mesh].primitives {
				label := 'Mesh${node.mesh}/Primitive${primitive_index}'
				scene_meshes[label] = meshes[label]
				used[label] = asset.ExplicitDependency{meshes[label].id.untyped()}
				if primitive.material == -1 {
					implicit = default_material
					used['default'] = asset.ExplicitDependency{default_material.id.untyped()}
				} else {
					used['Material${primitive.material}'] = asset.ExplicitDependency{materials[primitive.material].id.untyped()}
				}
			}
		}
		scene := world_serialization.WorldAsset{
			blueprint:    GltfBlueprint{
				source:           blueprint_source(&g, index, prepared_scenes[index])
				index:            index
				options:          options
				materials:        materials
				meshes:           scene_meshes
				default_material: implicit
				rig:              SceneRig{roots, skins}
			}
			dependencies: used.values()
		}
		scenes << ctx.add_labeled_asset[world_serialization.WorldAsset]('Scene${index}', scene)
	}
	if shares_external_images(ctx) {
		// The asset keeps its source document, but not the pixels of image
		// files it shares as assets (1 MB a file for a kit's colour map).
		for i, im in g.images {
			if im.uri != '' {
				g.images[i] = gltf.GltfImage{
					name:      im.name
					mime_type: im.mime_type
					uri:       im.uri
					extras:    im.extras
				}
			}
		}
	}
	return GltfSceneAsset{
		source:           g
		scenes:           scenes
		materials:        materials
		meshes:           meshes
		animations:       animations
		named_animations: named_animations
		skins:            skins
	}
}

// A scene recipe needs indices and static component metadata, not source image
// pixels or decoded accessor columns. Keep only reachable metadata and primitive
// material references; geometry is supplied by the actual labelled handles.
fn blueprint_source(g &gltf.Gltf, index int, prepared []PreparedNode) gltf.Gltf {
	mut result := gltf.Gltf{
		nodes:     []gltf.GltfNode{len: g.nodes.len}
		meshes:    []gltf.GltfMesh{len: g.meshes.len}
		materials: []gltf.GltfMaterial{len: g.materials.len}
		scenes:    []gltf.GltfScene{len: g.scenes.len}
		cameras:   []gltf.GltfCamera{len: g.cameras.len}
		lights:    []gltf.GltfLight{len: g.lights.len}
	}
	// Skins without their accessor data: spawning maps the joints and takes
	// the inverse bind poses from the labelled assets.
	for skin in g.skins {
		result.skins << gltf.GltfSkin{
			name:     skin.name
			joints:   skin.joints
			skeleton: skin.skeleton
		}
	}
	result.scenes[index] = g.scenes[index]
	for entry in prepared {
		node := g.nodes[entry.index]
		result.nodes[entry.index] = node
		if node.camera != -1 {
			result.cameras[node.camera] = g.cameras[node.camera]
		}
		if node.light != -1 {
			result.lights[node.light] = g.lights[node.light]
		}
		if node.mesh != -1 {
			mut primitives := []gltf.GltfPrimitive{}
			for source in g.meshes[node.mesh].primitives {
				// Target counts (not their data) size `MorphWeights`.
				primitives << gltf.GltfPrimitive{
					material: source.material
					targets:  []map[string]gltf.AccessorData{len: source.targets.len}
				}
			}
			result.meshes[node.mesh] = gltf.GltfMesh{
				name:       g.meshes[node.mesh].name
				primitives: primitives
				weights:    g.meshes[node.mesh].weights
			}
		}
	}
	return result
}

struct GltfBlueprint {
	source           gltf.Gltf
	index            int
	options          SpawnOptions
	materials        []asset.Handle[pbr.StandardMaterial]
	meshes           map[string]asset.Handle[mesh.Mesh]
	default_material ?asset.Handle[pbr.StandardMaterial]
	rig              SceneRig
}

fn (blueprint GltfBlueprint) instantiate(mut world ecs.World, root ecs.Entity) !world_serialization.WorldInstance {
	converted := pbr.GltfPbrAssets{ materials: blueprint.materials }
	instance := spawn_scene_assets(&blueprint.source, blueprint.index, &converted, mut world,
		blueprint.options, blueprint.meshes, blueprint.default_material, blueprint.rig)!
	// Transform propagation walks from hierarchy roots. Preserve an authored
	// root transform; supply identity when the caller only inserted a scene root.
	if _ := world.get[transform.Transform](root) {
	} else {
		world.insert(root, transform.identity)!
	}
	if _ := world.get[camera.Visibility](root) {
	} else {
		world.insert(root, camera.Visibility.inherited)!
	}
	world.insert(instance.root, ecs.ChildOf{root})!
	instance.release()!
	return world_serialization.WorldInstance{ entities: [instance.root] }
}

// GltfScenePlugin replaces, not supplements, GltfPlugin for gltf/glb routing.
// AssetPlugin is required. WorldSerializationPlugin is installed automatically;
// TransformPlugin and rendering plugins remain application policy.
pub struct GltfScenePlugin {
pub:
	options           SpawnOptions
	handlers          []gltf.ExtensionHandler
	material_handlers []pbr.GltfMaterialHandler
}

// build reserves gltf/glb routing and installs typed asset stores and spawning.
pub fn (plugin GltfScenePlugin) build(mut application app.App) {
	gltf.reserve_loader_route(mut application, 'GltfScenePlugin')
	if !application.is_plugin_added[world_serialization.WorldSerializationPlugin]() {
		application.add_plugins(world_serialization.WorldSerializationPlugin{})
	}
	asset.init_asset[GltfSceneAsset](mut application)
	asset.init_asset[gltf.GltfMesh](mut application)
	asset.init_asset[gltf.GltfMaterial](mut application)
	asset.init_asset[gltf.GltfScene](mut application)
	asset.init_asset[mesh.Mesh](mut application)
	asset.init_asset[mesh.SkinnedMeshInverseBindposes](mut application)
	asset.init_asset[animation.AnimationClip](mut application)
	asset.init_asset[pbr.StandardMaterial](mut application)
	asset.init_asset[image.Image](mut application)
	asset.register_loader[GltfSceneLoader, GltfSceneAsset, gltf.GltfLoaderSettings](mut application,
		GltfSceneLoader{ options: plugin.options, handlers: plugin.handlers, material_handlers: plugin.material_handlers })
}
