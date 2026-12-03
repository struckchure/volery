module animation

import volery.pkg.asset

// AnimationMask is a set of up to 64 mask groups (Bevy's `u64` mask).
pub type AnimationMask = u64

// AnimationNodeType is what a graph node does (Bevy's enum; the clip
// handle is the node's `clip` field).
pub enum AnimationNodeType {
	blend
	clip
	add
}

// AnimationGraphNode is a graph node (Bevy's): its type, the mask groups
// it excludes and its weight.
pub struct AnimationGraphNode {
pub mut:
	node_type AnimationNodeType
	clip      asset.Handle[AnimationClip]
	mask      u64
	weight    f32 = 1.0
}

// add_mask excludes the mask's groups.
pub fn (mut n AnimationGraphNode) add_mask(mask u64) {
	n.mask |= mask
}

// remove_mask includes the mask's groups again.
pub fn (mut n AnimationGraphNode) remove_mask(mask u64) {
	n.mask &= ~mask
}

// add_mask_group excludes one group.
pub fn (mut n AnimationGraphNode) add_mask_group(group u32) {
	n.add_mask(u64(1) << group)
}

// remove_mask_group includes one group again.
pub fn (mut n AnimationGraphNode) remove_mask_group(group u32) {
	n.remove_mask(u64(1) << group)
}

// GraphEdge is a directed edge, parent to child.
pub struct GraphEdge {
pub:
	from u32
	to   u32
}

// AnimationGraph is a directed acyclic graph of clip, blend and additive
// nodes (Bevy's asset; petgraph's `DiGraph` becomes flat arrays). Node 0
// is the root blend node.
pub struct AnimationGraph {
pub mut:
	nodes       []AnimationGraphNode
	edges       []GraphEdge
	root        u32
	mask_groups map[u64]u64 // AnimationTargetId.key() -> mask
}

// AnimationGraph.new returns a graph with a root blend node.
pub fn AnimationGraph.new() AnimationGraph {
	return AnimationGraph{
		nodes: [AnimationGraphNode{}]
	}
}

// animation_graph_from_clip returns a graph playing one clip, and its node.
pub fn animation_graph_from_clip(clip asset.Handle[AnimationClip]) (AnimationGraph, AnimationNodeIndex) {
	mut g := AnimationGraph.new()
	n := g.add_clip(clip, 1.0, g.root)
	return g, n
}

// animation_graph_from_clips returns a graph of clips under the root.
pub fn animation_graph_from_clips(clips []asset.Handle[AnimationClip]) (AnimationGraph, []AnimationNodeIndex) {
	mut g := AnimationGraph.new()
	ids := g.add_clips(clips, 1.0, g.root)
	return g, ids
}

fn (mut g AnimationGraph) add_node(n AnimationGraphNode, parent AnimationNodeIndex) AnimationNodeIndex {
	i := u32(g.nodes.len)
	g.nodes << n
	g.edges << GraphEdge{u32(parent), i}
	return i
}

// add_clip adds a clip node under `parent`.
pub fn (mut g AnimationGraph) add_clip(clip asset.Handle[AnimationClip], weight f32, parent AnimationNodeIndex) AnimationNodeIndex {
	return g.add_node(AnimationGraphNode{
		node_type: .clip
		clip:      clip
		weight:    weight
	}, parent)
}

// add_clip_with_mask adds a clip node excluding `mask`.
pub fn (mut g AnimationGraph) add_clip_with_mask(clip asset.Handle[AnimationClip], mask u64, weight f32, parent AnimationNodeIndex) AnimationNodeIndex {
	return g.add_node(AnimationGraphNode{
		node_type: .clip
		clip:      clip
		mask:      mask
		weight:    weight
	}, parent)
}

// add_clips adds clip nodes under `parent`.
pub fn (mut g AnimationGraph) add_clips(clips []asset.Handle[AnimationClip], weight f32, parent AnimationNodeIndex) []AnimationNodeIndex {
	mut out := []AnimationNodeIndex{cap: clips.len}
	for c in clips {
		out << g.add_clip(c, weight, parent)
	}
	return out
}

