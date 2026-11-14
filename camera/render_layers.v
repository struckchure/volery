module camera

// RenderLayers is the set of layers an entity or camera belongs to, a
// bitmask in 64-bit blocks (Bevy's `RenderLayers`). Entities and cameras
// without it are on layer 0.
pub struct RenderLayers {
pub:
	blocks []u64 = [u64(1)]
}

// RenderLayers.layer returns the set holding layer `n` only.
pub fn RenderLayers.layer(n int) RenderLayers {
	return RenderLayers.none().with(n)
}

// RenderLayers.none returns the empty set.
pub fn RenderLayers.none() RenderLayers {
	return RenderLayers{
		blocks: [u64(0)]
	}
}

// RenderLayers.from_layers returns the set of `layers`.
pub fn RenderLayers.from_layers(layers []int) RenderLayers {
	mut r := RenderLayers.none()
	for l in layers {
		r = r.with(l)
	}
	return r
}

// with returns the set with layer `n` added.
pub fn (r RenderLayers) with(n int) RenderLayers {
	assert n >= 0, 'render layer index must be nonnegative'
	idx := n / 64
	mut b := r.blocks.clone()
	for b.len <= idx {
		b << 0
	}
	b[idx] |= u64(1) << u64(n % 64)
	return RenderLayers{b}
}

// without returns the set with layer `n` removed.
pub fn (r RenderLayers) without(n int) RenderLayers {
	assert n >= 0, 'render layer index must be nonnegative'
	idx := n / 64
	mut b := r.blocks.clone()
	if idx < b.len {
		b[idx] &= ~(u64(1) << u64(n % 64))
		if idx == b.len - 1 {
			return RenderLayers{b}.shrink()
		}
	}
	return RenderLayers{b}
}

// iter returns the layers, ascending.
pub fn (r &RenderLayers) iter() []int {
	mut out := []int{}
	for i, blk in r.blocks {
		for bit in 0 .. 64 {
			if blk & (u64(1) << u64(bit)) != 0 {
				out << i * 64 + bit
			}
		}
	}
	return out
}

// intersects reports whether the sets share a layer.
pub fn (r &RenderLayers) intersects(o &RenderLayers) bool {
	n := if r.blocks.len < o.blocks.len { r.blocks.len } else { o.blocks.len }
	for i in 0 .. n {
		if r.blocks[i] & o.blocks[i] != 0 {
			return true
		}
	}
	return false
}

// bits returns an independent copy of the blocks.
pub fn (r &RenderLayers) bits() []u64 {
	return r.blocks.clone()
}

fn (r RenderLayers) combine(o RenderLayers, f fn (a u64, b u64) u64) RenderLayers {
	n := if r.blocks.len > o.blocks.len { r.blocks.len } else { o.blocks.len }
	mut b := []u64{len: n}
	for i in 0 .. n {
		x := if i < r.blocks.len { r.blocks[i] } else { u64(0) }
		y := if i < o.blocks.len { o.blocks[i] } else { u64(0) }
		b[i] = f(x, y)
	}
	return RenderLayers{b}
}

fn (r RenderLayers) shrink() RenderLayers {
	mut b := r.blocks.clone()
	for b.len > 1 && b.last() == 0 {
		b.delete_last()
	}
	return RenderLayers{b}
}

// intersection returns the layers in both sets.
pub fn (r RenderLayers) intersection(o RenderLayers) RenderLayers {
	return r.combine(o, fn (a u64, b u64) u64 {
		return a & b
	}).shrink()
}

// union returns the layers in either set.
pub fn (r RenderLayers) union(o RenderLayers) RenderLayers {
	return r.combine(o, fn (a u64, b u64) u64 {
		return a | b
	})
}

// symmetric_difference returns the layers in exactly one set.
pub fn (r RenderLayers) symmetric_difference(o RenderLayers) RenderLayers {
	return r.combine(o, fn (a u64, b u64) u64 {
		return a ^ b
	}).shrink()
}

// == compares the sets.
pub fn (r RenderLayers) == (o RenderLayers) bool {
	n := if r.blocks.len > o.blocks.len { r.blocks.len } else { o.blocks.len }
	for i in 0 .. n {
		a := if i < r.blocks.len { r.blocks[i] } else { u64(0) }
		b := if i < o.blocks.len { o.blocks[i] } else { u64(0) }
		if a != b {
			return false
		}
	}
	return true
}

// str prints `RenderLayers([0, 1])`, as Bevy's `Debug`.
pub fn (r RenderLayers) str() string {
	return 'RenderLayers(${r.iter()})'
}
