# Generates assets/fixtures/materials/: an original CC0 glTF fixture with
# three materials (normal map without authored tangents, base-colour and
# metallic-roughness textures, emissive blend), a node hierarchy and a
# KHR_lights_punctual directional light.
import json, struct, zlib, sys, os, math
out = sys.argv[1]

def png(path, w, h, pixel):
    raw = b''.join(b'\x00' + bytes(sum((pixel(x, y) for x in range(w)), ())) for y in range(h))
    def chunk(t, d):
        c = struct.pack('>I', len(d)) + t + d
        return c + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    data = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) \
        + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')
    open(os.path.join(out, path), 'wb').write(data)

enc = lambda v: int(round((v + 1) / 2 * 255))
# Left half tilted towards +X, right half towards -X (tangent space).
png('normal.png', 16, 16, lambda x, y: (enc(0.6), enc(0.0), enc(0.8)) if x < 8 else (enc(-0.6), enc(0.0), enc(0.8)))
png('checker.png', 16, 16, lambda x, y: (230, 40, 40) if (x // 4 + y // 4) % 2 == 0 else (240, 240, 240))
# G = roughness 0.5, B = metallic 0.
png('metallic_roughness.png', 4, 4, lambda x, y: (0, 128, 0))

# One unit quad facing +Z: positions, normals, uv (v down), indices.
pos = [(-0.5, -0.5, 0), (0.5, -0.5, 0), (0.5, 0.5, 0), (-0.5, 0.5, 0)]
nrm = [(0, 0, 1)] * 4
uv = [(0, 1), (1, 1), (1, 0), (0, 0)]
idx = [0, 1, 2, 0, 2, 3]
buf = b''.join(struct.pack('<3f', *p) for p in pos) + b''.join(struct.pack('<3f', *n) for n in nrm) \
    + b''.join(struct.pack('<2f', *t) for t in uv) + b''.join(struct.pack('<H', i) for i in idx)
open(os.path.join(out, 'Materials.bin'), 'wb').write(buf)

half = math.sqrt(0.5)
doc = {
    'asset': {'version': '2.0', 'generator': 'Volery fixture (CC0)'},
    'extensionsUsed': ['KHR_lights_punctual'],
    'extensions': {'KHR_lights_punctual': {'lights': [{'type': 'directional', 'color': [1, 1, 1], 'intensity': 2}]}},
    'scene': 0,
    'scenes': [{'nodes': [0]}],
    'nodes': [
        {'name': 'Root', 'children': [1, 2, 3, 4], 'translation': [0, 0, 0]},
        {'name': 'NormalMappedQuad', 'mesh': 0, 'translation': [-1.2, 0, 0]},
        {'name': 'TexturedQuad', 'mesh': 1},
        {'name': 'EmissiveQuad', 'mesh': 2, 'translation': [1.2, 0, 0]},
        # Rotated +45° about Y: the light travels towards (-x, -z).
        {'name': 'Sun', 'rotation': [0, math.sin(math.pi / 8), 0, math.cos(math.pi / 8)],
         'extensions': {'KHR_lights_punctual': {'light': 0}}},
    ],
    'meshes': [{'name': f'Quad{i}', 'primitives': [{'attributes': {'POSITION': 0, 'NORMAL': 1, 'TEXCOORD_0': 2},
                                                   'indices': 3, 'material': i}]} for i in range(3)],
    'materials': [
        {'name': 'NormalMapped', 'normalTexture': {'index': 0, 'scale': 1},
         'pbrMetallicRoughness': {'baseColorFactor': [0.8, 0.8, 0.8, 1], 'metallicFactor': 0, 'roughnessFactor': 1}},
        {'name': 'TexturedMetalRough', 'pbrMetallicRoughness': {
            'baseColorTexture': {'index': 1}, 'metallicRoughnessTexture': {'index': 2},
            'metallicFactor': 1, 'roughnessFactor': 1}},
        {'name': 'EmissiveBlend', 'alphaMode': 'BLEND', 'emissiveFactor': [1, 0.5, 0],
         'pbrMetallicRoughness': {'baseColorFactor': [0, 0, 0, 0.5], 'metallicFactor': 0, 'roughnessFactor': 1}},
    ],
    'textures': [{'source': 0, 'sampler': 0}, {'source': 1, 'sampler': 0}, {'source': 2, 'sampler': 0}],
    'samplers': [{'magFilter': 9728, 'minFilter': 9728}],
    'images': [{'uri': 'normal.png'}, {'uri': 'checker.png'}, {'uri': 'metallic_roughness.png'}],
    'buffers': [{'uri': 'Materials.bin', 'byteLength': len(buf)}],
    'bufferViews': [
        {'buffer': 0, 'byteOffset': 0, 'byteLength': 48, 'target': 34962},
        {'buffer': 0, 'byteOffset': 48, 'byteLength': 48, 'target': 34962},
        {'buffer': 0, 'byteOffset': 96, 'byteLength': 32, 'target': 34962},
        {'buffer': 0, 'byteOffset': 128, 'byteLength': 12, 'target': 34963},
    ],
    'accessors': [
        {'bufferView': 0, 'componentType': 5126, 'count': 4, 'type': 'VEC3', 'min': [-0.5, -0.5, 0], 'max': [0.5, 0.5, 0]},
        {'bufferView': 1, 'componentType': 5126, 'count': 4, 'type': 'VEC3'},
        {'bufferView': 2, 'componentType': 5126, 'count': 4, 'type': 'VEC2'},
        {'bufferView': 3, 'componentType': 5123, 'count': 6, 'type': 'SCALAR'},
    ],
}
open(os.path.join(out, 'Materials.gltf'), 'w').write(json.dumps(doc, indent=2) + '\n')