// add_blend adds a blend node.
pub fn (mut g AnimationGraph) add_blend(weight f32, parent AnimationNodeIndex) AnimationNodeIndex {
	return g.add_node(AnimationGraphNode{
		node_type: .blend
		weight:    weight
	}, parent)
}

// add_blend_with_mask adds a blend node excluding `mask`.
pub fn (mut g AnimationGraph) add_blend_with_mask(mask u64, weight f32, parent AnimationNodeIndex) AnimationNodeIndex {
	return g.add_node(AnimationGraphNode{
		node_type: .blend
		mask:      mask
		weight:    weight
	}, parent)
}

// add_additive_blend adds an additive blend node.
pub fn (mut g AnimationGraph) add_additive_blend(weight f32, parent AnimationNodeIndex) AnimationNodeIndex {
	return g.add_node(AnimationGraphNode{
		node_type: .add
		weight:    weight
	}, parent)
}

// add_additive_blend_with_mask adds an additive node excluding `mask`.
pub fn (mut g AnimationGraph) add_additive_blend_with_mask(mask u64, weight f32, parent AnimationNodeIndex) AnimationNodeIndex {
	return g.add_node(AnimationGraphNode{
		node_type: .add
		mask:      mask
		weight:    weight
	}, parent)
}

// add_edge adds an edge.
pub fn (mut g AnimationGraph) add_edge(from AnimationNodeIndex, to AnimationNodeIndex) {
	g.edges << GraphEdge{u32(from), u32(to)}
}

// remove_edge removes an edge, reporting whether it existed.
pub fn (mut g AnimationGraph) remove_edge(from AnimationNodeIndex, to AnimationNodeIndex) bool {
	for i, e in g.edges {
		if e.from == u32(from) && e.to == u32(to) {
			g.edges.delete(i)
			return true
		}
	}
	return false
}

// get returns a node.
pub fn (g &AnimationGraph) get(node AnimationNodeIndex) ?&AnimationGraphNode {
	if int(node) >= g.nodes.len {
		return none
	}
	return &g.nodes[int(node)]
}

// get_mut returns a node to change.
pub fn (mut g AnimationGraph) get_mut(node AnimationNodeIndex) ?&AnimationGraphNode {
	if int(node) >= g.nodes.len {
		return none
	}
	return &g.nodes[int(node)]
}

// add_target_to_mask_group puts a target in a mask group (0..63).
pub fn (mut g AnimationGraph) add_target_to_mask_group(target AnimationTargetId, group u32) {
	k := target.key()
	g.mask_groups[k] = (g.mask_groups[k] or { u64(0) }) | (u64(1) << group)
}

// AnimationGraphHandle is the player's graph (Bevy's component).
pub struct AnimationGraphHandle {
pub:
	handle asset.Handle[AnimationGraph]
}

// ThreadedAnimationSubgraph is the part of a graph that touches one
// target, in post-order (Bevy's).
pub struct ThreadedAnimationSubgraph {
pub mut:
	threaded_graph           []u32
	sorted_edge_list_offsets []u32
	sorted_edges             []u32
}

// ThreadedAnimationGraph is the cached evaluation order of a graph (Bevy's):
// the post-order node list (siblings in descending order, so the stack
// pops them ascending), the sorted children of each node, the masks with
// their parents' groups and one pruned subgraph per target.
pub struct ThreadedAnimationGraph {
pub mut:
	threaded_graph          []u32
	sorted_edge_list_ranges [][2]u32
	sorted_edges            []u32
	computed_masks          []u64
	clips                   []asset.AssetId[AnimationClip]
	subgraphs               map[u64]ThreadedAnimationSubgraph
}

// thread_graph builds the cached order of `g` with its target subgraphs.
pub fn thread_graph(g &AnimationGraph, clips &asset.Assets[AnimationClip]) ThreadedAnimationGraph {
	mut t := ThreadedAnimationGraph{}
	t.init(g)
	children := g.children()
	t.build_from(g, children, g.root, 0)
	t.rebuild_target_subgraphs(g, clips)
	return t
}

