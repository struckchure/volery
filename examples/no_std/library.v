// no_std/library (Bevy's `examples/no_std/library`, adapted): a plugin that
// delays inserting a component, written so it builds without an OS. Bevy's
// version is a `#![no_std]` library crate; V examples are programs, so the
// library part comes first and a small host `main` drives it.
//
// Build and run it freestanding (no OS threads, environment, file system or
// clock; Phase 14 T14c):
//
//	v -freestanding run examples/no_std/library.v
//
// What changes without an OS, as in Bevy's `no_std` builds:
// - task pools have no worker threads; schedules run single-threaded;
// - there is no clock: the host hands one to `platform.set_elapsed`
//   (Bevy's `Instant::set_elapsed`) or steps time itself, as here;
// - no environment, terminal or files: logging prints plain text.
// The same file also builds and runs as an ordinary program. It exits 1
// unless the bomb exploded after its 250 ms fuse.
module main

import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.platform
import volery.pkg.time as vtime

// --- The library --------------------------------------------------------

// DelayedComponentPlugin inserts components after a delay; see `insert_delayed`.
pub struct DelayedComponentPlugin {}

// build adds the system that ticks the delay timers.
pub fn (p DelayedComponentPlugin) build(mut a app.App) {
	a.add_systems(app.update, ecs.system(TickTimers{}))
}

// insert_delayed inserts `bundle` on the entity after `delay` (Bevy's
// `EntityCommandsExt::insert_delayed`; V has no extension traits).
pub fn insert_delayed[B](ec ecs.EntityCommands, bundle B, delay time.Duration) ecs.EntityCommands {
	return ec.insert(DelayedComponentTimer{vtime.new_timer(delay, .once)})
		.insert(DelayedComponent[B]{bundle})
		.observe(ecs.observer(UnwrapDelayed[B]{}))
}

struct DelayedComponentTimer {
mut:
	timer vtime.Timer
}

struct DelayedComponent[B] {
	bundle B
}

// Unwrap is the entity event that releases an entity's delayed component.
struct Unwrap {
	entity ecs.Entity
}

struct TimerItem {
	entity ecs.Entity
	timer  ecs.Mut[DelayedComponentTimer]
}

struct TickTimers {
mut:
	commands ecs.Commands
	query    ecs.Query[TimerItem]
	time     ecs.Res[vtime.Time[vtime.Empty]]
}

fn (mut s TickTimers) run() ! {
	delta := s.time.get().delta()
	for mut item in s.query.iter_mut() {
		mut t := item.timer.get_mut()
		t.timer.tick(delta)
		if t.timer.just_finished() {
			s.commands.entity(item.entity).remove[DelayedComponentTimer]()
			s.commands.trigger(Unwrap{item.entity})
		}
	}
}

struct DelayedItem[B] {
	delayed &DelayedComponent[B]
}

// UnwrapDelayed is the entity observer `insert_delayed` adds: it swaps the
// delayed component for its bundle and despawns itself.
struct UnwrapDelayed[B] {
mut:
	ev       ecs.On[Unwrap]
	query    ecs.Query[DelayedItem[B]]
	commands ecs.Commands
}

fn (mut o UnwrapDelayed[B]) run() ! {
	target := o.ev.entity()
	if item := o.query.get(target) {
		bundle := item.delayed.bundle
		o.commands.entity(target).remove[DelayedComponent[B]]().insert(bundle)
	}
	o.commands.entity(o.ev.observer()).despawn()
}

// --- A host ---------------------------------------------------------------

struct Bomb {
	fuse_ms int
}

struct Exploded {}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	insert_delayed(s.commands.spawn(Bomb{250}), Exploded{}, 250 * time.millisecond)
}

struct ExplodedBomb {
	entity ecs.Entity
	_      ecs.With[Exploded]
}

struct WaitingBomb {
	entity ecs.Entity
	bomb   &Bomb
	_      ecs.Without[Exploded]
}

struct Report {
mut:
	frames   ecs.Res[app.FrameCount]
	exploded ecs.Query[ExplodedBomb]
	waiting  ecs.Query[WaitingBomb]
}

fn (mut s Report) run() ! {
	n := s.frames.get().count
	for b in s.exploded.iter() {
		println('frame ${n}: bomb ${b.entity.index()} exploded')
	}
	for b in s.waiting.iter() {
		println('frame ${n}: bomb ${b.entity.index()} waiting (${b.bomb.fuse_ms} ms fuse)')
	}
}

// host_clock is the host's clock for `platform.set_elapsed`. A board would
// read a hardware timer; here every call advances 100 ms.
fn host_clock() u64 {
	mut c := unsafe { clock }
	c.ns += u64(100 * time.millisecond)
	return c.ns
}

struct Clock {
mut:
	ns u64
}

const clock = &Clock{}

fn main() {
	platform.set_elapsed(host_clock)
	mut a := app.App.new()
	a.add_plugins(app.FrameCountPlugin{})
		.add_plugins(vtime.TimePlugin{})
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{100 * time.millisecond}))
		.add_plugins(DelayedComponentPlugin{})
		.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.last, ecs.system(Report{}))
	for _ in 0 .. 5 {
		a.update()
	}
	// Self-check: the fuse burnt down and the bomb has its delayed component.
	mut w := a.world()
	mut q := w.query[ExplodedBomb]()
	mut exploded := 0
	for _ in q.iter(w) {
		exploded++
	}
	if exploded != 1 {
		eprintln('no_std/library: expected 1 exploded bomb, got ${exploded}')
		exit(1)
	}
}
