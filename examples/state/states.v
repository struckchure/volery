// states (Bevy's `examples/state/states.rs`, adapted): a menu state that moves
// to in-game after a few frames, with enter and exit schedules.
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.state

enum AppState {
	menu
	in_game
}

struct SetupMenu {}

fn (mut s SetupMenu) run() ! {
	println('setup menu')
}

struct CleanupMenu {}

fn (mut s CleanupMenu) run() ! {
	println('cleanup menu')
}

struct Menu {
mut:
	next  ecs.ResMut[state.NextState[AppState]]
	frame int
}

fn (mut s Menu) run() ! {
	s.frame++
	println('menu frame ${s.frame}')
	if s.frame == 2 {
		s.next.bypass().set(AppState.in_game)
	}
}

struct SetupGame {}

fn (mut s SetupGame) run() ! {
	println('setup game')
}

struct Movement {}

fn (mut s Movement) run() ! {
	println('in game')
}

fn main() {
	mut a := app.App.new()
	state.insert_state(mut a, AppState.menu)
	a.add_systems(state.on_enter(AppState.menu), ecs.system(SetupMenu{}))
		.add_systems(state.on_exit(AppState.menu), ecs.system(CleanupMenu{}))
		.add_systems(state.on_enter(AppState.in_game), ecs.system(SetupGame{}))
		.add_systems(app.update, ecs.system(Menu{}).run_if(state.in_state(AppState.menu)),
			ecs.system(Movement{}).run_if(state.in_state(AppState.in_game)))
	for _ in 0 .. 4 {
		a.update()
	}
}
