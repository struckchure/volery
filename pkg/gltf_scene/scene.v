module gltf_scene

import math as stdmath
import volery.pkg.animation
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.gltf
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.transform

// SpawnOptions makes engine-specific limits explicit. Unbounded point/spot
// lights require an authored fallback range because engine clustering is finite.
pub struct SpawnOptions {
pub:
	infinite_camera_culling_far f32 = 1000
	unbounded_light_range       ?f32
	cameras_active              bool
	// convert_coordinates is the default coordinate conversion (Bevy's
	// `GltfPlugin::convert_coordinates`); a load's settings override it.
	convert_coordinates gltf.GltfConvertCoordinates
}

// gltf_conversion_rotation is the half turn about Y that converts glTF's
// +Z forward to -Z (Bevy's `CONVERSION_TRANSFORM`).
const gltf_conversion_rotation = math.quat_from_xyzw(0, 1, 0, 0)

// SceneRoot identifies the synthetic parent of one instantiated glTF scene.
pub struct SceneRoot {
pub:
	scene_index int
	name        string
}

// NodeSource preserves source identity and metadata on instantiated nodes.
pub struct NodeSource {
pub:
	index int
	node  gltf.GltfNode
}

// PrimitiveEntity maps a node's primitive instance to its ECS entity.
pub struct PrimitiveEntity {
pub:
	node_index      int
	mesh_index      int
	primitive_index int
	entity          ecs.Entity
}

// SceneInstance retains the assets it uses independently of plain handle
// copies. Registered ECS components additionally own their loaded dependencies.
pub struct SceneInstance {
pub:
	root             ecs.Entity
	nodes            map[int]ecs.Entity
	primitives       []PrimitiveEntity
	meshes           map[string]asset.Handle[mesh.Mesh]
	default_material ?asset.Handle[pbr.StandardMaterial]
	mesh_owners      []asset.StrongHandle[mesh.Mesh]
	material_owners  []asset.StrongHandle[pbr.StandardMaterial]
}

// release relinquishes explicit leases without despawning or removing assets.
pub fn (instance SceneInstance) release() ! {
	for owner in instance.mesh_owners {
		owner.release()!
	}
	for owner in instance.material_owners {
		owner.release()!
	}
}

// despawn recursively removes the scene hierarchy and releases explicit leases.
pub fn (instance SceneInstance) despawn(mut world ecs.World) ! {
	world.despawn(instance.root)
	instance.release()!
}

@[volery.ecs.Bundle]
struct NodeBundle {
	local      transform.Transform
	source     NodeSource
	visibility camera.Visibility
}

@[volery.ecs.Bundle]
struct PrimitiveBundle {
	mesh       mesh.Mesh3d
	material   pbr.MeshMaterial3d[pbr.StandardMaterial]
	visibility camera.Visibility
}

struct PreparedNode {
mut:
	index       int
	parent      int = -1
	local       transform.Transform
	projection  ?camera.Projection
	point       ?light.PointLight
	spot        ?light.SpotLight
	directional ?light.DirectionalLight
}

// spawn_scene validates the selected static scene and referenced loaded
// materials before mutating World or asset stores. Meshes and a needed glTF
// default material are inserted into the World's existing Assets resources.
// Runtime animation/skinning is not implemented; selected skins and nonzero
// morph weights fail rather than spawning a misleading deformed scene.
pub fn spawn_scene(g &gltf.Gltf, scene_index int, converted &pbr.GltfPbrAssets, mut world ecs.World, options SpawnOptions) !SceneInstance {
	return spawn_scene_assets(g, scene_index, converted, mut world, options, {}, none, SceneRig{
		roots: animation_roots(g)
	})
}

// SceneRig is what spawning needs for animation and skinning: the
// animation roots (players) and, from the asset loader, the skins'
// inverse bind poses (empty: they are added to the World's assets).
struct SceneRig {
	roots map[int]bool
	skins []asset.Handle[mesh.SkinnedMeshInverseBindposes]
}

