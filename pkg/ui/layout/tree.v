module layout

// The node tree and the layout driver, ported from Taffy 0.14 `tree/taffy_tree.rs`
// and `compute/mod.rs` (https://github.com/DioxusLabs/taffy, MIT).
//
// Taffy's trait-based tree (`LayoutPartialTree`, `CacheTree`, `RoundTree`) and its
// slotmap are replaced by a concrete arena: `LayoutTree` owns every node in one
// array and the algorithms are its methods. `NodeId` packs the arena index (low
// 32 bits) with a generation (high 32 bits) so stale ids are detected.

// NodeId identifies a node in a `LayoutTree`.
pub type NodeId = u64

@[inline]
fn (id NodeId) index() int {
	return int(u32(id))
}

@[inline]
fn (id NodeId) generation() u32 {
	return u32(id >> 32)
}

@[inline]
fn make_node_id(index int, generation u32) NodeId {
	return NodeId((u64(generation) << 32) | u64(u32(index)))
}

// MeasureFunction lays out a leaf node (a node without children), typically by
// calling `compute_leaf_layout` with a content measurement.
pub type MeasureFunction = fn (inputs LayoutInput, node NodeId, style &Style) LayoutOutput

struct NodeData {
mut:
	style            Style
	unrounded_layout Layout
	final_layout     Layout
	has_context      bool
	cache            Cache
	children         []NodeId
	parent           NodeId
	has_parent       bool
	alive            bool
	generation       u32
}

// LayoutTree is an arena of layout nodes (Taffy's `TaffyTree` without node
// contexts; see `TaffyTree[C]`).
pub struct LayoutTree {
mut:
	nodes        []NodeData
	free         []int
	count        int
	use_rounding bool            = true
	measure      MeasureFunction = default_measure
	// measure_data and measure_with_data, when set, replace `measure`: the
	// measurement's data and a plain function, without a closure.
	measure_data      voidptr
	measure_with_data ?MeasureDataFunction
}

// MeasureDataFunction is a `MeasureFunction` taking its data as an argument.
pub type MeasureDataFunction = fn (data voidptr, inputs LayoutInput, node NodeId, style &Style) LayoutOutput

fn default_measure(inputs LayoutInput, _ NodeId, style &Style) LayoutOutput {
	return compute_leaf_layout(inputs, style, fn (known Size, available AvailableSize) Size {
		return size_zero
	})
}

// new_layout_tree creates an empty tree with rounding enabled.
pub fn new_layout_tree() LayoutTree {
	return LayoutTree{}
}

@[inline]
fn (t &LayoutTree) valid(id NodeId) bool {
	i := id.index()
	return i >= 0 && i < t.nodes.len && t.nodes[i].alive && t.nodes[i].generation == id.generation()
}

fn (t &LayoutTree) check(id NodeId) ! {
	if !t.valid(id) {
		return error('layout: node ${id} is not in the tree')
	}
}

// enable_rounding makes `layout` return pixel-rounded layouts.
pub fn (mut t LayoutTree) enable_rounding() {
	t.use_rounding = true
}

// disable_rounding makes `layout` return unrounded layouts.
pub fn (mut t LayoutTree) disable_rounding() {
	t.use_rounding = false
}

// new_leaf adds a node without children.
pub fn (mut t LayoutTree) new_leaf(style Style) NodeId {
	t.count++
	if t.free.len > 0 {
		i := t.free.pop()
		gen := t.nodes[i].generation + 1
		t.nodes[i] = NodeData{
			style:      style
			alive:      true
			generation: gen
		}
		return make_node_id(i, gen)
	}
	t.nodes << NodeData{
		style: style
		alive: true
	}
	return make_node_id(t.nodes.len - 1, 0)
}

// new_with_children adds a node with the given children.
pub fn (mut t LayoutTree) new_with_children(style Style, children []NodeId) !NodeId {
	for c in children {
		t.check(c)!
	}
	id := t.new_leaf(style)
	for c in children {
		t.nodes[c.index()].parent = id
		t.nodes[c.index()].has_parent = true
	}
	t.nodes[id.index()].children = children.clone()
	return id
}

