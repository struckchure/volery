# Deterministic glTF fixtures

`triangle.gltf` is an original Volery fixture, authored for Phase 7 T10; it is
not downloaded from the Khronos sample repository. The JSON and embedded
72-byte little-endian float buffer are dedicated to the public domain under
CC0 1.0: https://creativecommons.org/publicdomain/zero/1.0/

Geometry is one counter-clockwise triangle at `(-1,-1,0)`, `(1,-1,0)`,
`(0,1,0)` with +Z normals and an authored node translation `(0.125,0,0)`.
The six VEC3s are positions followed by normals, encoded as a data URI, with no
textures, network requests, external buffers, extensions or generated tangents.
The material is a lit orange dielectric, linear base colour `(0.8,0.15,0.05)`,
metallic 0, perceptual roughness 1.

The separate [Khronos subset](khronos/README.md) contains upstream Triangle
and SimpleTexture samples, with exact source revision, license and SHA-256
hashes. All payloads and dependencies are local.

The renderer-neutral integration preserves these fixtures for reader,
conversion and future rendering regressions. It does not port the old rendering
callbacks, furnace renderer or example acceptance commands. Preserving fixture
bytes is not evidence of current-main native rendering acceptance.
