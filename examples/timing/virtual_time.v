// virtual_time (Bevy's `examples/time/virtual_time.rs`, adapted): virtual time
// is paused, resumed and sped up while real time runs on.
import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.time as vtime

struct Control {
mut:
	virt  ecs.ResMut[vtime.Time[vtime.Virtual]]
	frame int
}

fn (mut s Control) run() ! {
	s.frame++
	mut v := s.virt.get_mut()
	match s.frame {
		2 { v.pause() }
		4 { v.unpause() }
		5 { v.set_relative_speed(2.0) }
		else {}
	}
}

struct Report {
	real ecs.Res[vtime.Time[vtime.Real]]
	virt ecs.Res[vtime.Time[vtime.Virtual]]
}

fn (mut s Report) run() ! {
	println('real ${s.real.get().elapsed_secs():.2f} s, virtual ${s.virt.get().elapsed_secs():.2f} s (speed ${s.virt.get().relative_speed()}, paused ${s.virt.get().is_paused()})')
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.millisecond * 100}))
		.add_systems(app.update, ecs.chain([
			ecs.IntoSystemConfigs(ecs.system(Control{})),
			ecs.system(Report{}),
		]))
	for _ in 0 .. 7 {
		a.update()
	}
}
