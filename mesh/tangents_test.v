module mesh

import math as stdmath

struct TangentFixture {
	name string
	rows [][]f32
}

fn tangent_fixtures() []TangentFixture {
	text := $embed_file('testdata/mikktspace.txt').to_string()
	mut fixtures := []TangentFixture{}
	mut name := ''
	mut rows := [][]f32{}
	for line in text.trim_space().split_into_lines() {
		if line.starts_with('case ') {
			if rows.len > 0 {
				fixtures << TangentFixture{name, rows}
			}
			name = line.all_after('case ')
			rows = [][]f32{}
		} else {
			row := line.fields().map(it.f32())
			assert row.len == 12
			rows << row
		}
	}
	fixtures << TangentFixture{name, rows}
	return fixtures
}

// mode 0 is nonindexed; 1/2 weld identical input tuples into u16/u32
// indices. This deliberately shares indices across mirrored orientations and
// disconnected fans, where blindly writing one tangent per index is wrong.
fn tangent_fixture_mesh(f TangentFixture, mode int) Mesh {
	mut positions := [][3]f32{}
	mut normals := [][3]f32{}
	mut uvs := [][2]f32{}
	mut indices := []u32{}
	mut seen := map[string]u32{}
	for row in f.rows {
		key := bytes_of(row[..8]).hex()
		if mode > 0 && key in seen {
			indices << seen[key]
			continue
		}
		seen[key] = u32(positions.len)
		indices << u32(positions.len)
		positions << [row[0], row[1], row[2]]!
		normals << [row[3], row[4], row[5]]!
		uvs << [row[6], row[7]]!
	}
	mut m := Mesh{}
	m.insert_attribute(attribute_position, float32x3(positions))
	m.insert_attribute(attribute_normal, float32x3(normals))
	m.insert_attribute(attribute_uv_0, float32x2(uvs))
	// An unrelated packed byte column must survive splits exactly.
	m.insert_attribute(MeshVertexAttribute{'Test_Bytes', 99, .uint8x4},
		values_from_bytes(.uint8x4, []u8{len: positions.len * 4, init: u8(index)}))
	if mode == 1 {
		m.insert_indices(indices_u16(indices.map(u16(it))))
	} else if mode == 2 {
		m.insert_indices(indices_u32(indices))
	}
	return m
}

fn assert_tangent_fixture(actual [][4]f32, fixture TangentFixture) {
	assert actual.len == fixture.rows.len
	for i, tangent in actual {
		for j in 0 .. 4 {
			assert stdmath.abs(tangent[j] - fixture.rows[i][8 + j]) < 0.000002, '${fixture.name} corner ${i} component ${j}: ${tangent}'
		}
		assert tangent[3] == fixture.rows[i][11]
	}
}

fn test_mikktspace_reference_fixtures_and_index_splits() {
	fixtures := tangent_fixtures()
	assert fixtures.len == 16
	for fixture in fixtures {
		for mode in 0 .. 3 {
			mut m := tangent_fixture_mesh(fixture, mode)
			before := m.get_vertex_buffer_data()
			attrs := m.attributes.clone()
			old_indices := if ind := m.indices { ind.to_u32() } else { []u32{} }
			corners := m.mikktspace_tangents() or { panic(err) }
			assert_tangent_fixture(corners, fixture)
			assert m.get_vertex_buffer_data() == before
			assert m.mikktspace_tangents() or { panic(err) } == corners
			m.generate_tangents() or { panic(err) }
			tangents := m.attribute(attribute_tangent) or { panic('missing tangent') }
			values := tangents.as_float4() or { panic('wrong format') }
			if ind := m.indices {
				assert mode > 0
				assert ind.format == if mode == 1 { IndexFormat.uint16 } else { IndexFormat.uint32 }
				mut expanded := [][4]f32{}
				for c, dst in ind.to_u32() {
					expanded << values[int(dst)]
					for a in attrs {
						new_attr := m.attribute_by_id(a.attribute.id) or { panic('lost attribute') }
						size := a.values.format.size()
						src := int(old_indices[c])
						assert new_attr.data[int(dst) * size..(int(dst) + 1) * size] == a.values.data[src * size..(src + 1) * size]
					}
				}
				assert_tangent_fixture(expanded, fixture)
			} else {
				assert mode == 0
				assert_tangent_fixture(values, fixture)
			}
			// A second call must neither change the result nor add vertices.
			packed := m.get_vertex_buffer_data()
			m.generate_tangents() or { panic(err) }
			assert m.get_vertex_buffer_data() == packed
		}
	}
}

fn assert_tangent_error(mut m Mesh, message string) {
	before := m.get_vertex_buffer_data()
	indices := m.get_index_buffer_bytes()
	m.generate_tangents() or {
		assert err.msg().contains(message), err.msg()
		assert m.get_vertex_buffer_data() == before
		assert m.get_index_buffer_bytes() == indices
		return
	}
	assert false, 'expected ${message}'
}

