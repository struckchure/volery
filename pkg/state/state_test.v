module state

import volery.pkg.app
import volery.pkg.ecs

enum Game {
	menu
	playing
}

struct Log {
mut:
	items []string
}

struct Push {
	text string
mut:
	log ecs.ResMut[Log]
}

fn (mut s Push) run() ! {
	s.log.get_mut().items << s.text
}

struct GoPlay {
mut:
	next ecs.ResMut[NextState[Game]]
}

fn (mut s GoPlay) run() ! {
	s.next.bypass().set(Game.playing)
}

fn new_app() app.App {
	mut a := app.App.new()
	a.init_resource[Log]()
	return a
}

fn items(a &app.App) []string {
	return a.world().resource[Log]().items
}

fn test_enter_exit_and_condition() {
	mut a := new_app()
	a.add_plugins(InitState[Game]{})
	a.add_systems(on_enter(Game.menu), ecs.system(Push{ text: 'enter menu' }))
	a.add_systems(on_exit(Game.menu), ecs.system(Push{ text: 'exit menu' }))
	a.add_systems(on_transition(Game.menu, Game.playing), ecs.system(Push{ text: 'menu->playing' }))
	a.add_systems(on_enter(Game.playing), ecs.system(Push{ text: 'enter playing' }))
	a.add_systems(app.update, ecs.system(Push{ text: 'tick' }).run_if(in_state(Game.playing)))
	a.update()
	assert items(a) == ['enter menu']
	mut w := a.world_mut()
	set_state(mut w, Game.playing)
	a.update()
	assert items(a) == ['enter menu', 'exit menu', 'menu->playing', 'enter playing', 'tick']
}

fn test_same_state_transition_reenters() {
	mut a := new_app()
	a.add_plugins(InitState[Game]{})
	a.add_systems(on_enter(Game.menu), ecs.system(Push{ text: 'enter' }))
	a.add_systems(on_exit(Game.menu), ecs.system(Push{ text: 'exit' }))
	a.update()
	mut w := a.world_mut()
	set_state(mut w, Game.menu)
	a.update()
	assert items(a) == ['enter', 'exit', 'enter']
}

enum Paused {
	running
	paused
}

fn (p Paused) should_exist(g Game) bool {
	return g == .playing
}

fn test_sub_state_exists_only_when_allowed() {
	mut a := new_app()
	a.add_plugins(InitState[Game]{})
	add_sub_state[Paused, Game](mut a)
	a.add_systems(on_enter(Paused.running), ecs.system(Push{ text: 'enter running' }))
	a.add_systems(on_exit(Paused.running), ecs.system(Push{ text: 'exit running' }))
	a.update()
	assert !a.world().contains_resource[State[Paused]]()
	mut w := a.world_mut()
	set_state(mut w, Game.playing)
	a.update()
	assert a.world().resource[State[Paused]]().value == .running
	w = a.world_mut()
	set_state(mut w, Game.menu)
	a.update()
	assert !a.world().contains_resource[State[Paused]]()
	assert items(a) == ['enter running', 'exit running']
}

enum InGame {
	yes
}

fn (c InGame) compute(g ?Game) ?InGame {
	if v := g {
		if v == .playing {
			return InGame.yes
		}
	}
	return none
}

fn test_computed_state() {
	mut a := new_app()
	a.add_plugins(InitState[Game]{})
	add_computed_state[InGame, Game](mut a)
	a.add_systems(on_enter(InGame.yes), ecs.system(Push{ text: 'in game' }))
	a.update()
	assert !a.world().contains_resource[State[InGame]]()
	mut w := a.world_mut()
	set_state(mut w, Game.playing)
	a.update()
	assert a.world().contains_resource[State[InGame]]()
	assert items(a) == ['in game']
}

struct Thing {}

fn test_despawn_on_exit() {
	mut a := new_app()
	a.add_plugins(InitState[Game]{})
	a.update()
	mut w := a.world_mut()
	e := w.spawn(DespawnOnExit[Game]{Game.menu})
	set_state(mut w, Game.playing)
	a.update()
	assert !a.world().contains(e)
}