fn (g &AnimationGraph) children() [][]u32 {
	mut out := [][]u32{len: g.nodes.len}
	for e in g.edges {
		if int(e.from) < g.nodes.len && int(e.to) < g.nodes.len {
			out[e.from] << e.to
		}
	}
	return out
}

fn (mut t ThreadedAnimationGraph) init(g &AnimationGraph) {
	n := g.nodes.len
	t.threaded_graph = []u32{cap: n}
	t.sorted_edges = []u32{cap: g.edges.len}
	t.sorted_edge_list_ranges = [][2]u32{len: n}
	t.computed_masks = []u64{len: n}
	t.clips = []
	for node in g.nodes {
		if node.node_type == .clip && node.clip.id !in t.clips {
			t.clips << node.clip.id
		}
	}
}

fn (mut t ThreadedAnimationGraph) build_from(g &AnimationGraph, children [][]u32, node u32, parent_mask u64) {
	mask := parent_mask | g.nodes[node].mask
	t.computed_masks[node] = mask
	mut kids := children[node].clone()
	kids.sort()
	start := u32(t.sorted_edges.len)
	t.sorted_edge_list_ranges[node] = [start, start + u32(kids.len)]!
	t.sorted_edges << kids
	for i := kids.len - 1; i >= 0; i-- {
		t.build_from(g, children, kids[i], mask)
	}
	t.threaded_graph << node
}

fn (mut t ThreadedAnimationGraph) rebuild_target_subgraphs(g &AnimationGraph, clips &asset.Assets[AnimationClip]) {
	t.subgraphs = map[u64]ThreadedAnimationSubgraph{}
	mut seen := []asset.AssetId[AnimationClip]{}
	mut relevant := []bool{len: g.nodes.len}
	for node in g.nodes {
		if node.node_type != .clip || node.clip.id in seen {
			continue
		}
		seen << node.clip.id
		clip := clips.get(node.clip.id) or { continue }
		for _, tc in clip.curves {
			if tc.id.key() in t.subgraphs {
				continue
			}
			t.subgraphs[tc.id.key()] = t.create_target_subgraph(tc.id, g, clips, mut relevant)
		}
	}
}

fn (t &ThreadedAnimationGraph) create_target_subgraph(id AnimationTargetId, g &AnimationGraph, clips &asset.Assets[AnimationClip], mut relevant []bool) ThreadedAnimationSubgraph {
	for i in 0 .. relevant.len {
		relevant[i] = false
	}
	mut sub := ThreadedAnimationSubgraph{}
	for node in t.threaded_graph {
		n := g.nodes[node]
		mut add := false
		if n.node_type == .clip {
			if clip := clips.get(n.clip.id) {
				add = clip.is_relevant_to_target(id)
			}
		} else {
			r := t.sorted_edge_list_ranges[node]
			for i in r[0] .. r[1] {
				if relevant[t.sorted_edges[i]] {
					add = true
					break
				}
			}
		}
		if add {
			relevant[node] = true
			sub.threaded_graph << node
			start := u32(sub.sorted_edges.len)
			r := t.sorted_edge_list_ranges[node]
			for i in r[0] .. r[1] {
				dest := t.sorted_edges[i]
				if relevant[dest] {
					sub.sorted_edges << dest
				}
			}
			sub.sorted_edge_list_offsets << start
		}
	}
	return sub
}

// ThreadedAnimationGraphs caches the threaded graph of every graph asset
// (Bevy's resource), keyed by the graph's id bits.
pub struct ThreadedAnimationGraphs {
pub mut:
	threaded_graphs map[u64]ThreadedAnimationGraph
	// revisions of the graph and of its clips when it was threaded
	revisions map[u64][]u64
}

fn asset_key[A](id asset.AssetId[A]) u64 {
	if id.is_uuid() {
		mut h := u64(14695981039346656037)
		for c in id.uuid {
			h = (h ^ u64(c)) * 1099511628211
		}
		return h | (u64(1) << 63)
	}
	return id.index.to_bits()
}
