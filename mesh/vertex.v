module mesh

// Vertex formats, attribute values and buffer layouts (Bevy's `vertex.rs`
// and wgpu's `VertexFormat`). Bevy's `VertexAttributeValues` is an enum
// with one `Vec` per format; Volery keeps one byte column and its format,
// with typed constructors and views, so packing and interleaving are
// copies.

// VertexFormat is a vertex attribute's element type (wgpu's
// `VertexFormat`).
pub enum VertexFormat {
	float32
	float32x2
	float32x3
	float32x4
	uint32
	uint32x2
	uint32x3
	uint32x4
	sint32
	sint32x2
	sint32x3
	sint32x4
	uint16x2
	uint16x4
	sint16x2
	sint16x4
	unorm16x2
	unorm16x4
	snorm16x2
	snorm16x4
	float16x2
	float16x4
	uint8x2
	uint8x4
	sint8x2
	sint8x4
	unorm8x2
	unorm8x4
	snorm8x2
	snorm8x4
}

// size returns the format's size in bytes.
pub fn (f VertexFormat) size() int {
	return match f {
		.float32, .uint32, .sint32, .uint16x2, .sint16x2, .unorm16x2, .snorm16x2, .float16x2,
		.uint8x4, .sint8x4, .unorm8x4, .snorm8x4 {
			4
		}
		.float32x2, .uint32x2, .sint32x2, .uint16x4, .sint16x4, .unorm16x4, .snorm16x4,
		.float16x4 {
			8
		}
		.float32x3, .uint32x3, .sint32x3 {
			12
		}
		.float32x4, .uint32x4, .sint32x4 {
			16
		}
		.uint8x2, .sint8x2, .unorm8x2, .snorm8x2 {
			2
		}
	}
}

// VertexAttributeValues is an attribute's data: one value of `format` per
// vertex, stored as bytes (Bevy's `VertexAttributeValues`).
pub struct VertexAttributeValues {
pub:
	format VertexFormat
	data   []u8
}

// values_from_bytes returns values of `format` from raw bytes.
pub fn values_from_bytes(format VertexFormat, data []u8) VertexAttributeValues {
	return VertexAttributeValues{format, data}
}

fn bytes_of[T](v []T) []u8 {
	if v.len == 0 {
		return []u8{}
	}
	mut b := []u8{len: v.len * int(sizeof(T))}
	unsafe { vmemcpy(b.data, v.data, b.len) }
	return b
}

fn from_bytes[T](b []u8) []T {
	n := b.len / int(sizeof(T))
	mut v := []T{len: n}
	if n > 0 {
		unsafe { vmemcpy(v.data, b.data, n * int(sizeof(T))) }
	}
	return v
}

// float32 returns `Float32` values.
pub fn float32(v []f32) VertexAttributeValues {
	return VertexAttributeValues{.float32, bytes_of(v)}
}

// float32x2 returns `Float32x2` values.
pub fn float32x2(v [][2]f32) VertexAttributeValues {
	return VertexAttributeValues{.float32x2, bytes_of(v)}
}

// float32x3 returns `Float32x3` values.
pub fn float32x3(v [][3]f32) VertexAttributeValues {
	return VertexAttributeValues{.float32x3, bytes_of(v)}
}

// float32x4 returns `Float32x4` values.
pub fn float32x4(v [][4]f32) VertexAttributeValues {
	return VertexAttributeValues{.float32x4, bytes_of(v)}
}

// uint32 returns `Uint32` values.
pub fn uint32(v []u32) VertexAttributeValues {
	return VertexAttributeValues{.uint32, bytes_of(v)}
}

// sint32 returns `Sint32` values.
pub fn sint32(v []i32) VertexAttributeValues {
	return VertexAttributeValues{.sint32, bytes_of(v)}
}

// uint16x4 returns `Uint16x4` values (joint indices).
pub fn uint16x4(v [][4]u16) VertexAttributeValues {
	return VertexAttributeValues{.uint16x4, bytes_of(v)}
}

// unorm8x4 returns `Unorm8x4` values (packed colours).
pub fn unorm8x4(v [][4]u8) VertexAttributeValues {
	return VertexAttributeValues{.unorm8x4, bytes_of(v)}
}

