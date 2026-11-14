// Altered, pure-V triangle/default-angle port of Morten S. Mikkelsen's
// MikkTSpace (2011). See MIKKTSPACE.md for the original license and scope.
module mesh

import math as stdmath

type MikkVec = [3]f32

fn mk_equal(a MikkVec, b MikkVec) bool {
	// Fixed-array equality may compare storage; upstream veq uses scalar
	// equality, where positive and negative zero denote the same position.
	return a[0] == b[0] && a[1] == b[1] && a[2] == b[2]
}

fn mk_add(a MikkVec, b MikkVec) MikkVec {
	return [a[0] + b[0], a[1] + b[1], a[2] + b[2]]!
}

fn mk_sub(a MikkVec, b MikkVec) MikkVec {
	return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]!
}

fn mk_scale(a MikkVec, s f32) MikkVec {
	return [a[0] * s, a[1] * s, a[2] * s]!
}

fn mk_dot(a MikkVec, b MikkVec) f32 {
	return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}

fn mk_nonzero(x f32) bool {
	return stdmath.abs(x) > f32(1.1754943508222875e-38)
}

fn mk_unit(a MikkVec) MikkVec {
	if mk_nonzero(a[0]) || mk_nonzero(a[1]) || mk_nonzero(a[2]) {
		return mk_scale(a, 1 / f32(stdmath.sqrt(mk_dot(a, a))))
	}
	return a
}

fn mk_project(a MikkVec, n MikkVec) MikkVec {
	return mk_unit(mk_sub(a, mk_scale(n, mk_dot(n, a))))
}

struct MikkTriangle {
mut:
	corners    [3]int
	weld       [3]int
	neighbors  [3]int = [-1, -1, -1]!
	groups     [3]int = [-1, -1, -1]!
	s          MikkVec
	t          MikkVec
	orient     bool
	any        bool = true
	degenerate bool
}

struct MikkInput {
	positions [][3]f32
	normals   [][3]f32
	uvs       [][2]f32
	indices   []u32
}

fn (m &Mesh) mikk_input() !MikkInput {
	if m.primitive_topology != .triangle_list {
		return error('MikkTSpace: unsupported topology; expected triangle_list')
	}
	p := m.attribute(attribute_position) or {
		return error('MikkTSpace: missing Vertex_Position')
	}
	n := m.attribute(attribute_normal) or { return error('MikkTSpace: missing Vertex_Normal') }
	u := m.attribute(attribute_uv_0) or { return error('MikkTSpace: missing Vertex_Uv') }
	if p.format != .float32x3 || n.format != .float32x3 || u.format != .float32x2 {
		return error('MikkTSpace: positions/normals must be float32x3 and UV0 float32x2')
	}
	count := p.len()
	for a in m.attributes {
		if a.values.data.len % a.values.format.size() != 0 || a.values.len() != count {
			return error('MikkTSpace: malformed or unequal attribute lengths')
		}
	}
	positions := from_bytes[[3]f32](p.data)
	normals := from_bytes[[3]f32](n.data)
	uvs := from_bytes[[2]f32](u.data)
	for i in 0 .. count {
		for x in [positions[i][0], positions[i][1], positions[i][2], normals[i][0], normals[i][1],
			normals[i][2], uvs[i][0], uvs[i][1]] {
			if stdmath.is_nan(x) || stdmath.is_inf(x, 0) {
				return error('MikkTSpace: non-finite position, normal or UV')
			}
		}
		length_squared := mk_dot(normals[i], normals[i])
		if stdmath.abs(length_squared - 1) > 0.0001 {
			return error('MikkTSpace: unsupported non-unit normal')
		}
	}
	mut indices := []u32{}
	if ind := m.indices {
		if (ind.format == .uint16 && ind.u32s.len != 0)
			|| (ind.format == .uint32 && ind.u16s.len != 0) {
			return error('MikkTSpace: malformed index storage')
		}
		indices = ind.to_u32()
	} else {
		indices = []u32{len: count, init: u32(index)}
	}
	if indices.len == 0 || indices.len % 3 != 0 {
		return error('MikkTSpace: expected a nonempty complete triangle list')
	}
	for index in indices {
		if u64(index) >= u64(count) {
			return error('MikkTSpace: index out of bounds')
		}
	}
	return MikkInput{positions, normals, uvs, indices}
}

// mikktspace_tangents returns the default (180 degree) MikkTSpace basic
// tangent for every triangle corner, in index-buffer order, without mutation.
// w reconstructs the bitangent as w * cross(normal, tangent.xyz).
// See MIKKTSPACE.md for supported inputs and explicit limitations.
pub fn (m &Mesh) mikktspace_tangents() ![][4]f32 {
	input := m.mikk_input()!
	return mikk_generate(input)
}