fn test_mikktspace_validation_is_atomic() {
	fixture := tangent_fixtures()[0]
	mut m := tangent_fixture_mesh(fixture, 0)
	m.insert_attribute(attribute_tangent, float32x4([][4]f32{len: 6, init: [f32(0), 1, 0, 1]!}))
	m.primitive_topology = .triangle_strip
	assert_tangent_error(mut m, 'topology')
	m.primitive_topology = .triangle_list
	m.remove_attribute(attribute_normal.id)
	assert_tangent_error(mut m, 'missing')
	m = tangent_fixture_mesh(fixture, 0)
	m.insert_indices(indices_u32([u32(999), 0, 1]))
	assert_tangent_error(mut m, 'out of bounds')
	m.insert_indices(indices_u16([u16(0), 1]))
	assert_tangent_error(mut m, 'complete triangle')
	m.insert_indices(indices_u16([]))
	assert_tangent_error(mut m, 'complete triangle')
	m = tangent_fixture_mesh(fixture, 0)
	m.insert_attribute(attribute_normal, float32x3([][3]f32{len: 6}))
	assert_tangent_error(mut m, 'non-unit')
	m = tangent_fixture_mesh(fixture, 0)
	m.insert_attribute(attribute_uv_0, values_from_bytes(.float32x2, []u8{len: 49}))
	assert_tangent_error(mut m, 'malformed')
	m = tangent_fixture_mesh(fixture, 0)
	m.insert_attribute(attribute_uv_0, float32x2([][2]f32{len: 5}))
	assert_tangent_error(mut m, 'unequal')
	m = tangent_fixture_mesh(fixture, 0)
	m.insert_attribute(attribute_normal,
		float32x3([][3]f32{len: 6, init: [f32(stdmath.nan()), 0, 1]!}))
	assert_tangent_error(mut m, 'non-finite')
	m = tangent_fixture_mesh(fixture, 0)
	m.insert_indices(Indices{ format: .uint16, u16s: [u16(0), 1, 2], u32s: [u32(0)] })
	assert_tangent_error(mut m, 'index storage')
	m = tangent_fixture_mesh(fixture, 0)
	// Raw columns can be supplied with a mismatched declared descriptor.
	for i, a in m.attributes {
		if a.attribute.id == attribute_uv_0.id {
			m.attributes[i] = MeshAttributeData{a.attribute, float32([]f32{len: 6})}
		}
	}
	assert_tangent_error(mut m, 'float32x2')
	m = tangent_fixture_mesh(fixture, 0)
	m.insert_attribute(attribute_position,
		float32x3([][3]f32{len: 6, init: [f32(3e38), -3e38, 0]!}))
	// All corners coincide, so use one distinct finite point to overflow dP.
	mut positions := (m.attribute(attribute_position) or { panic('position') }).as_float3() or {
		panic('position format')
	}
	positions[1] = [-f32(3e38), 3e38, 0]!
	m.insert_attribute(attribute_position, float32x3(positions))
	assert_tangent_error(mut m, 'numeric range')
}

fn test_mikktspace_split_promotes_indices_and_preserves_unused_vertices() {
	mut m := tangent_fixture_mesh(tangent_fixtures()[1], 1)
	assert m.count_vertices() == 4
	// Pad to the full u16 address space; the mirrored corners need two more
	// slots. Unreferenced input slots must not disappear during splitting.
	mut attrs := []MeshAttributeData{}
	for a in m.attributes {
		mut data := a.values.data.clone()
		size := a.values.format.size()
		for _ in 4 .. 65536 {
			data << a.values.data[..size]
		}
		attrs << MeshAttributeData{a.attribute, values_from_bytes(a.values.format, data)}
	}
	m.attributes = attrs
	expected := m.mikktspace_tangents() or { panic(err) }
	m.generate_tangents() or { panic(err) }
	assert m.count_vertices() == 65538
	ind := m.indices or { panic('lost indices') }
	assert ind.format == .uint32
	tangents := (m.attribute(attribute_tangent) or { panic('tangents') }).as_float4() or {
		panic('format')
	}
	for c, dst in ind.to_u32() {
		assert tangents[int(dst)] == expected[c]
	}
	assert tangents[65535] == [f32(1), 0, 0, -1]!
}

fn test_mikktspace_welds_signed_zero() {
	fixture := tangent_fixtures()[2]
	mut m := tangent_fixture_mesh(fixture, 0)
	expected := m.mikktspace_tangents() or { panic(err) }
	mut normals := (m.attribute(attribute_normal) or { panic('normal') }).as_float3() or {
		panic('format')
	}
	for i in 3 .. normals.len {
		normals[i][0] = -f32(0.0)
	}
	m.insert_attribute(attribute_normal, float32x3(normals))
	assert m.mikktspace_tangents() or { panic(err) } == expected
}

fn test_mikktspace_signed_zero_coincident_positions_are_degenerate() {
	mut m := Mesh{}
	m.insert_attribute(attribute_position,
		float32x3([[f32(0), 0, 0]!, [-f32(0.0), 0, 0]!, [f32(1), 0, 0]!]))
	m.insert_attribute(attribute_normal, float32x3([][3]f32{len: 3, init: [f32(0), 0, 1]!}))
	m.insert_attribute(attribute_uv_0,
		float32x2([[f32(0), 0]!, [f32(1), 1]!, [f32(0), 1]!]))
	assert m.mikktspace_tangents() or { panic(err) } == [][4]f32{len: 3, init: [
		f32(1),
		0,
		0,
		-1,
	]!}
}
