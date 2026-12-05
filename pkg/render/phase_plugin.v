module render

import volery.pkg.app
import volery.pkg.ecs

// RenderPhases is the render world's pipeline and phase state: the
// pipeline cache, `DirtySpecializations`, and every registered phase by
// id. Like `RenderContext` it is one heap object found through the
// `contexts` table (string-keyed) instead of type-keyed resources, which
// the pinned V loses across render closures.
@[heap]
pub struct RenderPhases {
pub mut:
	pipeline_cache PipelineCache
	dirty          DirtySpecializations
	binned         []&ViewBinnedRenderPhases
	sorted         []&ViewSortedRenderPhases
}

// PhaseId names a registered phase of one kind (binned or sorted).
pub type PhaseId = u8

const phases_key = 'RenderApp/phases'

// render_phases returns the app's phase state; it panics when
// `PhasePlugin` was not added.
pub fn render_phases() &RenderPhases {
	p := contexts[phases_key] or { panic('render: PhasePlugin was not added') }
	return unsafe { &RenderPhases(p) }
}

// pipeline_cache returns the app's pipeline cache.
pub fn pipeline_cache() &PipelineCache {
	return &render_phases().pipeline_cache
}

// register_binned_phase adds a binned phase (Opaque3d, AlphaMask3d, …) and
// returns its id; registering a name twice returns the first id.
pub fn (mut r RenderPhases) register_binned_phase(name string) PhaseId {
	for i, p in r.binned {
		if p.name == name {
			return PhaseId(u8(i))
		}
	}
	r.binned << &ViewBinnedRenderPhases{
		name: name
	}
	return PhaseId(u8(r.binned.len - 1))
}

// register_sorted_phase adds a sorted phase (Transparent3d, …).
pub fn (mut r RenderPhases) register_sorted_phase(name string) PhaseId {
	for i, p in r.sorted {
		if p.name == name {
			return PhaseId(u8(i))
		}
	}
	r.sorted << &ViewSortedRenderPhases{
		name: name
	}
	return PhaseId(u8(r.sorted.len - 1))
}

// binned_phase returns the per-view phases of binned phase `id`.
pub fn (r &RenderPhases) binned_phase(id PhaseId) &ViewBinnedRenderPhases {
	return r.binned[int(id)]
}

// sorted_phase returns the per-view phases of sorted phase `id`.
pub fn (r &RenderPhases) sorted_phase(id PhaseId) &ViewSortedRenderPhases {
	return r.sorted[int(id)]
}

// binned_phase_id returns the id of the binned phase named `name`.
pub fn (r &RenderPhases) binned_phase_id(name string) ?PhaseId {
	for i, p in r.binned {
		if p.name == name {
			return PhaseId(u8(i))
		}
	}
	return none
}

// sorted_phase_id returns the id of the sorted phase named `name`.
pub fn (r &RenderPhases) sorted_phase_id(name string) ?PhaseId {
	for i, p in r.sorted {
		if p.name == name {
			return PhaseId(u8(i))
		}
	}
	return none
}

// sort_phases sorts every view's phases (Bevy's `sort_binned_render_phase`
// and `sort_phase_system`).
pub fn (mut r RenderPhases) sort_phases() {
	for mut v in r.binned {
		for _, mut p in v.views {
			p.sort()
		}
	}
	for mut v in r.sorted {
		for _, mut p in v.views {
			p.sort()
		}
	}
}

// PhasePlugin adds the pipeline cache, phases and their systems to the
// render app. Add it after `RenderPlugin`.
pub struct PhasePlugin {}

// is_unique is true.
pub fn (p PhasePlugin) is_unique() bool {
	return true
}

// build creates the phase state and adds: pipeline creation at the end of
// `Prepare` (Bevy runs it in `Render` before the graph; `Prepare` is the
// last set before drawing here), phase sorting in `PhaseSort`, and the
// clearing of `DirtySpecializations` in `Cleanup` (Bevy clears it at the
// start of the next extract; nothing reads it between the two).
pub fn (p PhasePlugin) build(mut a app.App) {
	ptr := voidptr(&RenderPhases{})
	contexts[phases_key] = ptr
	mut sub := a.sub_app_mut(render_app)
	sub.add_systems(render_schedule, ecs.system(SortPhases{
		phases: ptr
	}).in_set(ecs.set(RenderSystems.phase_sort)))
	sub.add_systems(render_schedule, ecs.system(ProcessPipelineQueue{
		phases: ptr
	}).in_set(ecs.set(RenderSystems.prepare)))
	sub.add_systems(render_schedule, ecs.system(ClearDirtySpecializations{
		phases: ptr
	}).in_set(ecs.set(RenderSystems.cleanup)))
}

// SortPhases sorts every phase.
struct SortPhases {
	phases voidptr
mut:
	main ecs.MainThread
}

fn (mut s SortPhases) run() ! {
	mut r := unsafe { &RenderPhases(s.phases) }
	r.sort_phases()
}

// ProcessPipelineQueue creates queued pipelines (Bevy's
// `process_pipeline_queue_system`).
struct ProcessPipelineQueue {
	phases voidptr
mut:
	main ecs.MainThread
}

fn (mut s ProcessPipelineQueue) run() ! {
	mut r := unsafe { &RenderPhases(s.phases) }
	poll_shader_reload(mut r.pipeline_cache)
	r.pipeline_cache.process_queue()
}

// ClearDirtySpecializations empties `DirtySpecializations` (Bevy's
// `clear_dirty_specializations`).
struct ClearDirtySpecializations {
	phases voidptr
mut:
	main ecs.MainThread
}

fn (mut s ClearDirtySpecializations) run() ! {
	mut r := unsafe { &RenderPhases(s.phases) }
	r.dirty.clear()
}