fn mikk_generate(input MikkInput) ![][4]f32 {
	// Exact attribute welding, including signed-zero equality. Unlike welding
	// by mesh index, this also smooths duplicated vertices of nonindexed meshes.
	mut welded := map[string]int{}
	mut representatives := []int{len: input.indices.len}
	for c, index in input.indices {
		i := int(index)
		mut key_values := [input.positions[i][0], input.positions[i][1], input.positions[i][2],
			input.normals[i][0], input.normals[i][1], input.normals[i][2], input.uvs[i][0],
			input.uvs[i][1]]
		for j, x in key_values {
			if x == 0 {
				key_values[j] = 0
			}
		}
		key := bytes_of(key_values).hex()
		if key !in welded {
			welded[key] = c
		}
		representatives[c] = welded[key]
	}
	mut tris := []MikkTriangle{}
	for f in 0 .. input.indices.len / 3 {
		c := f * 3
		i0 := int(input.indices[c])
		i1 := int(input.indices[c + 1])
		i2 := int(input.indices[c + 2])
		p0 := input.positions[i0]
		p1 := input.positions[i1]
		p2 := input.positions[i2]
		u0 := input.uvs[i0]
		u1 := input.uvs[i1]
		u2 := input.uvs[i2]
		area := (u1[0] - u0[0]) * (u2[1] - u0[1]) - (u1[1] - u0[1]) * (u2[0] - u0[0])
		s := mk_sub(mk_scale(mk_sub(p1, p0), u2[1] - u0[1]),
			mk_scale(mk_sub(p2, p0), u1[1] - u0[1]))
		t := mk_add(mk_scale(mk_sub(p1, p0), -(u2[0] - u0[0])),
			mk_scale(mk_sub(p2, p0), u1[0] - u0[0]))
		for x in [area, s[0], s[1], s[2], t[0], t[1], t[2], mk_dot(s, s), mk_dot(t, t)] {
			if stdmath.is_nan(x) || stdmath.is_inf(x, 0) {
				return error('MikkTSpace: unsupported numeric range (non-finite derivative)')
			}
		}
		sign := if area > 0 { f32(1) } else { f32(-1) }
		good := mk_nonzero(area) && mk_nonzero(f32(stdmath.sqrt(mk_dot(s, s))))
			&& mk_nonzero(f32(stdmath.sqrt(mk_dot(t, t))))
		tris << MikkTriangle{
			corners:    [c, c + 1, c + 2]!
			weld:       [representatives[c], representatives[c + 1], representatives[c + 2]]!
			s:          if good { mk_scale(mk_unit(s), sign) } else { MikkVec{} }
			t:          if good { mk_scale(mk_unit(t), sign) } else { MikkVec{} }
			orient:     area > 0
			any:        !good
			degenerate: mk_equal(p0, p1) || mk_equal(p0, p2) || mk_equal(p1, p2)
		}
	}
	// Match DegenPrologue's swaps, not a stable partition: this ordering also
	// determines first-group ownership of UV-degenerate faces.
	good_count := tris.filter(!it.degenerate).len
	mut search := 1
	for f in 0 .. good_count {
		if !tris[f].degenerate {
			if search < f + 2 {
				search = f + 2
			}
		} else {
			for tris[search].degenerate {
				search++
			}
			tmp := tris[f]
			tris[f] = tris[search]
			tris[search] = tmp
			search++
		}
	}
	// Pair opposite directed edges in triangle order. On a non-manifold edge
	// each unpaired face takes the first still-unpaired opposite face, matching
	// the reference's edge/face ordering rather than joining every incident fan.
	mut edges := map[string][]int{}
	for f in 0 .. good_count {
		for e in 0 .. 3 {
			a := tris[f].weld[e]
			b := tris[f].weld[(e + 1) % 3]
			key := if a < b { '${a}/${b}' } else { '${b}/${a}' }
			edges[key] << f * 3 + e
		}
	}
	for _, list in edges {
		for i, edge in list {
			a := edge / 3
			ea := edge % 3
			if tris[a].neighbors[ea] >= 0 {
				continue
			}
			for other in list[i + 1..] {
				b := other / 3
				eb := other % 3
				if tris[b].neighbors[eb] < 0
					&& tris[a].weld[ea] == tris[b].weld[(eb + 1) % 3]
					&& tris[a].weld[(ea + 1) % 3] == tris[b].weld[eb] {
					tris[a].neighbors[ea] = b
					tris[b].neighbors[eb] = a
					break
				}
			}
		}
	}
	mut out := [][4]f32{len: input.indices.len, init: [f32(1), 0, 0, -1]!}
	mut group_id := 0
	for f in 0 .. good_count {
		for v in 0 .. 3 {
			if tris[f].any || tris[f].groups[v] >= 0 {
				continue
			}
			rep := tris[f].weld[v]
			orient := tris[f].orient
			mut members := []int{}
			mut stack := [f]
			for stack.len > 0 {
				t := stack.pop()
				k := tris[t].weld.index(rep)
				if tris[t].groups[k] >= 0 {
					continue
				}
				if tris[t].any && tris[t].groups == [-1, -1, -1]! {
					tris[t].orient = orient
				}
				if tris[t].orient != orient {
					continue
				}
				tris[t].groups[k] = group_id
				members << t
				// Reverse push order reproduces AssignRecur's left-first DFS.
				right := tris[t].neighbors[(k + 2) % 3]
				left := tris[t].neighbors[k]
				if right >= 0 {
					stack << right
				}
				if left >= 0 {
					stack << left
				}
			}
			members.sort()
			n := MikkVec(input.normals[int(input.indices[rep])])
			for t in members {
				base_s := mk_project(tris[t].s, n)
				base_t := mk_project(tris[t].t, n)
				mut sum := MikkVec{}
				for other in members {
					// Default angle still excludes exactly antiparallel
					// projected derivatives: strict > cos(180) == -1.
					os := mk_project(tris[other].s, n)
					ot := mk_project(tris[other].t, n)
					if !(tris[t].any || tris[other].any || t == other
						|| (mk_dot(base_s, os) > -1 && mk_dot(base_t, ot) > -1)) {
						continue
					}
					if tris[other].any {
						continue
					}
					k := tris[other].weld.index(rep)
					c := tris[other].corners[k]
					prev := tris[other].corners[(k + 2) % 3]
					next := tris[other].corners[(k + 1) % 3]
					p := MikkVec(input.positions[int(input.indices[c])])
					a := mk_project(mk_sub(input.positions[int(input.indices[prev])], p), n)
					b := mk_project(mk_sub(input.positions[int(input.indices[next])], p), n)
					cosine := stdmath.max(f32(-1), stdmath.min(f32(1), mk_dot(a, b)))
					angle := f32(stdmath.acos(cosine))
					sum = mk_add(sum, mk_scale(os, angle))
				}
				tangent := mk_unit(sum)
				k := tris[t].weld.index(rep)
				out[tris[t].corners[k]] = [tangent[0], tangent[1], tangent[2],
					if orient { f32(1) } else { f32(-1) }]!
			}
			group_id++
		}
	}
	// Geometric degenerates inherit the first nondegenerate matching welded
	// corner, including that corner's handedness. Unmatched corners keep the
	// reference's (1,0,0,-1) fallback, not an invented orthogonal basis.
	mut first := map[int]int{}
	for f in 0 .. good_count {
		for k in 0 .. 3 {
			rep := tris[f].weld[k]
			if rep !in first {
				first[rep] = tris[f].corners[k]
			}
		}
	}
	for f in good_count .. tris.len {
		for k in 0 .. 3 {
			if src := first[tris[f].weld[k]] {
				out[tris[f].corners[k]] = out[src]
			}
		}
	}
	for tangent in out {
		for x in tangent {
			if stdmath.is_nan(x) || stdmath.is_inf(x, 0) {
				return error('MikkTSpace: unsupported numeric range (non-finite intermediate)')
			}
		}
	}
	return out
}

