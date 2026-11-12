module ecs

// Schedule graphs (Bevy's schedule/graph): a directed graph over node ids,
// a DAG wrapper with a cached topological sort, Tarjan's strongly
// connected components for cycle reports, and the analyses the schedule
// builder uses (reachability, transitive edges, set grouping and
// flattening). Node ids are `u64`: the schedule encodes systems and sets
// with `node_system` / `node_set`.

// node_system returns the graph node of system `i`.
pub fn node_system(i int) u64 {
	return u64(i)
}

// node_set returns the graph node of set `i`.
pub fn node_set(i int) u64 {
	return (u64(1) << 32) | u64(i)
}

// node_is_set reports whether a node is a set.
pub fn node_is_set(n u64) bool {
	return n >> 32 == 1
}

// node_index returns a node's system or set index.
pub fn node_index(n u64) int {
	return int(n & 0xffff_ffff)
}

// DiGraph is a directed graph that keeps nodes and each node's neighbors
// in insertion order (Bevy's `DiGraph`); removing a node swaps the last
// node into its place.
pub struct DiGraph {
mut:
	nodes []u64
	index map[u64]int
	outs  [][]u64
	ins   [][]u64
}

// add_node adds `n` if it is not already present.
pub fn (mut g DiGraph) add_node(n u64) {
	if n in g.index {
		return
	}
	g.index[n] = g.nodes.len
	g.nodes << n
	g.outs << []u64{}
	g.ins << []u64{}
}

// add_edge adds `a -> b`, adding the nodes as needed.
pub fn (mut g DiGraph) add_edge(a u64, b u64) {
	g.add_node(a)
	g.add_node(b)
	ia := g.index[a]
	if b !in g.outs[ia] {
		g.outs[ia] << b
		g.ins[g.index[b]] << a
	}
}

// remove_edge removes `a -> b`.
pub fn (mut g DiGraph) remove_edge(a u64, b u64) {
	ia := g.index[a] or { return }
	ib := g.index[b] or { return }
	g.outs[ia] = g.outs[ia].filter(it != b)
	g.ins[ib] = g.ins[ib].filter(it != a)
}

// remove_node removes `n` and its edges, moving the last node into its
// place.
pub fn (mut g DiGraph) remove_node(n u64) {
	i := g.index[n] or { return }
	for o in g.outs[i].clone() {
		g.remove_edge(n, o)
	}
	for p in g.ins[i].clone() {
		g.remove_edge(p, n)
	}
	last := g.nodes.len - 1
	if i != last {
		moved := g.nodes[last]
		g.nodes[i] = moved
		g.outs[i] = g.outs[last]
		g.ins[i] = g.ins[last]
		g.index[moved] = i
	}
	g.nodes.delete_last()
	g.outs.delete_last()
	g.ins.delete_last()
	g.index.delete(n)
}

// nodes returns the nodes in order.
pub fn (g &DiGraph) nodes() []u64 {
	return g.nodes
}

// contains_node reports whether `n` is in the graph.
pub fn (g &DiGraph) contains_node(n u64) bool {
	return n in g.index
}

// contains_edge reports whether `a -> b` is in the graph.
pub fn (g &DiGraph) contains_edge(a u64, b u64) bool {
	i := g.index[a] or { return false }
	return b in g.outs[i]
}

// neighbors returns the targets of `n`'s outgoing edges, in order.
pub fn (g &DiGraph) neighbors(n u64) []u64 {
	i := g.index[n] or { return []u64{} }
	return g.outs[i]
}

// incoming returns the sources of `n`'s incoming edges, in order.
pub fn (g &DiGraph) incoming(n u64) []u64 {
	i := g.index[n] or { return []u64{} }
	return g.ins[i]
}

// edge_count returns the number of edges.
pub fn (g &DiGraph) edge_count() int {
	mut n := 0
	for o in g.outs {
		n += o.len
	}
	return n
}

