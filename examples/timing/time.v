// time (Bevy's `examples/time/time.rs`, adapted): prints real, virtual and
// fixed time each frame, with fixed 1/30 s frames.
import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.time as vtime

struct PrintTimes {
	real ecs.Res[vtime.Time[vtime.Real]]
	virt ecs.Res[vtime.Time[vtime.Virtual]]
}

fn (mut s PrintTimes) run() ! {
	println('real delta ${s.real.get().delta_secs():.4f} | virtual elapsed ${s.virt.get().elapsed_secs():.4f}')
}

struct PrintFixed {
	t ecs.Res[vtime.Time[vtime.Fixed]]
}

fn (mut s PrintFixed) run() ! {
	println('  fixed elapsed ${s.t.get().elapsed_secs():.4f}')
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 30}))
		.add_systems(app.update, ecs.system(PrintTimes{}))
		.add_systems(app.fixed_update, ecs.system(PrintFixed{}))
	for _ in 0 .. 4 {
		a.update()
	}
}
