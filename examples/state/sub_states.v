// sub_states (Bevy's `examples/state/sub_states.rs`, adapted): `IsPaused`
// exists only while `AppState` is in-game.
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.state

enum AppState {
	menu
	in_game
}

enum IsPaused {
	running
	paused
}

fn (p IsPaused) should_exist(s AppState) bool {
	return s == .in_game
}

struct Driver {
mut:
	next  ecs.ResMut[state.NextState[AppState]]
	pause ecs.ResMut[state.NextState[IsPaused]]
	frame int
}

fn (mut s Driver) run() ! {
	s.frame++
	match s.frame {
		1 { s.next.bypass().set(AppState.in_game) }
		3 { s.pause.bypass().set(IsPaused.paused) }
		5 { s.next.bypass().set(AppState.menu) }
		else {}
	}
}

struct Report {
	paused ecs.Res[state.State[IsPaused]] @[optional]
	app_st ecs.Res[state.State[AppState]]
}

fn (mut s Report) run() ! {
	p := if v := s.paused.opt() { '${v.value}' } else { '(none)' }
	println('app ${s.app_st.get().value}, paused ${p}')
}

struct OnPause {}

fn (mut s OnPause) run() ! {
	println('entered paused')
}

fn main() {
	mut a := app.App.new()
	state.insert_state(mut a, AppState.menu)
	state.add_sub_state[IsPaused, AppState](mut a)
	a.add_systems(state.on_enter(IsPaused.paused), ecs.system(OnPause{}))
		.add_systems(app.update, ecs.chain([
			ecs.IntoSystemConfigs(ecs.system(Driver{})),
			ecs.system(Report{}),
		]))
	for _ in 0 .. 6 {
		a.update()
	}
}
