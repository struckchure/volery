# Pure-V glTF 2.0 reader

`gltf.parse(bytes, resources)` reads JSON or GLB without IO. `resources` maps
external URI strings, exactly as written in the document, to bytes.
`gltf.load(path)` reads a local file and its relative buffers/images.

```v
import volery.pkg.gltf

model := gltf.load('assets/model.gltf')!
primitive := model.meshes[0].primitives[0]
// primitive.mesh is an existing volery.pkg.mesh.Mesh, not a rendering proxy.
```

## Supported

- glTF 2.0 JSON through `x.json2`; GLB v2 JSON/BIN chunks, alignment/padding,
  length checks, and skipping unknown chunk types.
- Embedded BIN buffers, external resources, base64 and percent-encoded data
  URIs. Local and AssetServer reads percent-decode relative paths and reject
  absolute paths, schemes, query/fragment identifiers and `..` traversal.
  This is a path policy, not an OS sandbox against symlinks.
- All six core accessor component types: signed/unsigned byte and short,
  unsigned int, float. Dense, interleaved/strided, normalized integer, implicit
  zero and sparse accessors; scalar/vector/matrix layouts including padded
  matrix columns. Sparse indices must be strictly increasing. Bounds, finite
  numbers, ranges and alignment are checked.
- A document-wide limit of 16,777,216 decoded accessor scalar values (128 MiB
  of dense `f64` columns before mesh/image copies); accessors are decoded once.
  This is a conservative allocation limit, not a general untrusted-file
  sandbox. Image decoder limits are those of `volery.pkg.image`.
- Real `mesh.Mesh` primitives: positions, normals, tangents, UV0/UV1, colour0
  (RGB expands to RGBA), joint indices0 and weights0. Standard higher sets and
  custom `_` attributes remain decoded columns in `attributes`. All core
  primitive modes; line loops and triangle fans become indexed lists.
  Positions are required and must be float VEC3 with min/max bounds.
- Morph target columns and mesh/node weights are retained, not applied.
  Primitives without targets are zero deltas alongside morphed primitives;
  mesh/node weight arity is validated against the first nonempty target set.
- Renderer-neutral `GltfMaterial`: metallic-roughness factors and texture
  channels, normal scale, occlusion strength, emissive, OPAQUE/MASK/BLEND,
  alpha cutoff, double-sided, unlit and emissive strength.
- Images from external/data URIs or bufferViews, decoded PNG/JPEG through
  `volery.pkg.image`'s existing pure-V decoder path. Images retain encoded bytes
  and linear RGBA8 pixels. `texture_image(index, is_srgb)` supplies the texture
  sampler and chooses the slot's colour-space interpretation; the same source
  image can serve both colour and data slots. Missing MIME types are inferred
  from percent-decoded filenames or PNG/JPEG signatures. No mipmaps are generated.
- Typed textures/samplers (all core wrapping and min/mag filter constants),
  nodes (matrix or TRS, children and asset references), scenes/default scene,
  perspective/orthographic cameras and punctual lights.
- Typed skins with joint/skeleton references and optional inverse-bind
  matrices. Typed animation samplers/channels with decoded samples, STEP,
  LINEAR and CUBICSPLINE layouts and TRS/weight target validation. Timestamp
  inputs require min/max bounds and strictly increasing nonnegative values.
  Rotation and weight outputs accept float or normalized byte/short components;
  translation/scale require float. Rotation value keys (not cubic tangents)
  must be unit quaternions within component-precision tolerance. This reader
  does not evaluate animation or perform skinning.
- `extras` is optional `json2.Any`, preserving the distinction between missing
  and explicit JSON null, on root/assets/scene metadata. Unknown material and
  node extension objects are retained.

Implemented extensions: `KHR_texture_transform`,
`KHR_materials_emissive_strength`, `KHR_materials_unlit`,
`KHR_lights_punctual`, `KHR_materials_anisotropy`, `KHR_materials_clearcoat`,
`KHR_materials_specular`, `KHR_materials_ior`. Material extension factors,
texture info (including transforms), clearcoat normal scale and IOR are typed
and validated. Texture transforms and light/camera values remain typed
data in glTF units; the loader does not apply rendering conversions.

## AssetServer

Add `asset.AssetPlugin` before `gltf.GltfPlugin`. Load the parent path as
`Gltf` first; the existing server does not start a parent load for a label-only
request. After the root is loaded, labels are:

| Label | Type |
| --- | --- |
| `#Mesh0` | `GltfMesh` |
| `#Mesh0/Primitive0` | `mesh.Mesh` |
| `#Material0` | `GltfMaterial` |
| `#Image0` | `image.Image`, raw source pixels, linear |
| `#Texture0` | `image.Image`, texture sampler, linear |
| `#Scene0` | `GltfScene`, **not** an ECS world |

The root retains all typed texture metadata. Textures without a core image
source have no image label. External reads use `LoadContext` and preserve the
current source, including `embedded://`.

## Explicit limits and follow-up integration

This is a validated reader for the features above, not a replacement for the
Khronos conformance validator. It preserves glTF coordinates, column-major
matrices, winding, units and UVs. It does not generate missing normals/tangents,
normalize weights, upload GPU data or render anything.

Unknown **required** extensions fail with an error; optional extensions use
their core fallback where available. Draco, meshopt, quantization, KTX2/Basis,
WebP, alternate material models, and further `KHR_materials_*` conversions are
not implemented by the core reader.

### Extension handlers

`parse_with_handlers(bytes, resources, handlers)` and
`GltfPlugin{handlers: handlers}` accept `[]gltf.ExtensionHandler`.
Each handler exposes `name() string` and
`process(document map[string]json2.Any, mut output Gltf) !`. The raw document
provides payloads on **all** object types, including root, material, texture,
node and primitive; the mutable output provides the decoded typed assets.
Handlers run once in registration order after core validation/deformation
decoding, before AssetServer label publication. Failure aborts publication.
Duplicate/empty names and overriding a built-in name are errors.

Registering a name explicitly accepts that required extension: the handler is
responsible for validation and semantics. This is a **post-parse** hook, not a
buffer/image decompressor or pre-validation rewrite hook. It cannot rescue a
document that core parsing rejects (e.g. Draco-only geometry or KTX2 images).
Optional extensions without a handler still retain the reader's core fallback.
Material, texture-info and texture-source extension objects are retained so
downstream conversion can reject semantics it cannot implement.

The renderer-neutral PBR conversion entry point is
`pbr.insert_gltf_materials(&model, mut materials, mut images, handlers)`.
See `pbr/README.md` for its strict conversion/ownership contract. It is an
explicit operation, not an automatic side effect of `GltfPlugin`.

The built-in converter also handles:

- `KHR_materials_anisotropy`: strength, rotation in radians, and linear RGB
  direction/strength texture in `anisotropy_texture`.
- `KHR_materials_clearcoat`: coat and perceptual roughness factors, linear R
  coat texture, linear G roughness texture, linear normal texture and its scale.
  The extension's default roughness is 0 (not StandardMaterial's ordinary 0.5).
- `KHR_materials_specular`: scalar strength, linear RGB tint factor, linear A
  strength texture and sRGB RGB color texture. Khronos alpha encoding is tagged
  explicitly; it does not reuse the legacy Bevy reflectance-alpha formula.
- `KHR_materials_ior`: dielectric F0 baseline from `((ior-1)/(ior+1))^2`.
  The material's reflectance and tint use square-root factors because the
  engine computes F0 as `0.16 * (reflectance * tint)^2`.

Every extension texture uses the same sampler, per-slot UV transform,
color-space deduplication and image dependency rules as the core channels.
There is no Khronos parallax material extension: volume thickness is **not**
converted into a height/depth map. Unsupported extensions still fail strict
conversion rather than silently dropping their semantics.
These are data/conversion contracts only. GPU texture bindings and shader
encoding support belong to the separate canonical material-renderer adapter,
not this reader or its conversion API.

`GltfPlugin` deliberately keeps `#SceneN` as typed `GltfScene` metadata.
For actual engine scenes, use the alternative `gltf_scene.GltfScenePlugin`:
its parent is `GltfSceneAsset`, and `#SceneN` is a real
`world_serialization.WorldAsset` instantiated through `WorldAssetRoot`.
See `gltf_scene/README.md` for the mutually-exclusive plugin and label contract,
handle ownership, cameras, lights and static-scene limits.
No `pbr`, `light`, `render`, `camera` or `ecs` dependency is added by this module.

## Tests

`testdata/triangle.gltf` is a tiny deterministic in-repo triangle with embedded
buffer data. Tests construct tiny GLB containers, sparse/strided/padded columns
and a PNG in V; no sample-model downloads or rendering backend are needed.
AssetServer tests exercise embedded-source sibling resource resolution and
labelled mesh/scene assets.

```sh
v -W test gltf
v fmt -verify gltf/*.v
v vet -W gltf/*.v
```