// clear removes every node.
pub fn (mut t LayoutTree) clear() {
	t.nodes.clear()
	t.free.clear()
	t.count = 0
}

// remove deletes a node, detaching it from its parent and its children from it.
pub fn (mut t LayoutTree) remove(node NodeId) !NodeId {
	t.check(node)!
	i := node.index()
	if t.nodes[i].has_parent {
		p := t.nodes[i].parent
		if t.valid(p) {
			pi := p.index()
			t.nodes[pi].children = t.nodes[pi].children.filter(it != node)
			t.mark_dirty(p)!
		}
	}
	for c in t.nodes[i].children {
		if t.valid(c) {
			t.nodes[c.index()].has_parent = false
		}
	}
	gen := t.nodes[i].generation
	t.nodes[i] = NodeData{
		generation: gen
	}
	t.free << i
	t.count--
	return node
}

// add_child appends `child` to `parent`'s children.
pub fn (mut t LayoutTree) add_child(parent NodeId, child NodeId) ! {
	t.check(parent)!
	t.check(child)!
	t.nodes[child.index()].parent = parent
	t.nodes[child.index()].has_parent = true
	t.nodes[parent.index()].children << child
	t.mark_dirty(parent)!
}

// insert_child_at_index inserts `child` among `parent`'s children.
pub fn (mut t LayoutTree) insert_child_at_index(parent NodeId, child_index int, child NodeId) ! {
	t.check(parent)!
	t.check(child)!
	count := t.nodes[parent.index()].children.len
	if child_index > count {
		return error('layout: child index ${child_index} out of bounds (${count} children)')
	}
	t.nodes[child.index()].parent = parent
	t.nodes[child.index()].has_parent = true
	t.nodes[parent.index()].children.insert(child_index, child)
	t.mark_dirty(parent)!
}

// set_children replaces `parent`'s children, detaching them from previous parents.
pub fn (mut t LayoutTree) set_children(parent NodeId, children []NodeId) ! {
	t.check(parent)!
	for c in children {
		t.check(c)!
	}
	for c in t.nodes[parent.index()].children {
		if t.valid(c) {
			t.nodes[c.index()].has_parent = false
		}
	}
	for c in children {
		ci := c.index()
		if t.nodes[ci].has_parent {
			t.remove_child(t.nodes[ci].parent, c)!
		}
		t.nodes[ci].parent = parent
		t.nodes[ci].has_parent = true
	}
	t.nodes[parent.index()].children = children.clone()
	t.mark_dirty(parent)!
}

// remove_child detaches `child` from `parent`.
pub fn (mut t LayoutTree) remove_child(parent NodeId, child NodeId) !NodeId {
	t.check(parent)!
	idx := t.nodes[parent.index()].children.index(child)
	if idx < 0 {
		return error('layout: node ${child} is not a child of ${parent}')
	}
	return t.remove_child_at_index(parent, idx)
}

// remove_child_at_index detaches the child at `child_index`.
pub fn (mut t LayoutTree) remove_child_at_index(parent NodeId, child_index int) !NodeId {
	t.check(parent)!
	pi := parent.index()
	count := t.nodes[pi].children.len
	if child_index < 0 || child_index >= count {
		return error('layout: child index ${child_index} out of bounds (${count} children)')
	}
	child := t.nodes[pi].children[child_index]
	t.nodes[pi].children.delete(child_index)
	if t.valid(child) {
		t.nodes[child.index()].has_parent = false
	}
	t.mark_dirty(parent)!
	return child
}

// child_at_index returns the child at `child_index`.
pub fn (t &LayoutTree) child_at_index(parent NodeId, child_index int) !NodeId {
	t.check(parent)!
	ch := t.nodes[parent.index()].children
	if child_index < 0 || child_index >= ch.len {
		return error('layout: child index ${child_index} out of bounds (${ch.len} children)')
	}
	return ch[child_index]
}

// total_node_count is the number of nodes in the tree.
pub fn (t &LayoutTree) total_node_count() int {
	return t.count
}

