module layout

// The structure of Bevy's `scroll` example: a percent-width scroll container with
// 100 items of min-width 200px, inside a column, inside the implicit viewport grid.
// The scroll container's min-content (20000px) still flows up into the grid's auto
// track. The expected sizes were measured in Chrome on the equivalent HTML, so the
// wide page in that example is correct CSS, not a layout bug.
fn test_percent_scroll_container_blows_out_viewport_grid_like_chrome() {
	mut t := new_layout_tree()
	mut items := []NodeId{}
	for _ in 0 .. 100 {
		items << t.new_leaf(Style{
			min_size: DimensionSize{length(200), dim_auto}
			size:     DimensionSize{length(50), length(20)}
		})
	}
	hlist := t.new_with_children(Style{
		size:     DimensionSize{percent(0.8), dim_auto}
		overflow: OverflowPoint{.scroll, .visible}
	}, items)!
	top := t.new_with_children(Style{
		size:           DimensionSize{percent(1), dim_auto}
		flex_direction: .column
	}, [hlist])!
	root := t.new_with_children(Style{
		size:           DimensionSize{percent(1), percent(1)}
		flex_direction: .column
	}, [top])!
	vp := t.new_with_children(Style{
		display:       .grid
		size:          DimensionSize{percent(1), percent(1)}
		align_items:   AlignItems{.start, .unsafe}
		justify_items: AlignItems{.start, .unsafe}
	}, [root])!
	t.compute_layout(vp, AvailableSize{definite(1280), definite(720)})!
	assert t.layout(vp)!.size == Size{1280, 720}
	assert t.layout(root)!.size == Size{20000, 720}
	assert t.layout(top)!.size == Size{20000, 20}
	assert t.layout(hlist)!.size == Size{16000, 20}
}
