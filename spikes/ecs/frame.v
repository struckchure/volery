// A minimal frame loop standing in for `App` (spec §3.7: the prototype has
// no App). `Startup` runs once before the first `Update`.
module ecs

// Schedule is a schedule label.
pub enum Schedule {
	startup
	update
}

struct SystemBox {
mut:
	last_run u32 // the world tick of the previous run; 0 before the first
	meta     SystemMeta
	fetch    fn () ! @[required]
	run      fn () ! @[required]
}

// Runner owns a world and runs systems in the order they were added.
@[heap]
pub struct Runner {
pub mut:
	world   &World
	errors  []IError // errors from systems and params (D8 handler stand-in)
	skipped int
mut:
	startup []&SystemBox
	update  []&SystemBox
	started bool
}

// Runner.new creates a runner with an empty world.
pub fn Runner.new() &Runner {
	return &Runner{
		world: World.new()
	}
}

// add_systems adds the system struct `T` to a schedule. Its fields take
// their defaults; params are initialised and checked for conflicts here.
pub fn (mut r Runner) add_systems[T](schedule Schedule) ! {
	mut s := &T{}
	mut meta := SystemMeta{
		name: T.name
	}
	init_params(mut s, mut r.world, mut meta, '')!
	meta.check_conflicts(r.world)!
	mut w := r.world
	b := &SystemBox{
		meta:  meta
		fetch: fn [mut s, mut w] () ! {
			fetch_params(mut s, mut w, '')!
		}
		run:   fn [mut s] () ! {
			s.run()!
		}
	}
	match schedule {
		.startup { r.startup << b }
		.update { r.update << b }
	}
}

// update runs one frame: `Startup` the first time, then `Update`.
pub fn (mut r Runner) update() {
	if !r.started {
		r.started = true
		r.run_schedule(mut r.startup)
	}
	r.run_schedule(mut r.update)
}

fn (mut r Runner) run_schedule(mut systems []&SystemBox) {
	for mut b in systems {
		// Each run gets a fresh tick; params compare against the previous run.
		r.world.run_this = r.world.increment_change_tick()
		r.world.run_last = b.last_run
		b.last_run = r.world.run_this
		b.fetch() or {
			if err is Skipped {
				r.skipped++
			} else {
				r.errors << err
			}
			continue
		}
		b.run() or { r.errors << err }
		// Bevy applies commands at sync points; the spike applies them after
		// every system.
		r.world.apply_commands()
	}
}

// meta returns the metadata of every system in a schedule.
pub fn (r &Runner) meta(schedule Schedule) []SystemMeta {
	systems := if schedule == .startup { r.startup } else { r.update }
	return systems.map(it.meta)
}
