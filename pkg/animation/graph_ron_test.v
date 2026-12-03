module animation

import volery.pkg.asset

// Bevy's assets/animation_graphs/Fox.animgraph.ron.
const fox_graph = '(
    graph: (
        nodes: [
            (
                node_type: Blend,
                mask: 0,
                weight: 1.0,
            ),
            (
                node_type: Blend,
                mask: 0,
                weight: 0.5,
            ),
            (
                node_type: Clip("models/animated/Fox.glb#Animation0"),
                mask: 0,
                weight: 1.0,
            ),
            (
                node_type: Clip("models/animated/Fox.glb#Animation1"),
                mask: 0,
                weight: 1.0,
            ),
            (
                node_type: Clip("models/animated/Fox.glb#Animation2"),
                mask: 0,
                weight: 1.0,
            ),
        ],
        node_holes: [],
        edge_property: directed,
        edges: [
            Some((0, 1, ())),
            Some((0, 2, ())),
            Some((1, 3, ())),
            Some((1, 4, ())),
        ],
    ),
    root: 0,
    mask_groups: {},
)'

struct PathLog {
mut:
	m map[string]int
}

fn test_parse_bevy_fox_animgraph() {
	mut paths := &PathLog{}
	g := parse_animation_graph(fox_graph, fn [mut paths] (p string) asset.Handle[AnimationClip] {
		i := paths.m.len + 1
		paths.m[p] = i
		return asset.Handle[AnimationClip]{asset.AssetId[AnimationClip]{
			index: asset.AssetIndex{0, u32(i)}
		}}
	})!
	assert g.nodes.len == 5
	assert g.nodes[1].weight == 0.5 && g.nodes[1].node_type == .blend
	assert g.nodes[4].node_type == .clip && g.nodes[4].clip.id.index.index == 3
	assert g.edges == [GraphEdge{0, 1}, GraphEdge{0, 2}, GraphEdge{1, 3}, GraphEdge{1, 4}]
	assert paths.m['models/animated/Fox.glb#Animation2'] == 3
	clips := asset.Assets.new[AnimationClip]()
	t := thread_graph(g, clips)
	assert t.threaded_graph == [u32(2), 4, 3, 1, 0]
}

fn test_animgraph_round_trip_with_mask_groups() {
	mut g := AnimationGraph.new()
	h := asset.Handle[AnimationClip]{asset.AssetId[AnimationClip]{
		index: asset.AssetIndex{0, 7}
	}}
	n := g.add_clip_with_mask(h, 0b10, 0.25, g.root)
	g.add_additive_blend(1.0, n)
	id := target_id_from_name('bone')
	g.add_target_to_mask_group(id, 1)
	src := g.to_ron(fn (h asset.Handle[AnimationClip]) ?string {
		return 'clips/x.glb#Animation0'
	}, [id])!
	back := parse_animation_graph(src, fn [h] (p string) asset.Handle[AnimationClip] {
		assert p == 'clips/x.glb#Animation0'
		return h
	})!
	assert back.nodes.len == 3 && back.nodes[1].mask == 0b10 && back.nodes[1].weight == 0.25
	assert back.nodes[2].node_type == .add
	assert back.edges == g.edges
	assert back.mask_groups[id.key()] == 0b10
	assert parse_target_id(id.str())! == id
	if _ := g.to_ron(fn (h asset.Handle[AnimationClip]) ?string {
		return none
	}, []) {
		assert false
	}
}
