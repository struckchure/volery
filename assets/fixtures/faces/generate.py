# Generates assets/fixtures/faces/: an original CC0 glTF fixture for the
# coordinate conversion (Bevy's testbed/3d GltfCoordinateConversion scene
# loads models/Faces/faces.glb, which this repository does not have).
# Python 3 standard library only: python3 -I generate.py assets/fixtures/faces
import json, struct, sys, os, base64
out = sys.argv[1]

def box(cx, cy, cz, hx, hy, hz):
    # 24 vertices (4 per face, outward normals) and 36 indices.
    pos, nrm, idx = [], [], []
    for axis in range(3):
        for sign in (-1, 1):
            n = [0, 0, 0]
            n[axis] = sign
            u = (axis + 1) % 3
            v = (axis + 2) % 3
            base = len(pos)
            for du, dv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                p = [0, 0, 0]
                p[axis] = sign
                p[u] = du
                p[v] = dv
                pos.append((cx + p[0] * hx, cy + p[1] * hy, cz + p[2] * hz))
                nrm.append(tuple(n))
            # Counter-clockwise seen from outside.
            if sign > 0:
                idx += [base, base + 1, base + 2, base, base + 2, base + 3]
            else:
                idx += [base, base + 2, base + 1, base, base + 3, base + 2]
    return pos, nrm, idx

buf = b''
views, accessors = [], []

def add(data, target=None):
    global buf
    while len(buf) % 4:
        buf += b'\0'
    views.append({'buffer': 0, 'byteOffset': len(buf), 'byteLength': len(data)})
    buf += data
    return len(views) - 1

def primitive(b, material):
    pos, nrm, idx = b
    pv = add(b''.join(struct.pack('<3f', *p) for p in pos))
    accessors.append({'bufferView': pv, 'componentType': 5126, 'count': len(pos), 'type': 'VEC3',
                      'min': [min(p[i] for p in pos) for i in range(3)],
                      'max': [max(p[i] for p in pos) for i in range(3)]})
    nv = add(b''.join(struct.pack('<3f', *n) for n in nrm))
    accessors.append({'bufferView': nv, 'componentType': 5126, 'count': len(nrm), 'type': 'VEC3'})
    iv = add(b''.join(struct.pack('<H', i) for i in idx))
    accessors.append({'bufferView': iv, 'componentType': 5123, 'count': len(idx), 'type': 'SCALAR'})
    n = len(accessors)
    return {'attributes': {'POSITION': n - 3, 'NORMAL': n - 2}, 'indices': n - 1, 'material': material}

meshes = [
    {'name': 'Body', 'primitives': [primitive(box(0, 0, 0, 0.5, 0.5, 0.5), 0)]},
    # The nose has two primitives (upper and lower half).
    {'name': 'Nose', 'primitives': [primitive(box(0, 0.125, 0, 0.25, 0.125, 0.25), 1),
                                    primitive(box(0, -0.125, 0, 0.25, 0.125, 0.25), 1)]},
    {'name': 'Fin', 'primitives': [primitive(box(0, 0, 0, 0.15, 0.15, 0.15), 2)]},
]
doc = {
    'asset': {'version': '2.0', 'generator': 'Volery fixture (CC0)'},
    'extensionsUsed': ['KHR_materials_unlit'],
    'scene': 0,
    'scenes': [{'name': 'Faces', 'nodes': [0]}],
    'nodes': [
        {'name': 'Body', 'mesh': 0, 'children': [1, 2]},
        # glTF's forward is +Z: the nose points forward, the fin to +X.
        {'name': 'Nose', 'mesh': 1, 'translation': [0, 0, 0.75]},
        {'name': 'Fin', 'mesh': 2, 'translation': [0.65, 0, 0]},
    ],
    'meshes': meshes,
    'materials': [
        {'name': 'White', 'pbrMetallicRoughness': {'baseColorFactor': [1, 1, 1, 1], 'metallicFactor': 0, 'roughnessFactor': 1}},
        {'name': 'Magenta', 'pbrMetallicRoughness': {'baseColorFactor': [1, 0, 1, 1]}, 'extensions': {'KHR_materials_unlit': {}}},
        {'name': 'Yellow', 'pbrMetallicRoughness': {'baseColorFactor': [1, 1, 0, 1]}, 'extensions': {'KHR_materials_unlit': {}}},
    ],
    'buffers': [{'uri': 'data:application/octet-stream;base64,' + base64.b64encode(buf).decode(), 'byteLength': len(buf)}],
    'bufferViews': views,
    'accessors': accessors,
}
open(os.path.join(out, 'faces.gltf'), 'w').write(json.dumps(doc, indent=1) + '\n')