// child_count is the number of children of `node`.
pub fn (t &LayoutTree) child_count(node NodeId) int {
	if !t.valid(node) {
		return 0
	}
	return t.nodes[node.index()].children.len
}

// parent returns `node`'s parent, if any.
pub fn (t &LayoutTree) parent(node NodeId) ?NodeId {
	if !t.valid(node) || !t.nodes[node.index()].has_parent {
		return none
	}
	return t.nodes[node.index()].parent
}

// children returns a copy of `node`'s children.
pub fn (t &LayoutTree) children(node NodeId) ![]NodeId {
	t.check(node)!
	return t.nodes[node.index()].children.clone()
}

// set_style replaces `node`'s style and marks it dirty.
pub fn (mut t LayoutTree) set_style(node NodeId, style Style) ! {
	t.check(node)!
	t.nodes[node.index()].style = style
	t.mark_dirty(node)!
}

// style returns `node`'s style.
pub fn (t &LayoutTree) style(node NodeId) !Style {
	t.check(node)!
	return t.nodes[node.index()].style
}

// layout returns `node`'s final layout (rounded when rounding is enabled).
pub fn (t &LayoutTree) layout(node NodeId) !Layout {
	t.check(node)!
	n := &t.nodes[node.index()]
	return if t.use_rounding { n.final_layout } else { n.unrounded_layout }
}

// unrounded_layout returns `node`'s layout before rounding.
pub fn (t &LayoutTree) unrounded_layout(node NodeId) !Layout {
	t.check(node)!
	return t.nodes[node.index()].unrounded_layout
}

// mark_dirty clears the cache of `node` and its ancestors.
pub fn (mut t LayoutTree) mark_dirty(node NodeId) ! {
	t.check(node)!
	mut cur := node
	for {
		i := cur.index()
		if !t.nodes[i].cache.clear() {
			return
		}
		if !t.nodes[i].has_parent || !t.valid(t.nodes[i].parent) {
			return
		}
		cur = t.nodes[i].parent
	}
}

// dirty reports whether `node` has no cached layout.
pub fn (t &LayoutTree) dirty(node NodeId) !bool {
	t.check(node)!
	return t.nodes[node.index()].cache.is_empty
}

// set_has_context records whether `node` has a measure context (and marks it dirty).
pub fn (mut t LayoutTree) set_has_context(node NodeId, has bool) ! {
	t.check(node)!
	t.nodes[node.index()].has_context = has
	t.mark_dirty(node)!
}

// has_context reports whether `node` has a measure context.
pub fn (t &LayoutTree) has_context(node NodeId) bool {
	return t.valid(node) && t.nodes[node.index()].has_context
}

// compute_layout_with_measure lays out the tree rooted at `root` in
// `available_space`, measuring leaves with `measure`.
pub fn (mut t LayoutTree) compute_layout_with_measure(root NodeId, available_space AvailableSize, measure MeasureFunction) ! {
	t.check(root)!
	t.measure = measure
	t.compute_root_layout(root, available_space)
	if t.use_rounding {
		t.round_layout(root, 0, 0)
	}
	t.measure = default_measure
}

// compute_layout_with_measure_data is `compute_layout_with_measure` with the
// measurement as `data` and a plain function `f`.
pub fn (mut t LayoutTree) compute_layout_with_measure_data(root NodeId, available_space AvailableSize, data voidptr, f MeasureDataFunction) ! {
	t.check(root)!
	t.measure_data = data
	t.measure_with_data = f
	defer {
		t.measure_with_data = none
		t.measure_data = unsafe { nil }
		// Also keeps `default_measure` referenced from code: the pinned V's
		// dead-code pass misses a function used only as a field default.
		t.measure = default_measure
	}
	t.compute_root_layout(root, available_space)
	if t.use_rounding {
		t.round_layout(root, 0, 0)
	}
}

// compute_layout lays out the tree with every leaf measured as empty.
pub fn (mut t LayoutTree) compute_layout(root NodeId, available_space AvailableSize) ! {
	t.compute_layout_with_measure(root, available_space, default_measure)!
}

