module render

// Draw functions (Bevy's `DrawFunctions<P>`, `Draw<P>` and the
// `RenderCommand` tuples). Bevy boxes trait objects behind a lock and
// composes commands with variadic tuples; Volery's draw functions are
// plain V functions, each registered once per phase and called by id. A
// draw function typically applies the item's pipeline
// (`set_item_pipeline`), sets the view, mesh and material bindings, and
// draws (`draw_mesh`). `user` is the data given at registration.

// DrawResult is what a draw function did (Bevy's `RenderCommandResult`).
pub enum DrawResult {
	success
	skip
	failure
}

// DrawFn draws one phase item in a view.
pub type DrawFn = fn (mut pass TrackedRenderPass, view ViewKey, item &PhaseItem, user voidptr) DrawResult

// DrawFunctions are a phase's draw functions, indexed by `DrawFunctionId`.
pub struct DrawFunctions {
mut:
	fns   []DrawFn
	users []voidptr
	names []string
}

// add registers a draw function and returns its id.
pub fn (mut d DrawFunctions) add(name string, f DrawFn, user voidptr) DrawFunctionId {
	if i := d.id(name) {
		d.fns[int(i)] = f
		d.users[int(i)] = user
		return i
	}
	d.fns << f
	d.users << user
	d.names << name
	return DrawFunctionId(u16(d.fns.len - 1))
}

// id returns the id of the draw function named `name`.
pub fn (d &DrawFunctions) id(name string) ?DrawFunctionId {
	i := d.names.index(name)
	if i < 0 {
		return none
	}
	return DrawFunctionId(u16(i))
}

// len returns the number of draw functions.
pub fn (d &DrawFunctions) len() int {
	return d.fns.len
}

// draw calls draw function `item.draw_fn`; an unknown id is skipped.
@[inline]
pub fn (d &DrawFunctions) draw(mut pass TrackedRenderPass, view ViewKey, item &PhaseItem) DrawResult {
	i := int(item.draw_fn)
	if i >= d.fns.len {
		return .skip
	}
	f := d.fns[i]
	return f(mut pass, view, item, d.users[i])
}

fn draw_failed(phase string, item &PhaseItem) IError {
	return error('render: draw function ${item.draw_fn} of phase `${phase}` failed for entity ${item.main_entity}')
}

// render draws a binned phase's batches in key order: batchable bins,
// then unbatchable entities, then non-mesh items (Bevy's
// `BinnedRenderPhase::render`).
pub fn (p &BinnedRenderPhase) render(mut pass TrackedRenderPass, view ViewKey, fns &DrawFunctions) ! {
	for b in p.batches {
		item := p.item(&b)
		if fns.draw(mut pass, view, &item) == .failure {
			return draw_failed('binned', &item)
		}
	}
}

// render draws a sorted phase in `order`; an item whose batch covers the
// next items draws them all (Bevy's `SortedRenderPhase::render_range`).
pub fn (p &SortedRenderPhase) render(mut pass TrackedRenderPass, view ViewKey, fns &DrawFunctions) ! {
	p.render_range(mut pass, view, fns, 0, p.order.len)!
}

// render_range draws the items at draw-order positions `start` to `end`
// (exclusive), as `render` does (Bevy's `SortedRenderPhase::render_range`);
// a batch that starts in the range draws whole.
pub fn (p &SortedRenderPhase) render_range(mut pass TrackedRenderPass, view ViewKey, fns &DrawFunctions, start int, end int) ! {
	mut i := if start < 0 { 0 } else { start }
	last := if end > p.order.len { p.order.len } else { end }
	for i < last {
		item := &p.items[int(p.order[i])]
		n := int(item.batch_len())
		if n == 0 {
			i++
			continue
		}
		if fns.draw(mut pass, view, item) == .failure {
			return draw_failed('sorted', item)
		}
		i += n
	}
}

// set_item_pipeline applies the item's pipeline; false (skip the item)
// while it is not created (Bevy's `SetItemPipeline`).
@[inline]
pub fn set_item_pipeline(mut pass TrackedRenderPass, cache &PipelineCache, item &PhaseItem) bool {
	return pass.set_cached_pipeline(cache, item.pipeline)
}

// draw_mesh binds a mesh's vertex and index buffers and draws the item's
// instances through `instances` (Bevy's `DrawMesh`, CPU path).
pub fn draw_mesh(mut pass TrackedRenderPass, m &GpuMesh, item &PhaseItem, mut instances GpuArrayBuffer) {
	pass.set_vertex_buffer(0, m.vertex_buffer.handle, 0)
	if ib := m.index_buffer {
		pass.set_index_buffer(ib.handle, 0)
	}
	instances.draw(mut pass, item, 0, m.element_count())
}
