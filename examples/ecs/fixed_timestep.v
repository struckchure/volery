// fixed_timestep: Bevy's `examples/ecs/fixed_timestep.rs`, adapted to a fixed
// 1/60 s frame time so FixedUpdate's cadence (64 Hz) is visible.
import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.time as vtime

struct FrameUpdate {
	t ecs.Res[vtime.Time[vtime.Empty]]
}

fn (mut s FrameUpdate) run() ! {
	println('update: elapsed ${s.t.get().elapsed_secs():.4f}')
}

struct FixedUpdateSys {
	t ecs.Res[vtime.Time[vtime.Empty]]
}

fn (mut s FixedUpdateSys) run() ! {
	println('fixed update: elapsed ${s.t.get().elapsed_secs():.4f}')
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		.add_systems(app.update, ecs.system(FrameUpdate{}))
		.add_systems(app.fixed_update, ecs.system(FixedUpdateSys{}))
	for _ in 0 .. 5 {
		a.update()
	}
}