// Layout driver ---------------------------------------------------------------

@[inline]
fn (mut t LayoutTree) set_unrounded_layout(node NodeId, l Layout) {
	t.nodes[node.index()].unrounded_layout = l
}

// compute_child_layout is Taffy's `LayoutPartialTree::compute_child_layout`.
@[inline]
fn (mut t LayoutTree) compute_child_layout(node NodeId, inputs LayoutInput) LayoutOutput {
	return t.compute_node_layout(node, inputs, false)
}

// compute_node_layout dispatches on display mode through the cache.
// `in_parent_bfc` is set when a block child joins its parent's block formatting
// context (Taffy passes the parent's `BlockContext`).
fn (mut t LayoutTree) compute_node_layout(node NodeId, inputs LayoutInput, in_parent_bfc bool) LayoutOutput {
	if inputs.run_mode == .perform_hidden_layout {
		return t.compute_hidden_layout(node)
	}
	i := node.index()
	if cached := t.nodes[i].cache.get(&inputs) {
		return cached
	}
	display := t.nodes[i].style.display
	has_children := t.nodes[i].children.len > 0
	out := if display == .none {
		t.compute_hidden_layout(node)
	} else if !has_children {
		if f := t.measure_with_data {
			f(t.measure_data, inputs, node, &t.nodes[i].style)
		} else {
			t.measure(inputs, node, &t.nodes[i].style)
		}
	} else {
		match display {
			.block { t.compute_block_layout(node, inputs, in_parent_bfc) }
			.flow_root { t.compute_block_layout(node, inputs, false) }
			.flex { t.compute_flexbox_layout(node, inputs) }
			.grid { t.compute_grid_layout(node, inputs) }
			.none { layout_output_hidden }
		}
	}
	t.nodes[i].cache.store(&inputs, out)
	return out
}

@[inline]
fn (mut t LayoutTree) measure_child_size(node NodeId, known_dimensions Size, parent_size Size, available_space AvailableSize, sizing_mode SizingMode, axis AbsoluteAxis, vertical_margins_are_collapsible LineBool) f32 {
	return t.compute_child_layout(node, LayoutInput{
		known_dimensions:                 known_dimensions
		parent_size:                      parent_size
		available_space:                  available_space
		sizing_mode:                      sizing_mode
		axis:                             requested_axis(axis)
		run_mode:                         .compute_size
		vertical_margins_are_collapsible: vertical_margins_are_collapsible
	}).size.get_abs(axis)
}

@[inline]
fn (mut t LayoutTree) measure_child_size_both(node NodeId, known_dimensions Size, parent_size Size, available_space AvailableSize, sizing_mode SizingMode, vertical_margins_are_collapsible LineBool) Size {
	return t.compute_child_layout(node, LayoutInput{
		known_dimensions:                 known_dimensions
		parent_size:                      parent_size
		available_space:                  available_space
		sizing_mode:                      sizing_mode
		axis:                             .both
		run_mode:                         .compute_size
		vertical_margins_are_collapsible: vertical_margins_are_collapsible
	}).size
}

@[inline]
fn (mut t LayoutTree) perform_child_layout(node NodeId, known_dimensions Size, parent_size Size, available_space AvailableSize, sizing_mode SizingMode, vertical_margins_are_collapsible LineBool) LayoutOutput {
	return t.compute_child_layout(node, LayoutInput{
		known_dimensions:                 known_dimensions
		parent_size:                      parent_size
		available_space:                  available_space
		sizing_mode:                      sizing_mode
		axis:                             .both
		run_mode:                         .perform_layout
		vertical_margins_are_collapsible: vertical_margins_are_collapsible
	})
}

// compute_hidden_layout zeroes the layout of `node` and its descendants.
fn (mut t LayoutTree) compute_hidden_layout(node NodeId) LayoutOutput {
	i := node.index()
	t.nodes[i].cache.clear()
	t.nodes[i].unrounded_layout = layout_with_order(0)
	for k in 0 .. t.nodes[i].children.len {
		t.compute_child_layout(t.nodes[i].children[k], layout_input_hidden)
	}
	return layout_output_hidden
}