// iter_sccs returns the strongly connected components (Tarjan), in the
// order Bevy's iterator yields them: reverse topological order, nodes
// visited in insertion order.
pub fn (g &DiGraph) iter_sccs() [][]u64 {
	n := g.nodes.len
	mut index := []int{len: n, init: -1}
	mut low := []int{len: n}
	mut on_stack := []bool{len: n}
	mut stack := []int{}
	mut out := [][]u64{}
	mut counter := 0
	for start in 0 .. n {
		if index[start] >= 0 {
			continue
		}
		// Iterative DFS: (node, next neighbor position).
		mut work := [[start, 0]]
		index[start] = counter
		low[start] = counter
		counter++
		stack << start
		on_stack[start] = true
		for work.len > 0 {
			v := work.last()[0]
			pos := work.last()[1]
			if pos < g.outs[v].len {
				work[work.len - 1][1]++
				w := g.index[g.outs[v][pos]]
				if index[w] < 0 {
					index[w] = counter
					low[w] = counter
					counter++
					stack << w
					on_stack[w] = true
					work << [w, 0]
				} else if on_stack[w] && index[w] < low[v] {
					low[v] = index[w]
				}
				continue
			}
			work.delete_last()
			if work.len > 0 {
				p := work.last()[0]
				if low[v] < low[p] {
					low[p] = low[v]
				}
			}
			if low[v] == index[v] {
				mut comp := []u64{}
				for {
					w := stack.pop()
					on_stack[w] = false
					comp << g.nodes[w]
					if w == v {
						break
					}
				}
				out << comp
			}
		}
	}
	return out
}

// ToposortError is a cycle found while sorting: the nodes of each strongly
// connected component of size > 1, or the node of a self-loop.
pub struct ToposortError {
	Error
pub:
	is_loop bool // a node depends on itself
	cycles  [][]u64
}

// msg names the problem.
pub fn (e ToposortError) msg() string {
	return if e.is_loop { 'loop' } else { 'cycle' }
}

// toposort sorts the graph: Kahn's algorithm, ties broken by insertion
// order so the result is deterministic. A self-edge is a loop error; any
// other cycle is a cycle error listing its components.
pub fn (g &DiGraph) toposort() ![]u64 {
	for i, n in g.nodes {
		if n in g.outs[i] {
			return ToposortError{
				is_loop: true
				cycles:  [[n]]
			}
		}
	}
	mut indeg := []int{len: g.nodes.len}
	for i in 0 .. g.nodes.len {
		indeg[i] = g.ins[i].len
	}
	// Ready nodes, lowest insertion index first.
	mut ready := []int{}
	for i in 0 .. g.nodes.len {
		if indeg[i] == 0 {
			ready << i
		}
	}
	mut out := []u64{cap: g.nodes.len}
	for ready.len > 0 {
		mut best := 0
		for k in 1 .. ready.len {
			if ready[k] < ready[best] {
				best = k
			}
		}
		i := ready[best]
		ready.delete(best)
		out << g.nodes[i]
		for t in g.outs[i] {
			ti := g.index[t]
			indeg[ti]--
			if indeg[ti] == 0 {
				ready << ti
			}
		}
	}
	if out.len < g.nodes.len {
		return ToposortError{
			cycles: g.iter_sccs().filter(it.len > 1)
		}
	}
	return out
}

// Dag is a graph expected to stay acyclic, with its topological order
// cached until the graph changes (Bevy's `Dag`).
pub struct Dag {
mut:
	graph DiGraph
	topo  []u64
	dirty bool = true
}

// add_node adds a node and marks the order stale.
pub fn (mut d Dag) add_node(n u64) {
	d.graph.add_node(n)
	d.dirty = true
}

// add_edge adds an edge and marks the order stale.
pub fn (mut d Dag) add_edge(a u64, b u64) {
	d.graph.add_edge(a, b)
	d.dirty = true
}

// graph returns the graph.
pub fn (d &Dag) graph() &DiGraph {
	return &d.graph
}

// graph_mut returns the graph for changing; the order becomes stale.
pub fn (mut d Dag) graph_mut() &DiGraph {
	d.dirty = true
	return &d.graph
}

// is_dirty reports whether the cached order is stale.
pub fn (d &Dag) is_dirty() bool {
	return d.dirty
}

// toposort returns the topological order, recomputing it when stale.
pub fn (mut d Dag) toposort() ![]u64 {
	if d.dirty {
		d.topo = d.graph.toposort()!
		d.dirty = false
	}
	return d.topo
}

// get_toposort returns the cached order, or none when it is stale.
pub fn (d &Dag) get_toposort() ?[]u64 {
	if d.dirty {
		return none
	}
	return d.topo
}

// DagAnalysis holds a DAG's reachability (Bevy's `DagAnalysis`).
pub struct DagAnalysis {
pub:
	topo []u64
	// reachable[i][j]: topo[j] is reachable from topo[i] (i < j).
	reachable [][]bool
	// transitive_edges are edges implied by longer paths.
	transitive_edges [][2]u64
}

