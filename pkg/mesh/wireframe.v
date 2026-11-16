module mesh

// attribute_barycentric stores a triangle corner's (1,0,0), (0,1,0), (0,0,1)
// coordinates for a future fragment-shader edge test. This reserved custom id
// deliberately avoids the standard 0..7 and common low custom attribute ids.
pub const attribute_barycentric = MeshVertexAttribute{'Vertex_Barycentric', 0x7672_795f_6261_7279, .float32x3}

// with_barycentric_wireframe returns an independent, nonindexed triangle-list
// copy with one vertex per triangle corner. Every existing attribute is copied
// byte-for-byte in draw order, without interpreting its format. Usage and bounds
// are preserved; the source is unchanged, including on failure.
//
// Only complete triangle lists are supported. Inconsistent attribute lengths,
// malformed byte columns, invalid indices and an existing reserved barycentric
// attribute are errors rather than truncation or replacement. Empty meshes and
// degenerate triangles are valid. This prepares CPU mesh data only; it neither
// draws lines nor installs a wireframe shader or pipeline.
pub fn (m &Mesh) with_barycentric_wireframe() !Mesh {
	if m.primitive_topology != .triangle_list {
		return error('wireframe: only triangle-list meshes are supported')
	}
	vertex_count := m.count_vertices()
	for a in m.attributes() {
		if a.attribute.id == attribute_barycentric.id {
			return error('wireframe: reserved barycentric attribute is already present')
		}
		if a.values.format != a.attribute.format
			|| a.values.data.len % a.attribute.format.size() != 0
			|| a.values.len() != vertex_count {
			return error('wireframe: attribute columns must have matching formats and complete equal lengths')
		}
	}
	order := if indices := m.indices() {
		indices.to_u32()
	} else {
		[]u32{len: vertex_count, init: u32(index)}
	}
	if order.len % 3 != 0 {
		return error('wireframe: triangle list ends with an incomplete triangle')
	}
	for index in order {
		if index >= u32(vertex_count) {
			return error('wireframe: vertex index out of range')
		}
	}
	mut out := Mesh{
		primitive_topology: m.primitive_topology
		asset_usage:        m.asset_usage
		final_aabb:         m.final_aabb
	}
	for a in m.attributes() {
		stride := a.attribute.format.size()
		if i64(order.len) * i64(stride) > 2147483647 {
			return error('wireframe: expanded attribute exceeds byte-column capacity')
		}
		mut bytes := []u8{cap: order.len * stride}
		for index in order {
			bytes << a.values.vertex(int(index))
		}
		out.try_insert_attribute(a.attribute, values_from_bytes(a.values.format, bytes))!
	}
	if i64(order.len) * 12 > 2147483647 {
		return error('wireframe: barycentric attribute exceeds byte-column capacity')
	}
	corners := [[f32(1), 0, 0]!, [f32(0), 1, 0]!, [f32(0), 0, 1]!]
	barycentric := [][3]f32{len: order.len, init: corners[index % 3]}
	out.try_insert_attribute(attribute_barycentric, float32x3(barycentric))!
	return out
}
