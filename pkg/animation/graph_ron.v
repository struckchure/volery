module animation

import strconv
import strings
import volery.pkg.asset
import volery.pkg.reflect

// parse_target_id reads a hyphenated UUID.
pub fn parse_target_id(s string) !AnimationTargetId {
	hex := s.replace('-', '')
	if hex.len != 32 {
		return error('animation: invalid AnimationTargetId `${s}`')
	}
	hi := strconv.parse_uint(hex[..16], 16, 64)!
	lo := strconv.parse_uint(hex[16..], 16, 64)!
	return AnimationTargetId{hi, lo}
}

fn ron_uint(v reflect.Value) !u64 {
	return u64(v.as_i64()!)
}

// parse_animation_graph reads Bevy's serialized graph (`.animgraph.ron`,
// `SerializedAnimationGraph`: petgraph's node and edge lists, the root and
// the mask groups). `load_clip` turns a clip's asset path into a handle.
pub fn parse_animation_graph(src string, load_clip fn (path string) asset.Handle[AnimationClip]) !AnimationGraph {
	root_value := reflect.parse_ron(src)!
	gv := root_value.field('graph') or { return error('animgraph: missing `graph`') }
	mut g := AnimationGraph{}
	nodes := gv.field('nodes') or { return error('animgraph: missing `graph.nodes`') }
	for nv in nodes.items {
		mut node := AnimationGraphNode{}
		if w := nv.field('weight') {
			node.weight = f32(w.as_f64()!)
		}
		if m := nv.field('mask') {
			node.mask = ron_uint(m)!
		}
		t := nv.field('node_type') or { return error('animgraph: node without `node_type`') }
		match t.name.trim_space() + t.text {
			'Blend' {
				node.node_type = .blend
			}
			'Add' {
				node.node_type = .add
			}
			'Clip' {
				if t.items.len != 1 || t.items[0].kind != .str {
					return error('animgraph: `Clip` needs an asset path')
				}
				node.node_type = .clip
				node.clip = load_clip(t.items[0].text)
			}
			else {
				return error('animgraph: unknown node type `${t.name}${t.text}`')
			}
		}
		g.nodes << node
	}
	if edges := gv.field('edges') {
		for ev in edges.items {
			// `Some((from, to, ()))`, or `None` for a hole
			if ev.kind == .ident {
				continue
			}
			inner := if ev.name == 'Some' && ev.items.len == 1 { ev.items[0] } else { ev }
			if inner.items.len < 2 {
				return error('animgraph: invalid edge')
			}
			g.edges << GraphEdge{u32(ron_uint(inner.items[0])!), u32(ron_uint(inner.items[1])!)}
		}
	}
	if r := root_value.field('root') {
		g.root = u32(ron_uint(r)!)
	}
	if mg := root_value.field('mask_groups') {
		for e in mg.entries {
			key := if e.key.kind == .str {
				e.key.text
			} else if e.key.items.len == 1 {
				e.key.items[0].text
			} else {
				return error('animgraph: invalid mask group key')
			}
			g.mask_groups[parse_target_id(key)!.key()] = ron_uint(e.value)!
		}
	}
	if int(g.root) >= g.nodes.len {
		return error('animgraph: root ${g.root} is not a node')
	}
	return g
}

// to_ron writes the graph as Bevy's `.animgraph.ron` (Bevy's
// `AnimationGraph::save`). `clip_path` gives each clip handle's asset
// path; a clip without one is Bevy's `NonPathHandleError`. Mask group
// keys are written from `mask_group_ids`, as the graph stores only their
// map keys.
pub fn (g &AnimationGraph) to_ron(clip_path fn (h asset.Handle[AnimationClip]) ?string, mask_group_ids []AnimationTargetId) !string {
	mut sb := strings.new_builder(512)
	sb.write_string('(\n    graph: (\n        nodes: [\n')
	for n in g.nodes {
		t := match n.node_type {
			.blend {
				'Blend'
			}
			.add {
				'Add'
			}
			.clip {
				p := clip_path(n.clip) or {
					return error('AnimationGraph contains a handle to an AnimationClip that does not correspond to an asset path')
				}
				'Clip("${p}")'
			}
		}
		sb.write_string('            (\n                node_type: ${t},\n                mask: ${n.mask},\n                weight: ${reflect.float32_text(n.weight)},\n            ),\n')
	}
	sb.write_string('        ],\n        node_holes: [],\n        edge_property: directed,\n        edges: [\n')
	for e in g.edges {
		sb.write_string('            Some((${e.from}, ${e.to}, ())),\n')
	}
	sb.write_string('        ],\n    ),\n    root: ${g.root},\n    mask_groups: {')
	mut first := true
	for id in mask_group_ids {
		mask := g.mask_groups[id.key()] or { continue }
		sb.write_string(if first { '\n' } else { '' })
		first = false
		sb.write_string('        "${id}": ${mask},\n')
	}
	sb.write_string(if first { '},\n)' } else { '    },\n)' })
	return sb.str()
}

// AnimationGraphLoaderSettings are the loader's (empty) settings.
pub struct AnimationGraphLoaderSettings {}

// AnimationGraphLoader loads `.animgraph` / `.animgraph.ron` files
// (Bevy's `AnimationGraphAssetLoader`); clips load as dependencies. A
// labelled clip path (`model.glb#Animation0`) resolves once its parent
// file has been loaded by the app.
pub struct AnimationGraphLoader {}

// extensions are Bevy's.
pub fn (l &AnimationGraphLoader) extensions() []string {
	return ['animgraph', 'animgraph.ron']
}

// load parses the graph.
pub fn (l &AnimationGraphLoader) load(bytes []u8, _ &AnimationGraphLoaderSettings, mut ctx asset.LoadContext) !AnimationGraph {
	mut c := unsafe { &ctx }
	return parse_animation_graph(bytes.bytestr(), fn [mut c] (path string) asset.Handle[AnimationClip] {
		return c.load[AnimationClip](path)
	})
}