// analyze computes reachability and the transitive (redundant) edges.
pub fn (mut d Dag) analyze() !DagAnalysis {
	topo := d.toposort()!
	n := topo.len
	mut pos := map[u64]int{}
	for i, t in topo {
		pos[t] = i
	}
	mut reach := [][]bool{len: n, init: []bool{len: n}}
	for i := n - 1; i >= 0; i-- {
		for t in d.graph.neighbors(topo[i]) {
			j := pos[t]
			reach[i][j] = true
			for k in 0 .. n {
				if reach[j][k] {
					reach[i][k] = true
				}
			}
		}
	}
	mut transitive := [][2]u64{}
	for i in 0 .. n {
		for t in d.graph.neighbors(topo[i]) {
			j := pos[t]
			// Redundant if some other neighbor reaches the target.
			for t2 in d.graph.neighbors(topo[i]) {
				k := pos[t2]
				if k != j && reach[k][j] {
					transitive << [topo[i], t]!
					break
				}
			}
		}
	}
	return DagAnalysis{
		topo:             topo
		reachable:        reach
		transitive_edges: transitive
	}
}

fn (a &DagAnalysis) pos(n u64) ?int {
	i := a.topo.index(n)
	if i < 0 {
		return none
	}
	return i
}

// is_reachable reports whether `b` is reachable from `a`.
pub fn (a &DagAnalysis) is_reachable(x u64, y u64) bool {
	i := a.pos(x) or { return false }
	j := a.pos(y) or { return false }
	return a.reachable[i][j]
}

// connected reports whether `b` is reachable from `a` (Bevy's
// `connected` set).
pub fn (a &DagAnalysis) connected(x u64, y u64) bool {
	return a.is_reachable(x, y)
}

// is_transitive_edge reports whether `x -> y` is implied by a longer path.
pub fn (a &DagAnalysis) is_transitive_edge(x u64, y u64) bool {
	return a.transitive_edges.any(it[0] == x && it[1] == y)
}

// check_for_redundant_edges fails when some edge is transitive.
pub fn (a &DagAnalysis) check_for_redundant_edges() ! {
	if a.transitive_edges.len > 0 {
		return error('redundant edges: ${a.transitive_edges}')
	}
}

// check_for_cross_dependencies fails when a pair of nodes connected in
// `a` is also connected in `other` (a dependency between a set and its own
// member: Bevy's `CrossDependency`).
pub fn (a &DagAnalysis) check_for_cross_dependencies(other &DagAnalysis) ! {
	for i, x in a.topo {
		for j, y in a.topo {
			if a.reachable[i][j] && (other.is_reachable(x, y) || other.is_reachable(y, x)) {
				return error('cross dependency between ${x} and ${y}')
			}
		}
	}
}

// remove_redundant_edges removes the transitive edges.
pub fn (mut d Dag) remove_redundant_edges(a &DagAnalysis) {
	for e in a.transitive_edges {
		d.graph.remove_edge(e[0], e[1])
	}
	d.dirty = true
}

// group_by_key maps each node `is_key` accepts to the non-key nodes it
// reaches, directly or through other key nodes (Bevy's `group_by_key`: a
// set's systems, through nested sets).
pub fn (mut d Dag) group_by_key(is_key fn (u64) bool) !map[u64][]u64 {
	topo := d.toposort()!
	mut groups := map[u64][]u64{}
	for i := topo.len - 1; i >= 0; i-- {
		k := topo[i]
		if !is_key(k) {
			continue
		}
		mut members := []u64{}
		for t in d.graph.neighbors(k) {
			if is_key(t) {
				for m in groups[t] {
					if m !in members {
						members << m
					}
				}
			} else if t !in members {
				members << t
			}
		}
		groups[k] = members
	}
	return groups
}

// flatten_groups replaces each key node of `g` by its members: an edge into or
// out of a key becomes edges into or out of each member, and key nodes are
// dropped (Bevy's `flatten`).
pub fn flatten_groups(g &DiGraph, groups map[u64][]u64, is_key fn (u64) bool) DiGraph {
	mut out := DiGraph{}
	for n in g.nodes {
		if !is_key(n) {
			out.add_node(n)
		}
	}
	for a in g.nodes {
		for b in g.neighbors(a) {
			froms := if is_key(a) { groups[a] or { []u64{} } } else { [a] }
			tos := if is_key(b) { groups[b] or { []u64{} } } else { [b] }
			for x in froms {
				for y in tos {
					out.add_edge(x, y)
				}
			}
		}
	}
	return out
}

// check_for_overlapping_groups fails when two ordered (reachable) key nodes
// share a member (Bevy's `SetsHaveOrderButIntersect`).
pub fn (a &DagAnalysis) check_for_overlapping_groups(groups map[u64][]u64) ! {
	keys := groups.keys()
	for x in keys {
		for y in keys {
			if x != y && a.is_reachable(x, y) {
				for m in groups[x] {
					if m in groups[y] {
						return error('sets ${x} and ${y} are ordered but share ${m}')
					}
				}
			}
		}
	}
}
