// custom_transitions (Bevy's `examples/state/custom_transitions.rs`, adapted):
// `OnTransition` schedules run between exit and enter, and setting the same
// state re-runs exit and enter.
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.state

enum AppState {
	menu
	in_game
}

struct Say {
	text string
}

fn (mut s Say) run() ! {
	println(s.text)
}

struct Driver {
mut:
	next  ecs.ResMut[state.NextState[AppState]]
	frame int
}

fn (mut s Driver) run() ! {
	s.frame++
	match s.frame {
		1 { s.next.bypass().set(AppState.in_game) }
		2 { s.next.bypass().set(AppState.in_game) }
		else {}
	}
}

fn main() {
	mut a := app.App.new()
	state.insert_state(mut a, AppState.menu)
	a.add_systems(state.on_exit(AppState.menu), ecs.system(Say{'exit menu'}))
		.add_systems(state.on_transition(AppState.menu, AppState.in_game), ecs.system(Say{'menu -> game'}))
		.add_systems(state.on_enter(AppState.in_game), ecs.system(Say{'enter game'}))
		.add_systems(state.on_exit(AppState.in_game), ecs.system(Say{'exit game'}))
		.add_systems(state.on_transition(AppState.in_game, AppState.in_game), ecs.system(Say{'game -> game (same state)'}))
		.add_systems(app.update, ecs.system(Driver{}))
	for _ in 0 .. 3 {
		a.update()
	}
}
