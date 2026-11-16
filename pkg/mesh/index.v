module mesh

// IndexFormat is an index buffer's element type.
pub enum IndexFormat {
	uint16
	uint32
}

// Indices is a mesh's index buffer, 16- or 32-bit (Bevy's `Indices`
// enum).
pub struct Indices {
pub mut:
	format IndexFormat
	u16s   []u16
	u32s   []u32
}

// indices_u16 returns 16-bit indices.
pub fn indices_u16(v []u16) Indices {
	return Indices{
		format: .uint16
		u16s:   v
	}
}

// indices_u32 returns 32-bit indices.
pub fn indices_u32(v []u32) Indices {
	return Indices{
		format: .uint32
		u32s:   v
	}
}

// len returns the number of indices.
pub fn (i &Indices) len() int {
	return if i.format == .uint16 { i.u16s.len } else { i.u32s.len }
}

// is_empty reports whether there are no indices.
pub fn (i &Indices) is_empty() bool {
	return i.len() == 0
}

// at returns index `n`.
pub fn (i &Indices) at(n int) u32 {
	return if i.format == .uint16 { u32(i.u16s[n]) } else { i.u32s[n] }
}

// to_u32 returns the indices widened to `u32` (Bevy's `iter`).
pub fn (i &Indices) to_u32() []u32 {
	if i.format == .uint32 {
		return i.u32s.clone()
	}
	return i.u16s.map(u32(it))
}

// push appends `index`; 16-bit storage becomes 32-bit for an index of
// `u16` max or more (the primitive restart value), as in Bevy.
pub fn (mut i Indices) push(index u32) {
	i.extend([index])
}

// extend appends `indices` (see `push`).
pub fn (mut i Indices) extend(indices []u32) {
	for v in indices {
		if i.format == .uint16 {
			if v < 0xffff {
				i.u16s << u16(v)
				continue
			}
			i.u32s = i.u16s.map(u32(it))
			i.u16s = []u16{}
			i.format = .uint32
		}
		i.u32s << v
	}
}

// get_bytes returns the index buffer's bytes.
pub fn (i &Indices) get_bytes() []u8 {
	return if i.format == .uint16 { bytes_of(i.u16s) } else { bytes_of(i.u32s) }
}