fn spawn_scene_assets(g &gltf.Gltf, scene_index int, converted &pbr.GltfPbrAssets, mut world ecs.World, options SpawnOptions, supplied_meshes map[string]asset.Handle[mesh.Mesh], supplied_default ?asset.Handle[pbr.StandardMaterial], rig SceneRig) !SceneInstance {
	if scene_index < 0 || scene_index >= g.scenes.len {
		return error('gltf_scene: scene index out of range')
	}
	for label, handle in supplied_meshes {
		store := world.get_resource[asset.Assets[mesh.Mesh]]() or {
			return error('gltf_scene: register Assets[mesh.Mesh] first')
		}
		if !store.contains(handle.id) {
			return error('gltf_scene: labelled mesh ${label} is not loaded')
		}
	}
	mesh_resource := world.get_resource[asset.Assets[mesh.Mesh]]() or {
		return error('gltf_scene: register Assets[mesh.Mesh] first')
	}
	material_resource := world.get_resource[asset.Assets[pbr.StandardMaterial]]() or {
		return error('gltf_scene: register Assets[StandardMaterial] first')
	}
	mut meshes := asset.Assets[mesh.Mesh]{ store: mesh_resource.store }
	mut materials := asset.Assets[pbr.StandardMaterial]{ store: material_resource.store }
	if handle := supplied_default {
		if !materials.contains(handle.id) {
			return error('gltf_scene: labelled default material is not loaded')
		}
	}
	prepared := prepare_nodes(g, scene_index, options)!
	mut used_meshes := map[string]mesh.Mesh{}
	mut used_materials := map[int]bool{}
	mut needs_default := false
	for entry in prepared {
		node := g.nodes[entry.index]
		if node.mesh == -1 {
			continue
		}
		if node.mesh < 0 || node.mesh >= g.meshes.len {
			return error('gltf_scene: node mesh index out of range')
		}
		source := g.meshes[node.mesh]
		for index, primitive in source.primitives {
			if primitive.material == -1 {
				needs_default = true
			} else {
				if primitive.material < 0 || primitive.material >= g.materials.len
					|| primitive.material >= converted.materials.len {
					return error('gltf_scene: primitive material index out of range')
				}
				handle := converted.materials[primitive.material]
				if !materials.contains(handle.id) {
					return error('gltf_scene: converted material is not loaded in World')
				}
				used_materials[primitive.material] = true
			}
			label := 'Mesh${node.mesh}/Primitive${index}'
			if label !in used_meshes {
				// Both explicit spawn_scene and labelled WorldAsset loading use
				// the same render preparation. The pure glTF reader stays raw.
				// Supplied labels were already prepared by the asset loader.
				used_meshes[label] = if label in supplied_meshes {
					primitive.mesh
				} else {
					raw_material := if primitive.material == -1 {
						gltf.GltfMaterial{}
					} else {
						g.materials[primitive.material]
					}
					prepare_render_mesh(&primitive.mesh, raw_material)!
				}
			}
		}
	}
	mut material_owners := []asset.StrongHandle[pbr.StandardMaterial]{}
	for index in used_materials.keys().sorted() {
		material_owners << materials.retain(converted.materials[index])!
	}
	mut default_material := ?asset.Handle[pbr.StandardMaterial](none)
	if needs_default {
		// The glTF implicit material defaults to metallic=roughness=1.
		handle := supplied_default or {
			materials.add(pbr.StandardMaterial{ metallic: 1, perceptual_roughness: 1 })
		}
		default_material = handle
		material_owners << materials.retain(handle)!
	}
	mut mesh_handles := map[string]asset.Handle[mesh.Mesh]{}
	mut mesh_owners := []asset.StrongHandle[mesh.Mesh]{}
	for label in used_meshes.keys().sorted() {
		handle := supplied_meshes[label] or { meshes.add(used_meshes[label]) }
		mesh_handles[label] = handle
		mesh_owners << meshes.retain(handle)!
	}
	root := world.spawn(SceneRoot{scene_index, g.scenes[scene_index].name})
	world.insert(root, if options.convert_coordinates.rotate_scene_entity {
		transform.from_rotation(gltf_conversion_rotation)
	} else {
		transform.identity
	})!
	world.insert(root, camera.Visibility.inherited)!
	mut nodes := map[int]ecs.Entity{}
	mut primitives := []PrimitiveEntity{}
	for entry in prepared {
		mut node := g.nodes[entry.index]
		if extras := node.extras {
			node.extras = gltf.GltfExtras.new(extras).value
		}
		entity := world.spawn(NodeBundle{ local: entry.local, source: NodeSource{entry.index, node} })
		world.insert(entity, ecs.Name.new(node_name(g, entry.index)))!
		if extras := node.extras {
			world.insert(entity, gltf.GltfExtras.new(extras))!
		}
		nodes[entry.index] = entity
		parent := if entry.parent == -1 { root } else { nodes[entry.parent] }
		world.insert(entity, ecs.ChildOf{parent})!
		if projection := entry.projection {
			world.insert(entity, camera.Camera3d{})!
			world.insert(entity, camera.Camera{ is_active: options.cameras_active })!
			world.insert(entity, projection)!
		}
		if point := entry.point {
			world.insert(entity, point)!
		}
		if spot := entry.spot {
			world.insert(entity, spot)!
		}
		if directional := entry.directional {
			world.insert(entity, directional)!
		}
		if node.mesh == -1 {
			continue
		}
		for index, primitive in g.meshes[node.mesh].primitives {
			material := if primitive.material == -1 {
				default_material or { panic('validated default material') }
			} else {
				converted.materials[primitive.material]
			}
			bundle := PrimitiveBundle{
				mesh:     mesh.Mesh3d{mesh_handles['Mesh${node.mesh}/Primitive${index}']}
				material: pbr.MeshMaterial3d[pbr.StandardMaterial]{material}
			}
			// A single primitive uses the node itself; multiple primitives get
			// identity children so the node's local transform is applied once.
			// Converted meshes always get a child (Bevy's mesh entities) that
			// turns them back into the node's frame.
			primitive_entity := if options.convert_coordinates.rotate_meshes {
				child := world.spawn(bundle)
				world.insert(child, transform.from_rotation(gltf_conversion_rotation))!
				world.insert(child, ecs.ChildOf{entity})!
				child
			} else if g.meshes[node.mesh].primitives.len == 1 {
				world.insert(entity, bundle)!
				entity
			} else {
				child := world.spawn(bundle)
				world.insert(child, ecs.ChildOf{entity})!
				child
			}
			primitives << PrimitiveEntity{entry.index, node.mesh, index, primitive_entity}
		}
	}
	add_rig(g, prepared, nodes, primitives, rig, mut world)!
	return SceneInstance{
		root:             root
		nodes:            nodes
		primitives:       primitives
		meshes:           mesh_handles
		default_material: default_material
		mesh_owners:      mesh_owners
		material_owners:  material_owners
	}
}

