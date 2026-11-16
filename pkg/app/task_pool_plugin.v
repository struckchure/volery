module app

import volery.pkg.ecs
import volery.pkg.tasks

// TaskPoolPlugin creates the global task pools from its options (Bevy's
// `TaskPoolPlugin`), and drains the main-thread queue in `Last`.
pub struct TaskPoolPlugin {
pub:
	task_pool_options tasks.TaskPoolOptions
}

// build creates the pools (Bevy's `create_default_pools`; pools that
// already exist are kept) and adds the main-thread tick.
pub fn (p TaskPoolPlugin) build(mut a App) {
	tasks.init_pools(p.task_pool_options)
	a.add_systems(last, ecs.system(TickGlobalTaskPools{}))
}

// TickGlobalTaskPools runs up to 100 queued main-thread jobs per frame
// (Bevy's `tick_global_task_pools_on_main_thread`).
pub struct TickGlobalTaskPools {}

// run drains the main-thread queue.
pub fn (mut s TickGlobalTaskPools) run() ! {
	mut q := tasks.main_thread_queue()
	q.drain(100)
}
