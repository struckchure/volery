# Static glTF scenes and WorldAsset loading

## AssetServer integration

Install `asset.AssetPlugin`, then `gltf_scene.GltfScenePlugin`. This integration
plugin is an **alternative** to `gltf.GltfPlugin`, not an additional plugin;
registering both fails explicitly. The AssetServer identifies roots by path,
so never request the same parent path as both `Gltf` and `GltfSceneAsset`.
The pure reader and its existing renderer-neutral labels remain unchanged.

```v
application.add_plugins(asset.AssetPlugin{})
application.add_plugins(gltf_scene.GltfScenePlugin{})
server := application.world().resource[asset.AssetServer]()
model := server.load[gltf_scene.GltfSceneAsset]('model.gltf')
// Retain model, or insert it into an ECS handle-bearing component while loading.
// After the parent has loaded:
scene := server.get_handle[world_serialization.WorldAsset]('model.gltf#Scene0') or {
    panic('scene label is not loaded')
}
mut world := application.world_mut()
root := world.spawn(world_serialization.WorldAssetRoot{scene})
```

`WorldSerializationPlugin` is installed automatically if absent. Its scene
schedule instantiates loaded `WorldAssetRoot`s and triggers `WorldInstanceReady`.
Multiple roots share the labelled meshes and materials. Changing the handle,
replacing the asset contents at the same id, removing the component, or
despawning the root cleans up the instance hierarchy. `WorldInstance.entities`
identifies the top-level imported synthetic scene root.
Reloads swap only after replacement instantiation succeeds; failures and pending
replacements preserve the old instance and report through `WorldAssetDiagnostics`.
`TransformPlugin` and render plugins remain application choices.

| Label | Type |
| --- | --- |
| `#SceneN` | `world_serialization.WorldAsset` |
| `#SceneDataN` | renderer-neutral `gltf.GltfScene` metadata |
| `#MeshN` | `gltf.GltfMesh` metadata |
| `#MeshN/PrimitiveN` | `mesh.Mesh` |
| `#MaterialN` | renderer-neutral `gltf.GltfMaterial` |
| `#PbrMaterialN` | `pbr.StandardMaterial` |
| `#PbrDefaultMaterial` | implicit glTF material |
| `#ImageN` | linear source pixels |
| `#TextureN/Linear`, `#TextureN/sRGB` | converted texture-use pixels + sampler |

Texture-use labels exist only when referenced by converted materials.
Mesh primitive labels contain render-prepared copies: triangle strips become
triangle lists with preserved winding; missing triangle normals are generated
flat after duplicating indexed vertices, preserving every existing attribute.
Normal-map, coat-normal and anisotropy inputs generate missing MikkTSpace
tangents. UV1 is supported without replacing the original UV0/UV1 data, including
Mikk vertex splits. A single generated TANGENT cannot represent conflicting
normal/coat/anisotropy UV bases; such inputs fail explicitly. Missing required UV
data also fails rather than forcing the material unlit.
The parent source and raw `#MeshN` metadata remain unchanged. Points and lines
retain their real topology/data; this loader does not fabricate lit triangle
normals or claim renderer pipeline support for them.
Root and scene assets retain their dependencies through automatic D11 tracking;
the opaque blueprint's explicit dependency list retains only meshes and
materials reachable from that scene (not unrelated scenes in the same file),
and materials retain images. Spawning preserves these exact handles, rather
than inserting new mesh copies. Entities retain their handles independently.
Release explicit parent leases once roots establish ownership.
The parent retains all published metadata labels while it is owned.

Loader options and extension handlers use `GltfScenePlugin{options: ...,
handlers: ..., material_handlers: ...}`. Camera/light and static-deformation
policies below apply equally to this path. Loading all scene labels means every
scene must satisfy the static conversion policy; runtime skinning and animation
remain Phase 10. Publication occurs only if the whole loader succeeds.
Integration material callbacks may alter factors, but cannot inject image handles
captured from another asset store: those ids are not portable into the loader's
publication context and can collide with temporary conversion ids. Standard
typed glTF texture inputs are published normally. The explicit
`pbr.insert_gltf_materials` API still supports callbacks using its caller-owned
image store.

