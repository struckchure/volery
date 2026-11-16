// async_compute (Bevy's `examples/async_tasks/async_compute.rs`, adapted): long
// work runs on the async-compute pool as `Task[T]`s, polled each frame;
// finished results spawn entities.
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.tasks

struct ComputeTransform {
mut:
	task &tasks.Task[int]
}

struct Spawner {
mut:
	commands ecs.Commands
}

fn (mut s Spawner) run() ! {
	mut pool := tasks.async_compute_pool()
	for i in 0 .. 5 {
		t := tasks.spawn_task[int](mut pool, fn [i] () int {
			mut acc := 0
			for k in 0 .. 100000 * (i + 1) {
				acc = (acc + k) % 1000003
			}
			return i
		})
		s.commands.spawn(ComputeTransform{t})
	}
}

struct TaskItem {
	e ecs.Entity
mut:
	c &ComputeTransform
}

struct Done {
	n int
}

struct Poll {
mut:
	q        ecs.Query[TaskItem]
	commands ecs.Commands
}

fn (mut s Poll) run() ! {
	for mut it in s.q.iter_mut() {
		mut t := it.c.task
		if r := t.poll() {
			s.commands.entity(it.e).remove[ComputeTransform]().insert(Done{r})
		}
	}
}

struct DoneItem {
	d &Done
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(app.TaskPoolPlugin{})
		.add_systems(app.startup, ecs.system(Spawner{}))
		.add_systems(app.update, ecs.system(Poll{}))
	mut w := a.world_mut()
	for _ in 0 .. 10000 {
		a.update()
		if w.query[DoneItem]().count(w) == 5 {
			break
		}
	}
	println('all ${w.query[DoneItem]().count(w)} tasks finished')
}