// compute_root_layout is Taffy's `compute_root_layout`.
fn (mut t LayoutTree) compute_root_layout(root NodeId, available_space AvailableSize) {
	mut known_dimensions := size_none
	style := &t.nodes[root.index()].style
	if style.is_block() {
		parent_size := available_space.into_options()
		aspect_ratio := style.aspect_ratio
		margin := style.margin.resolve_or_zero(parent_size.width)
		padding := style.padding.resolve_or_zero(parent_size.width)
		border := style.border.resolve_or_zero(parent_size.width)
		padding_border_size := (padding + border).sum_axes()
		adjust := box_sizing_adjustment(style.box_sizing, padding_border_size)
		min_size := style.min_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
		max_size := style.max_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
		clamped_style_size := style.size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust).maybe_clamp(min_size,
			max_size)
		min_max_definite_size := min_max_definite(min_size, max_size)
		available_space_based_size := Size{maybe_sub(available_space.width.into_option(),
			margin.horizontal_axis_sum()), none_f32}
		known_dimensions = known_dimensions.or(min_max_definite_size).or(clamped_style_size).or(available_space_based_size).maybe_max(padding_border_size)
	}
	output := t.perform_child_layout(root, known_dimensions, available_space.into_options(),
		available_space, .inherent_size, line_false)
	s := &t.nodes[root.index()].style
	avail_width := available_space.width.into_option()
	padding := s.padding.resolve_or_zero(avail_width)
	border := s.border.resolve_or_zero(avail_width)
	margin := s.margin.resolve_or_zero(avail_width)
	scrollbar_size := Size{
		width:  if s.overflow.y == .scroll { s.scrollbar_width } else { f32(0) }
		height: if s.overflow.x == .scroll { s.scrollbar_width } else { f32(0) }
	}
	location := Point{
		x: if s.direction.is_rtl() && is_some(avail_width) {
			avail_width - output.size.width
		} else {
			f32(0)
		}
		y: 0
	}
	t.set_unrounded_layout(root, Layout{
		order:                    0
		location:                 location
		size:                     output.size
		scrollable_overflow_rect: output.scrollable_overflow_rect
		scrollbar_size:           scrollbar_size
		padding:                  padding
		border:                   border
		margin:                   margin
	})
}

// min_max_definite is the size in each axis where max <= min (min wins).
@[inline]
fn min_max_definite(min_size Size, max_size Size) Size {
	return Size{
		width:  if is_some(min_size.width) && is_some(max_size.width)
			&& max_size.width <= min_size.width {
			min_size.width
		} else {
			none_f32
		}
		height: if is_some(min_size.height) && is_some(max_size.height)
			&& max_size.height <= min_size.height {
			min_size.height
		} else {
			none_f32
		}
	}
}