// generate_tangents inserts MikkTSpace tangents atomically. Indexed vertices
// with distinct corner tangents are split, copying every attribute byte-for-byte;
// indices retain their width unless the split requires u32. Nonindexed meshes
// remain nonindexed. No input data is changed on error.
pub fn (mut m Mesh) generate_tangents() ! {
	input := m.mikk_input()!
	corners := mikk_generate(input)!
	mut tangents := [][4]f32{len: input.positions.len, init: [f32(1), 0, 0, -1]!}
	if old_indices := m.indices {
		mut sources := []int{len: input.positions.len, init: index}
		mut variants := map[int][]int{}
		mut indices := []u32{cap: corners.len}
		for c, tangent in corners {
			src := int(input.indices[c])
			mut dst := -1
			for candidate in variants[src] {
				if tangents[candidate] == tangent {
					dst = candidate
					break
				}
			}
			if dst < 0 {
				if variants[src].len == 0 {
					dst = src
					tangents[src] = tangent
				} else {
					dst = tangents.len
					tangents << tangent
					sources << src
				}
				variants[src] << dst
			}
			indices << u32(dst)
		}
		mut attrs := []MeshAttributeData{cap: m.attributes.len}
		for a in m.attributes {
			size := a.values.format.size()
			mut data := []u8{cap: sources.len * size}
			for src in sources {
				data << a.values.data[src * size..(src + 1) * size]
			}
			attrs << MeshAttributeData{a.attribute, values_from_bytes(a.values.format, data)}
		}
		m.attributes = attrs
		if old_indices.format == .uint16 && tangents.len <= 65536 {
			m.insert_indices(indices_u16(indices.map(u16(it))))
		} else {
			m.insert_indices(indices_u32(indices))
		}
	} else {
		tangents = corners.clone()
	}
	m.insert_attribute(attribute_tangent, float32x4(tangents))
}
