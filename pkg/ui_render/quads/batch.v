module quads

import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math

// Vertex building and batching, ported from Bevy 0.20 `bevy_ui_render/src/lib.rs`
// (`prepare_uinodes`): quads are sorted by z order (one transparent phase keyed by
// stack index), clipped on the CPU, triangulated, and batched; a batch breaks only
// when the image, the UI material (`MaterialNode`) or the camera changes.

// vertex_floats is the number of f32s per vertex: position 2, uv 2, point 2,
// size 2, colour 4, second colour 4, radius x 4, radius y 4, border 4, params 4
// (a material node's values), range 2, flags 1, padding 1.
pub const vertex_floats = 36

// UiBatch is a run of indices drawn with one image, or one UI material, for one
// camera.
pub struct UiBatch {
pub:
	camera      ecs.Entity
	image_key   string
	image_id    asset.AssetId[image.Image]
	index_start int
	index_count int
	material    string // UI material key; empty: the UI pipeline
}

// UiMesh is the vertex and index data of a frame's UI, with its batches.
pub struct UiMesh {
pub mut:
	vertices []f32
	indices  []u32
	batches  []UiBatch
}

// UiOrder is a node's place in the draw order: its z order, then its index
// (a stable sort without a capturing closure).
pub struct UiOrder {
	z f32
	i int
}

// build_ui_mesh sorts `nodes` by z order (stably), clips and triangulates them,
// and groups consecutive quads with the same camera, image and material into
// batches.
pub fn build_ui_mesh(nodes []ExtractedUiNode) UiMesh {
	mut m := UiMesh{}
	mut order := []UiOrder{}
	build_ui_mesh_into(nodes, mut m, mut order)
	return m
}

// build_ui_mesh_into is `build_ui_mesh` into `m`, reusing its arrays and the
// `order` scratch array, so a steady UI allocates nothing per frame.
pub fn build_ui_mesh_into(nodes []ExtractedUiNode, mut m UiMesh, mut order []UiOrder) {
	order.clear()
	for i, n in nodes {
		order << UiOrder{n.z_order, i}
	}
	order.sort_with_compare(compare_ui_order)
	m.vertices.clear()
	m.indices.clear()
	m.batches.clear()
	for o in order {
		n := &nodes[o.i]
		start := m.indices.len
		if !append_quad(mut m, n) {
			continue
		}
		count := m.indices.len - start
		if m.batches.len > 0 {
			last := m.batches.last()
			if last.camera == n.camera && last.image_key == n.image_key
				&& last.material == n.material && last.index_start + last.index_count == start {
				m.batches[m.batches.len - 1] = UiBatch{
					...last
					index_count: last.index_count + count
				}
				continue
			}
		}
		m.batches << UiBatch{
			camera:      n.camera
			image_key:   n.image_key
			image_id:    n.image_id
			index_start: start
			index_count: count
			material:    n.material
		}
	}
}

fn compare_ui_order(a &UiOrder, b &UiOrder) int {
	if a.z != b.z {
		return if a.z < b.z { -1 } else { 1 }
	}
	return a.i - b.i
}

// append_quad adds the clipped polygon of `n`; it reports false when nothing is visible.
fn append_quad(mut m UiMesh, n &ExtractedUiNode) bool {
	if n.size.x <= 0 || n.size.y <= 0 {
		return false
	}
	h := n.size * math.vec2(0.5, 0.5)
	local := [math.vec2(-h.x, -h.y), math.vec2(h.x, -h.y), math.vec2(h.x, h.y), math.vec2(-h.x, h.y)]!
	uvs := [n.uv_min, math.vec2(n.uv_max.x, n.uv_min.y), n.uv_max, math.vec2(n.uv_min.x, n.uv_max.y)]!
	mut quad := [4]ClipVertex{}
	for k in 0 .. 4 {
		quad[k] = ClipVertex{n.transform.transform_point2(local[k]), uvs[k], local[k]}
	}
	// Unclipped nodes (most of them) use the quad as it is; only clipped
	// ones go through the polygon clipper and its arrays.
	if n.clip == none {
		append_vertices(mut m, n, quad[..])
		return true
	}
	clipped := clip_polygon(n.clip, quad[..])
	if clipped.len < 3 {
		return false
	}
	append_vertices(mut m, n, clipped)
	return true
}

fn append_vertices(mut m UiMesh, n &ExtractedUiNode, clipped []ClipVertex) {
	base := u32(m.vertices.len / vertex_floats)
	for v in clipped {
		m.vertices << v.pos.x
		m.vertices << v.pos.y
		m.vertices << v.uv.x
		m.vertices << v.uv.y
		m.vertices << v.point.x
		m.vertices << v.point.y
		m.vertices << n.size.x
		m.vertices << n.size.y
		for k in 0 .. 4 {
			m.vertices << n.color[k]
		}
		for k in 0 .. 4 {
			m.vertices << n.color2[k]
		}
		for k in 0 .. 4 {
			m.vertices << n.radius_x[k]
		}
		for k in 0 .. 4 {
			m.vertices << n.radius_y[k]
		}
		for k in 0 .. 4 {
			m.vertices << n.border[k]
		}
		for k in 0 .. 4 {
			m.vertices << n.params[k]
		}
		m.vertices << n.range[0]
		m.vertices << n.range[1]
		m.vertices << f32(n.flags)
		m.vertices << 0
	}
	// Fan triangulation of the convex polygon
	for k in 1 .. clipped.len - 1 {
		m.indices << base
		m.indices << base + u32(k)
		m.indices << base + u32(k + 1)
	}
}