// round_layout is Taffy's `round_layout`: rounds cumulative edges so that no gaps
// appear, reading unrounded layouts and writing final layouts.
fn (mut t LayoutTree) round_layout(node NodeId, cumulative_x_in f32, cumulative_y_in f32) {
	i := node.index()
	u := t.nodes[i].unrounded_layout
	mut l := u
	cx := cumulative_x_in + u.location.x
	cy := cumulative_y_in + u.location.y
	l.location.x = round_f32(u.location.x)
	l.location.y = round_f32(u.location.y)
	l.size.width = round_f32(cx + u.size.width) - round_f32(cx)
	l.size.height = round_f32(cy + u.size.height) - round_f32(cy)
	l.scrollbar_size.width = round_f32(u.scrollbar_size.width)
	l.scrollbar_size.height = round_f32(u.scrollbar_size.height)
	l.border.left = round_f32(cx + u.border.left) - round_f32(cx)
	l.border.right = round_f32(cx + u.size.width) - round_f32(cx + u.size.width - u.border.right)
	l.border.top = round_f32(cy + u.border.top) - round_f32(cy)
	l.border.bottom = round_f32(cy + u.size.height) - round_f32(cy + u.size.height - u.border.bottom)
	l.padding.left = round_f32(cx + u.padding.left) - round_f32(cx)
	l.padding.right = round_f32(cx + u.size.width) - round_f32(cx + u.size.width - u.padding.right)
	l.padding.top = round_f32(cy + u.padding.top) - round_f32(cy)
	l.padding.bottom = round_f32(cy + u.size.height) - round_f32(cy + u.size.height - u.padding.bottom)
	r := u.scrollable_overflow_rect
	l.scrollable_overflow_rect.left = round_f32(cx + r.left) - round_f32(cx)
	l.scrollable_overflow_rect.right = round_f32(cx + r.right) - round_f32(cx)
	l.scrollable_overflow_rect.top = round_f32(cy + r.top) - round_f32(cy)
	l.scrollable_overflow_rect.bottom = round_f32(cy + r.bottom) - round_f32(cy)
	t.nodes[i].final_layout = l
	for k in 0 .. t.nodes[i].children.len {
		t.round_layout(t.nodes[i].children[k], cx, cy)
	}
}

// TaffyTree is a `LayoutTree` whose leaves can carry a measure context of type `C`
// (Taffy's `TaffyTree<NodeContext>`). The context is handed to the measure
// function given to `compute_layout_with_context`.
pub struct TaffyTree[C] {
	LayoutTree
mut:
	contexts map[u64]C
}

// new_taffy_tree creates an empty tree with contexts of type `C`.
pub fn new_taffy_tree[C]() TaffyTree[C] {
	return TaffyTree[C]{}
}

// new_leaf_with_context adds a leaf with a measure context.
pub fn (mut t TaffyTree[C]) new_leaf_with_context(style Style, context C) NodeId {
	id := t.LayoutTree.new_leaf(style)
	t.LayoutTree.set_has_context(id, true) or {}
	t.contexts[u64(id)] = context
	return id
}

// set_node_context sets (or with `none`, clears) a node's measure context.
pub fn (mut t TaffyTree[C]) set_node_context(node NodeId, context ?C) ! {
	t.LayoutTree.check(node)!
	if c := context {
		t.contexts[u64(node)] = c
		t.LayoutTree.set_has_context(node, true)!
	} else {
		t.contexts.delete(u64(node))
		t.LayoutTree.set_has_context(node, false)!
	}
}

// get_node_context returns a node's measure context.
pub fn (t &TaffyTree[C]) get_node_context(node NodeId) ?C {
	if u64(node) in t.contexts {
		return t.contexts[u64(node)]
	}
	return none
}

// remove_node deletes a node and its context.
pub fn (mut t TaffyTree[C]) remove_node(node NodeId) !NodeId {
	t.contexts.delete(u64(node))
	return t.LayoutTree.remove(node)
}

// compute_layout_with_context lays out the tree, calling `measure` for leaves with
// their context (`none` when the leaf has no context).
pub fn (mut t TaffyTree[C]) compute_layout_with_context(root NodeId, available_space AvailableSize, measure fn (inputs LayoutInput, node NodeId, context ?&C, style &Style) LayoutOutput) ! {
	// The contexts and `measure` travel as data to a plain function, not in a
	// closure made on every layout.
	data := ContextMeasure[C]{
		contexts: &t.contexts
		measure:  measure
	}
	t.LayoutTree.compute_layout_with_measure_data(root, available_space, voidptr(&data),
		measure_with_context[C])!
}

struct ContextMeasure[C] {
	contexts &map[u64]C
	measure  fn (inputs LayoutInput, node NodeId, context ?&C, style &Style) LayoutOutput @[required]
}

fn measure_with_context[C](data voidptr, inputs LayoutInput, node NodeId, style &Style) LayoutOutput {
	d := unsafe { &ContextMeasure[C](data) }
	key := u64(node)
	if key in d.contexts {
		return d.measure(inputs, node, unsafe { &d.contexts[key] }, style)
	}
	return d.measure(inputs, node, none, style)
}
