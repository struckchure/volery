// run_conditions (Bevy's `examples/ecs/run_conditions.rs`, adapted): the
// "input" is a counter that flips every few frames.
import volery.pkg.app
import volery.pkg.ecs

struct InputCounter {
mut:
	n int
}

struct Unused {}

struct CountInput {
mut:
	c ecs.ResMut[InputCounter]
}

fn (mut s CountInput) run() ! {
	s.c.get_mut().n++
}

struct HasUserInput {
	c ecs.Res[InputCounter]
}

fn (mut c HasUserInput) run() !bool {
	return c.c.get().n % 3 == 0
}

struct PrintInputCounter {
	c ecs.Res[InputCounter]
}

fn (mut s PrintInputCounter) run() ! {
	println('Input counter: ${s.c.get().n}')
}

struct PrintTimeMessage {}

fn (mut s PrintTimeMessage) run() ! {
	println('It has been more than 2 frames and input counter is even')
}

fn main() {
	mut a := app.App.new()
	a.init_resource[InputCounter]()
	a.add_systems(app.update, ecs.chain([
		ecs.IntoSystemConfigs(ecs.system(CountInput{})),
		ecs.system(PrintInputCounter{}).run_if(ecs.resource_exists[InputCounter]().and(ecs.condition(HasUserInput{}))),
		ecs.system(PrintTimeMessage{}).run_if(ecs.not(ecs.resource_exists[Unused]()).and(ecs.condition_fn('even',
			fn () bool {
				return true
			}))).run_if(ecs.run_once()),
	]))
	for _ in 0 .. 7 {
		a.update()
	}
}