// len returns the number of vertices.
pub fn (v &VertexAttributeValues) len() int {
	return v.data.len / v.format.size()
}

// is_empty reports whether there are no values.
pub fn (v &VertexAttributeValues) is_empty() bool {
	return v.data.len == 0
}

// get_bytes returns the raw bytes.
pub fn (v &VertexAttributeValues) get_bytes() []u8 {
	return v.data
}

// as_float3 returns `Float32x3` values, or none for another format.
pub fn (v &VertexAttributeValues) as_float3() ?[][3]f32 {
	if v.format != .float32x3 {
		return none
	}
	return from_bytes[[3]f32](v.data)
}

// as_float2 returns `Float32x2` values, or none for another format.
pub fn (v &VertexAttributeValues) as_float2() ?[][2]f32 {
	if v.format != .float32x2 {
		return none
	}
	return from_bytes[[2]f32](v.data)
}

// as_float4 returns `Float32x4` values, or none for another format.
pub fn (v &VertexAttributeValues) as_float4() ?[][4]f32 {
	if v.format != .float32x4 {
		return none
	}
	return from_bytes[[4]f32](v.data)
}

// as_float returns `Float32` values, or none for another format.
pub fn (v &VertexAttributeValues) as_float() ?[]f32 {
	if v.format != .float32 {
		return none
	}
	return from_bytes[f32](v.data)
}

// as_uint32 returns `Uint32` values, or none for another format.
pub fn (v &VertexAttributeValues) as_uint32() ?[]u32 {
	if v.format != .uint32 {
		return none
	}
	return from_bytes[u32](v.data)
}

// vertex returns the bytes of vertex `i`.
pub fn (v &VertexAttributeValues) vertex(i int) []u8 {
	s := v.format.size()
	return v.data[i * s..(i + 1) * s]
}

// MeshVertexAttributeId identifies an attribute; Bevy's standard ids are
// 0–7 and custom attributes use larger ids.
pub type MeshVertexAttributeId = u64

// MeshVertexAttribute names an attribute, its id and format (Bevy's
// `MeshVertexAttribute`).
pub struct MeshVertexAttribute {
pub:
	name   string
	id     MeshVertexAttributeId
	format VertexFormat
}

// MeshVertexAttribute.new returns a custom attribute; ids below 8 are
// Bevy's standard attributes.
pub fn MeshVertexAttribute.new(name string, id u64, format VertexFormat) MeshVertexAttribute {
	return MeshVertexAttribute{name, id, format}
}

// at_shader_location returns the attribute's layout at `location`.
pub fn (a MeshVertexAttribute) at_shader_location(location u32) VertexAttributeDescriptor {
	return VertexAttributeDescriptor{
		shader_location: location
		id:              a.id
	}
}

// attribute_position is `Mesh::ATTRIBUTE_POSITION`.
pub const attribute_position = MeshVertexAttribute{'Vertex_Position', 0, .float32x3}
// attribute_normal is `Mesh::ATTRIBUTE_NORMAL`.
pub const attribute_normal = MeshVertexAttribute{'Vertex_Normal', 1, .float32x3}
// attribute_uv_0 is `Mesh::ATTRIBUTE_UV_0`.
pub const attribute_uv_0 = MeshVertexAttribute{'Vertex_Uv', 2, .float32x2}
// attribute_uv_1 is `Mesh::ATTRIBUTE_UV_1`.
pub const attribute_uv_1 = MeshVertexAttribute{'Vertex_Uv_1', 3, .float32x2}
// attribute_tangent is `Mesh::ATTRIBUTE_TANGENT`.
pub const attribute_tangent = MeshVertexAttribute{'Vertex_Tangent', 4, .float32x4}
// attribute_color is `Mesh::ATTRIBUTE_COLOR`.
pub const attribute_color = MeshVertexAttribute{'Vertex_Color', 5, .float32x4}
// attribute_joint_weight is `Mesh::ATTRIBUTE_JOINT_WEIGHT`.
pub const attribute_joint_weight = MeshVertexAttribute{'Vertex_JointWeight', 6, .float32x4}
// attribute_joint_index is `Mesh::ATTRIBUTE_JOINT_INDEX`.
pub const attribute_joint_index = MeshVertexAttribute{'Vertex_JointIndex', 7, .uint16x4}

