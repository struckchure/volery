# Faces glTF fixture

An original Volery fixture (2026-12-05), dedicated to the public domain
under CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/), like
`../triangle.gltf`. `generate.py` wrote `faces.gltf` (Python 3 standard
library only: `python3 -I generate.py assets/fixtures/faces`). It stands
in for Bevy's `models/Faces/faces.glb` in `examples/testbed/3d.v`'s
GltfCoordinateConversion scene.

A white unit cube `Body` with two children in glTF's frame (+Y up, +Z
forward): `Nose`, an unlit magenta box on +Z made of two primitives (upper
and lower half), and `Fin`, an unlit yellow box on +X. Converted to
Volery's frame (-Z forward), the nose points to -Z and the fin to -X.

`faces.gltf.meta` loads it with Bevy's coordinate conversion
(`GltfLoaderSettings.convert_coordinates`: `rotate_scene_entity` and
`rotate_meshes`), as the testbed does with `load_builder().with_settings`.

| File | SHA-256 |
|---|---|
| `faces.gltf` | `621cbb4dca66126f932d1de815d30b0d988a0d63f131842560b4dca16e0f992e` |
