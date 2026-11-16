// computed_states (Bevy's `examples/state/computed_states.rs`, adapted):
// `InGame` and `Tutorial` are computed from `AppState`.
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.state

enum AppState {
	menu
	in_game
	in_game_tutorial
}

enum InGame {
	yes
}

fn (c InGame) compute(s ?AppState) ?InGame {
	if v := s {
		if v in [.in_game, .in_game_tutorial] {
			return InGame.yes
		}
	}
	return none
}

enum Tutorial {
	active
}

fn (c Tutorial) compute(s ?AppState) ?Tutorial {
	if v := s {
		if v == .in_game_tutorial {
			return Tutorial.active
		}
	}
	return none
}

struct Driver {
mut:
	next  ecs.ResMut[state.NextState[AppState]]
	frame int
}

fn (mut s Driver) run() ! {
	s.frame++
	match s.frame {
		1 { s.next.bypass().set(AppState.in_game_tutorial) }
		2 { s.next.bypass().set(AppState.in_game) }
		3 { s.next.bypass().set(AppState.menu) }
		else {}
	}
}

struct Say {
	text string
}

fn (mut s Say) run() ! {
	println(s.text)
}

fn main() {
	mut a := app.App.new()
	state.insert_state(mut a, AppState.menu)
	state.add_computed_state[InGame, AppState](mut a)
	state.add_computed_state[Tutorial, AppState](mut a)
	a.add_systems(state.on_enter(InGame.yes), ecs.system(Say{'entered game'}))
		.add_systems(state.on_exit(InGame.yes), ecs.system(Say{'left game'}))
		.add_systems(state.on_enter(Tutorial.active), ecs.system(Say{'tutorial on'}))
		.add_systems(state.on_exit(Tutorial.active), ecs.system(Say{'tutorial off'}))
		.add_systems(app.update, ecs.system(Driver{}))
	for _ in 0 .. 5 {
		a.update()
	}
}
