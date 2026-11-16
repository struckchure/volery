// timers (Bevy's `examples/time/timers.rs`, adapted): a repeating timer
// resource and a one-shot timer component, on fixed 0.25 s frames.
import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.time as vtime

struct Countdown {
mut:
	percent_trigger vtime.Timer = vtime.timer_from_seconds(1.0, .repeating)
	main_timer      vtime.Timer = vtime.timer_from_seconds(2.0, .once)
}

struct CountdownSys {
	t ecs.Res[vtime.Time[vtime.Empty]]
mut:
	c ecs.ResMut[Countdown]
}

fn (mut s CountdownSys) run() ! {
	mut c := s.c.get_mut()
	mut main := &c.main_timer
	main.tick(s.t.get().delta())
	mut pt := &c.percent_trigger
	if pt.tick(s.t.get().delta()).just_finished() {
		if !main.is_finished() {
			println('Timer is ${main.fraction() * 100:.0f}% complete!')
		} else {
			println('Timer done')
		}
	}
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.millisecond * 250}))
		.init_resource[Countdown]()
		.add_systems(app.update, ecs.system(CountdownSys{}))
	for _ in 0 .. 14 {
		a.update()
	}
}