## Explicit spawning

`gltf_scene.spawn_scene(&model, scene_index, &converted_materials, mut world,
SpawnOptions{})!` instantiates a selected, decoded `gltf.GltfScene` using existing
engine components. It is an explicit ECS operation, **not** a `WorldAsset` alias,
AssetServer scene loader, renderer, or callback-only scene description.

## Setup and ownership

Register `Assets[mesh.Mesh]` and `Assets[pbr.StandardMaterial]` with
`asset.init_asset` on the App first, along with `Assets[image.Image]` when
converting textured materials. Convert materials using
`pbr.insert_gltf_materials` into these same World resources before spawning.
No new asset registration or replacement stores are created by this module.

Spawning inserts each used source mesh primitive once into `Assets[mesh.Mesh]`
for this instance. Repeated nodes using that primitive share its handle. The
instance maps `MeshN/PrimitiveN` labels to actual inserted handles; these labels
are local to the result, not new AssetServer labels. Authored material indices
use the corresponding `GltfPbrAssets.materials` handle. A missing primitive
material creates one shared, implicit glTF default material: white, metallic 1,
roughness 1, opaque and back-face culled.

The result holds explicit strong leases for every used mesh and material,
including the default. `release()` relinquishes those leases, not entities or
assets. Registered ECS handle-bearing components also retain their loaded
assets independently; registered material stores retain their image
dependencies. The conversion result can therefore release its own leases after
spawning. `despawn(mut world)!` recursively despawns the synthetic root and its
children and releases the instance's leases. Result copies share leases;
releasing/despawning repeatedly does not double-release them. Assets are not
explicitly removed: other consumers may still use them.

## Entity mapping and transforms

- `SceneInstance.root` is an identity-transform synthetic parent, with a
  `SceneRoot` component identifying the source scene.
- `nodes` maps only selected/reachable glTF node indices to entities.
  `NodeSource` preserves each node's name, extras and source metadata.
- Authored node extras also attach `gltf.GltfExtras`, with the JSON value in
  `value`, through both explicit spawning and `WorldAsset` blueprints. Missing
  extras attach no component; explicit JSON null attaches a present component.
  Nested JSON maps/arrays are copied independently for the component and
  `NodeSource.extras`, isolating edits from source metadata and other instances.
- Every node gets a local `transform.Transform`, required
  `GlobalTransform`, and inherited visibility. Hierarchy uses real `ChildOf`
  relationships. Install the existing `TransformPlugin` to propagate world
  transforms during App updates.
- A one-primitive mesh attaches `Mesh3d` and
  `MeshMaterial3d[StandardMaterial]` directly to its node.
  Multiple primitives get identity-transform child entities. `primitives`
  maps source node/mesh/primitive indices to the actual drawable entities.