fn prepare_nodes(g &gltf.Gltf, scene_index int, options SpawnOptions) ![]PreparedNode {
	mut pending := []PreparedNode{}
	for index in g.scenes[scene_index].nodes {
		pending << PreparedNode{ index: index }
	}
	mut prepared := []PreparedNode{}
	mut seen := map[int]bool{}
	mut cursor := 0
	for cursor < pending.len {
		entry := pending[cursor]
		cursor++
		if entry.index < 0 || entry.index >= g.nodes.len || entry.index in seen {
			return error('gltf_scene: invalid, repeated or cyclic node reference')
		}
		seen[entry.index] = true
		node := g.nodes[entry.index]
		if node.skin < -1 || node.skin >= g.skins.len {
			return error('gltf_scene: node skin index out of range')
		}
		if node.mesh != -1 && (node.mesh < 0 || node.mesh >= g.meshes.len) {
			return error('gltf_scene: node mesh index out of range')
		}
		for weight in node.weights {
			if !finite(weight) {
				return error('gltf_scene: morph weights must be finite')
			}
		}
		mut output := PreparedNode{ ...entry, local: node_transform(node)! }
		if node.camera != -1 {
			if node.camera < 0 || node.camera >= g.cameras.len {
				return error('gltf_scene: camera index out of range')
			}
			output.projection = camera_projection(g.cameras[node.camera], options.infinite_camera_culling_far)!
		}
		if node.light != -1 {
			if node.light < 0 || node.light >= g.lights.len {
				return error('gltf_scene: light index out of range')
			}
			prepare_light(g.lights[node.light], options, mut output)!
		}
		prepared << output
		for child in node.children {
			pending << PreparedNode{ index: child, parent: entry.index }
		}
	}
	return prepared
}

fn node_transform(node gltf.GltfNode) !transform.Transform {
	if node.matrix.len != 0 {
		if node.matrix.len != 16 {
			return error('gltf_scene: matrix must have 16 components')
		}
		mut values := [16]f32{}
		for i, value in node.matrix {
			if !finite(value) {
				return error('gltf_scene: matrix must be finite')
			}
			values[i] = value
		}
		if values[3] != 0 || values[7] != 0 || values[11] != 0 || values[15] != 1 {
			return error('gltf_scene: matrix must be affine')
		}
		matrix := math.mat4_from_cols_array(values)
		if matrix.determinant() == 0 {
			return error('gltf_scene: singular matrix cannot be decomposed')
		}
		local := transform.from_matrix(matrix)
		if !local.is_finite() {
			return error('gltf_scene: nonfinite decomposed transform')
		}
		reconstructed := local.to_matrix().to_cols_array()
		for i, value in values {
			if stdmath.abs(value - reconstructed[i]) > 0.0001 * stdmath.max(f32(1), stdmath.abs(value)) {
				return error('gltf_scene: matrix shear cannot be represented by Transform')
			}
		}
		return local
	}
	if node.translation.len != 3 || node.rotation.len != 4 || node.scale.len != 3 {
		return error('gltf_scene: invalid TRS dimensions')
	}
	local := transform.Transform{
		translation: math.Vec3{node.translation[0], node.translation[1], node.translation[2]}
		rotation:    math.Quat{node.rotation[0], node.rotation[1], node.rotation[2], node.rotation[3]}
		scale:       math.Vec3{node.scale[0], node.scale[1], node.scale[2]}
	}
	if !local.is_finite() || stdmath.abs(local.rotation.length_squared() - 1) > 0.0001 {
		return error('gltf_scene: invalid TRS values')
	}
	return local
}

