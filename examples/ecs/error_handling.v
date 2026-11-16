// error_handling (Bevy's `examples/ecs/error_handling.rs`, adapted): systems,
// run conditions and commands return errors, and a `FallbackErrorHandler` that
// warns replaces the default panic.
import volery.pkg.app
import volery.pkg.ecs

struct FailingSystem {}

fn (mut s FailingSystem) run() ! {
	return ecs.ecs_error(.error, 'Resource not initialized')
}

struct FailingCondition {}

fn (mut c FailingCondition) run() !bool {
	return error('condition failed')
}

struct GuardedSystem {}

fn (mut s GuardedSystem) run() ! {
	println('never runs')
}

struct FailingCommand {
mut:
	commands ecs.Commands
}

fn (mut s FailingCommand) run() ! {
	s.commands.queue(fn (mut w ecs.World) ! {
		return error('command failed')
	})
}

fn main() {
	mut a := app.App.new()
	a.insert_resource(ecs.FallbackErrorHandler{
		handler: fn (err IError, ctx ecs.ErrorContext) {
			println('${ctx.kind} `${ctx.name}` failed: ${err.msg()}')
		}
	})
	a.add_systems(app.update, ecs.system(FailingSystem{}), ecs.system(GuardedSystem{}).run_if(ecs.condition(FailingCondition{})),
		ecs.system(FailingCommand{}))
	a.update()
}