- Coordinate conversion (Bevy's `GltfConvertCoordinates`): from
  `SpawnOptions.convert_coordinates` (the plugin default) or a load's
  `GltfLoaderSettings.convert_coordinates` in its `.meta` file (applied
  when either flag is set). `rotate_scene_entity` turns the `SceneRoot`
  half about Y; `rotate_meshes` negates x and z of the prepared meshes
  (positions, normals, tangents, morph targets) and right-multiplies the
  inverse bind poses by the same flip, and every primitive then gets its own
  child entity turned back half about Y, as Bevy's mesh entities.
- TRS and column-major affine matrices use existing transform decomposition.
  Nonfinite values, invalid quaternion norms, singular matrices and matrices
  whose shear cannot round-trip through `Transform` are rejected. Zero scale
  in explicit TRS is retained.

## Cameras

Camera nodes get `Camera3d`, `Camera` and `Projection`. Imported cameras default
to **inactive**: `SpawnOptions.cameras_active` explicitly opts into activating
all imported cameras. This avoids silently making every camera a competing
active view. Target/window selection remains application policy.

Perspective cameras use the real `camera.CameraProjection` interface through
`GltfPerspective`. This preserves vertical FOV, near, optional finite far,
and an authored fixed aspect ratio; omitted aspect ratios track viewport
updates. The projection is reverse-Z like the engine. Finite far planes remain
finite in the depth matrix, unlike the engine's ordinary infinite perspective.
Infinite cameras retain infinite depth projection, with an explicit finite CPU
culling policy (`infinite_camera_culling_far`, default 1000).

Orthographic cameras use existing `OrthographicProjection` with half extents
`xmag`/`ymag`, authored clipping planes and fixed scaling mode, so resizing does
not change their glTF magnification. This spawner supports positive magnitudes
whose doubled fixed dimensions remain finite; mirrored/overflowing extents
fail preflight.

## Punctual lights

`KHR_lights_punctual` node references create real light components on the node.
Their orientation is the engine/glTF local -Z convention, with no coordinate
flip. Colors are already linear and are not converted from sRGB.

- Directional intensity is copied in **lux**.
- Point and spot intensity in glTF is **candela**. The engine fields use
  isotropic-equivalent **lumens**, so conversion multiplies by $4\pi$ for
  **both** kinds. Spot flux is not integrated over its cone. Cone half angles
  are copied in radians and validated through the existing `SpotLight.cone`.
- Authored ranges are copied. Omitted point/spot ranges mean unbounded in
  glTF, which finite engine clustering cannot represent. Such scenes fail
  unless `SpawnOptions.unbounded_light_range` supplies an explicit positive
  finite replacement distance. No default range silently truncates them.
- Shadows remain off; no shadow resources or light render systems are created.

## Validation and limits

The whole selected hierarchy, transform/camera/light conversion, mesh/material
indices and loaded material handles are checked **before** entity or asset
insertion. A late unsupported node does not leave a partial scene. This is
preflight validation, not a transaction against arbitrary reentrant user ECS
observers that mutate/despawn entities during insertion.

Animation and skinning (Phase 10) follow Bevy's glTF loader: each node gets a
`Name` (`GltfNode<i>` without one); top-level nodes whose hierarchy an animation
targets get an `AnimationPlayer`, and they and their descendants
`AnimationTargetId` (from the name path) and `AnimatedBy`; skinned meshes'
entities get `SkinnedMesh` (`#InverseBindMatricesN`); morphed nodes get
`MorphWeights` (node weights, else the mesh's, zero-padded) and their primitives
`MeshMorphWeights` referring to them. The loader publishes `#AnimationN`
`AnimationClip`s (`animation_clips`), also by name. Morph targets need authored
normals (generated normals would split vertices).
Node weights override mesh defaults, including explicit zero overrides.
Animation clips remain decoded metadata and are not played. Static mesh
preparation is CPU-only and belongs to the AssetServer scene loader; explicit
spawning preserves the supplied geometry. No skinning, animation scheduling,
morph evaluation, WorldAsset serialization, GPU upload or rendering is supplied.
Custom/optional extension semantics beyond the decoded core camera/light/mesh
fields are not interpreted by this module. A wider spot cone unsupported by
`light.SpotLight.cone` also fails preflight rather than being clamped.

Tests use parsed in-repo tiny glTF data, actual App asset resources, ECS
hierarchy/transform propagation, projection depth checks and dependency counts.
No sample-model downloads or graphics backend are required.

The legacy explicit API also has a standalone native-import regression (no
`WorldSerializationPlugin` and no WorldAsset/DynamicWorld stores):

```sh
v -W run gltf_scene/testdata/legacy_spawn.v
```

The defining `world_serialization` module anchors its two generic handle layouts
for the pinned V emitter; importing this legacy API still installs no scene
plugin or asset stores. This integration slice does not install GPU renderer
adapters or claim native rendering acceptance.