fn prepare_light(source gltf.GltfLight, options SpawnOptions, mut node PreparedNode) ! {
	if source.color.len != 3 || !finite(source.intensity) || source.intensity < 0 {
		return error('gltf_scene: invalid light factors')
	}
	for value in source.color {
		if !finite(value) || value < 0 || value > 1 {
			return error('gltf_scene: invalid linear light color')
		}
	}
	tint := color.linear_rgb(source.color[0], source.color[1], source.color[2])
	if source.type == 'directional' {
		node.directional = light.DirectionalLight{ color: tint, illuminance: source.intensity }
		return
	}
	range := source.range or {
		options.unbounded_light_range or {
			return error('gltf_scene: unbounded punctual light requires explicit fallback range')
		}
	}
	flux := f32(f64(source.intensity) * 4 * stdmath.pi)
	if !finite(range) || range <= 0 || !finite(flux) {
		return error('gltf_scene: invalid light range or intensity overflow')
	}
	match source.type {
		'point' { node.point = light.PointLight{ color: tint, intensity: flux, range: range } }
		'spot' {
			spot := light.SpotLight{
				color:       tint
				intensity:   flux
				range:       range
				inner_angle: source.inner_cone_angle
				outer_angle: source.outer_cone_angle
			}
			spot.cone()!
			node.spot = spot
		}
		else { return error('gltf_scene: unsupported light type') }
	}
}

// add_rig adds what Bevy's glTF loader adds for animation and skinning:
// an `AnimationPlayer` on each animation root, `AnimationTargetId` and
// `AnimatedBy` on the nodes below it, `SkinnedMesh` on skinned meshes'
// entities, `MorphWeights` on morphed nodes (node weights, else the mesh's,
// padded with zeros) and `MeshMorphWeights` referring to them on their
// primitives.
fn add_rig(g &gltf.Gltf, prepared []PreparedNode, nodes map[int]ecs.Entity, primitives []PrimitiveEntity, rig SceneRig, mut world ecs.World) ! {
	paths := animation_paths(g)
	for entry in prepared {
		root := (paths[entry.index] or { continue }).root
		if root !in rig.roots {
			continue
		}
		entity := nodes[entry.index]
		player := nodes[root] or { continue }
		if entry.index == root {
			world.insert(entity, animation.AnimationPlayer{})!
		}
		world.insert(entity, animation.target_id_from_names(paths[entry.index].names))!
		world.insert(entity, animation.AnimatedBy{player})!
	}
	mut skins := rig.skins.clone()
	if skins.len == 0 && g.skins.len > 0 {
		r := world.get_resource[asset.Assets[mesh.SkinnedMeshInverseBindposes]]() or {
			return error('gltf_scene: register Assets[mesh.SkinnedMeshInverseBindposes] first (mesh.MeshPlugin)')
		}
		mut store := unsafe { &asset.Assets[mesh.SkinnedMeshInverseBindposes](r) }
		for skin in g.skins {
			skins << store.add(mesh.SkinnedMeshInverseBindposes{inverse_bindposes(skin)})
		}
	}
	for p in primitives {
		node := g.nodes[p.node_index]
		if node.skin != -1 && node.skin < skins.len {
			mut joints := []ecs.Entity{}
			for j in g.skins[node.skin].joints {
				joints << nodes[j] or {
					return error('gltf_scene: skin joint ${j} is not in the spawned scene')
				}
			}
			world.insert(p.entity, mesh.SkinnedMesh{skins[node.skin], joints})!
		}
	}
	for entry in prepared {
		node := g.nodes[entry.index]
		if node.mesh == -1 {
			continue
		}
		m := g.meshes[node.mesh]
		mut count := 0
		for prim in m.primitives {
			if prim.targets.len > count {
				count = prim.targets.len
			}
		}
		if count == 0 && m.weights.len == 0 {
			continue
		}
		mut weights := if node.weights.len > 0 { node.weights.clone() } else { m.weights.clone() }
		for weights.len < count {
			weights << f32(0)
		}
		entity := nodes[entry.index]
		world.insert(entity, mesh.MorphWeights.new(weights, none)!)!
		for p in primitives {
			if p.node_index == entry.index && m.primitives[p.primitive_index].targets.len > 0 {
				world.insert(p.entity, mesh.MeshMorphWeights{
					reference: entity
				})!
			}
		}
	}
}
