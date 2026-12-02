module layout

fn test_flex_row_with_two_children() {
	mut t := new_layout_tree()
	a := t.new_leaf(Style{
		size: DimensionSize{length(10), length(10)}
	})
	b := t.new_leaf(Style{
		flex_grow: 1
	})
	root := t.new_with_children(Style{
		size: DimensionSize{length(100), length(50)}
	}, [a, b])!
	t.compute_layout(root, available_max_content)!
	la := t.layout(a)!
	lb := t.layout(b)!
	assert la.size == Size{10, 10}
	assert lb.location == Point{10, 0}
	assert lb.size == Size{90, 50}
	assert t.total_node_count() == 3
}

fn test_remove_reuses_slot_and_detects_stale_ids() {
	mut t := new_layout_tree()
	a := t.new_leaf(Style{})
	root := t.new_with_children(Style{}, [a])!
	t.remove(a)!
	assert t.child_count(root) == 0
	b := t.new_leaf(Style{})
	assert b.index() == a.index()
	assert b != a
	if _ := t.layout(a) {
		assert false
	}
	assert t.total_node_count() == 2
}

struct TestText {
	width f32
}

fn test_context_measure() {
	mut t := new_taffy_tree[TestText]()
	leaf := t.new_leaf_with_context(Style{}, TestText{42})
	root := t.new_with_children(Style{
		flex_direction: .column
	}, [leaf])!
	t.compute_layout_with_context(root, available_max_content, fn (inputs LayoutInput, node NodeId, ctx ?&TestText, style &Style) LayoutOutput {
		return compute_leaf_layout(inputs, style, fn [ctx] (known Size, avail AvailableSize) Size {
			if c := ctx {
				return Size{c.width, 7}
			}
			return size_zero
		})
	})!
	l := t.layout(leaf)!
	assert l.size == Size{42, 7}
	assert t.get_node_context(leaf)?.width == 42
	t.set_node_context(leaf, none)!
	assert t.get_node_context(leaf) == none
}