// first_custom_attribute_id is the first id free for custom attributes.
pub const first_custom_attribute_id = u64(8)

// VertexAttributeDescriptor asks for attribute `id` at `shader_location`
// (Bevy's `VertexAttributeDescriptor`).
pub struct VertexAttributeDescriptor {
pub:
	shader_location u32
	id              MeshVertexAttributeId
}

// VertexStepMode says whether a buffer advances per vertex or per
// instance.
pub enum VertexStepMode {
	vertex
	instance
}

// VertexAttribute is one attribute in a buffer layout (wgpu's
// `VertexAttribute`).
pub struct VertexAttribute {
pub:
	format          VertexFormat
	offset          u64
	shader_location u32
}

// VertexBufferLayout is an interleaved buffer's layout (wgpu's
// `VertexBufferLayout`).
pub struct VertexBufferLayout {
pub:
	array_stride u64
	step_mode    VertexStepMode
	attributes   []VertexAttribute
}

// MeshVertexBufferLayout is a mesh's packed layout and the attribute ids
// in it, in id order (Bevy's `MeshVertexBufferLayout`).
pub struct MeshVertexBufferLayout {
pub:
	attribute_ids []MeshVertexAttributeId
	layout        VertexBufferLayout
}

// contains reports whether the layout has attribute `id`.
pub fn (l &MeshVertexBufferLayout) contains(id MeshVertexAttributeId) bool {
	return id in l.attribute_ids
}

// get_layout returns the buffer layout holding `descriptors`, in their
// order, with their shader locations, or an error naming a missing
// attribute (Bevy's `MeshVertexBufferLayout::get_layout`).
pub fn (l &MeshVertexBufferLayout) get_layout(descriptors []VertexAttributeDescriptor) !VertexBufferLayout {
	mut attrs := []VertexAttribute{cap: descriptors.len}
	for d in descriptors {
		i := l.attribute_ids.index(d.id)
		if i < 0 {
			return error('Mesh is missing requested attribute: id ${d.id} at shader location ${d.shader_location}')
		}
		a := l.layout.attributes[i]
		attrs << VertexAttribute{
			format:          a.format
			offset:          a.offset
			shader_location: d.shader_location
		}
	}
	return VertexBufferLayout{
		array_stride: l.layout.array_stride
		step_mode:    l.layout.step_mode
		attributes:   attrs
	}
}

// key returns a string identifying the layout, for interning.
fn (l &MeshVertexBufferLayout) key() string {
	mut s := '${l.layout.array_stride}:'
	for i, id in l.attribute_ids {
		a := l.layout.attributes[i]
		s += '${id}/${int(a.format)}/${a.offset};'
	}
	return s
}

// MeshVertexBufferLayoutRef is an interned layout's id.
pub type MeshVertexBufferLayoutRef = u32

// MeshVertexBufferLayouts interns layouts so equal layouts share one id
// (Bevy's `MeshVertexBufferLayouts`, a resource).
pub struct MeshVertexBufferLayouts {
mut:
	ids     map[string]u32
	layouts []MeshVertexBufferLayout
}

// insert interns `l` and returns its id.
pub fn (mut ls MeshVertexBufferLayouts) insert(l MeshVertexBufferLayout) MeshVertexBufferLayoutRef {
	k := l.key()
	if id := ls.ids[k] {
		return id
	}
	id := u32(ls.layouts.len)
	ls.layouts << l
	ls.ids[k] = id
	return id
}

// get returns interned layout `id`.
pub fn (ls &MeshVertexBufferLayouts) get(id MeshVertexBufferLayoutRef) &MeshVertexBufferLayout {
	return &ls.layouts[int(id)]
}

// len returns the number of distinct layouts.
pub fn (ls &MeshVertexBufferLayouts) len() int {
	return ls.layouts.len
}
