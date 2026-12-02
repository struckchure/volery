# Materials glTF fixture

An original Volery fixture (2026-12-01), dedicated to the public domain
under CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/), like
`../triangle.gltf`. `generate.py` wrote every file here (Python 3 standard
library only: `python3 -I generate.py assets/fixtures/materials`).

Three unit quads facing +Z under a `Root` node, at x = -1.2, 0 and 1.2,
with positions, normals and UVs but **no tangents**, and a
`KHR_lights_punctual` directional light rotated 45° about +Y (it shines
towards -x, -z):

| Material | What it exercises |
|---|---|
| `NormalMapped` | `normal.png`: the left half tilted towards +X, the right towards -X in tangent space, so the loader must generate tangents (MikkTSpace) and the left half faces the sun |
| `TexturedMetalRough` | `checker.png` base colour (red and white 4-texel cells) and `metallic_roughness.png` (roughness 0.5, metallic 0) |
| `EmissiveBlend` | `alphaMode: BLEND`, base alpha 0.5, emissive (1, 0.5, 0) |

Textures use nearest filtering. `examples/gltf/gltf_materials.v` loads and
checks it.

| File | SHA-256 |
|---|---|
| `Materials.gltf` | `2116301c17ac6bc8160184a15827e3f745d27b1b18c774635058cf4d6f88a85b` |
| `Materials.bin` | `b2ee6666610f5436e88899d2a204e7fa386792dccd05c1bf3c416cf65362ccc5` |
| `normal.png` | `c7667536c64c0fa3fb64d28386284e1618b7bb629962b12b2aa86457921b7bd6` |
| `checker.png` | `b7191fc17cb617969998c5913e0e075fc1aa66355057a14d988d688d7e089a3e` |
| `metallic_roughness.png` | `e06b63e32d390c295e8f61bf259a987a97d742a8306b582fb7d376dec6c82ab9` |
