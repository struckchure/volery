// system_param (Bevy's `examples/ecs/system_param.rs`): a group of system
// params used as one (Bevy's `#[derive(SystemParam)]`). In Volery any struct of
// params is a param group.
import volery.pkg.app
import volery.pkg.ecs

struct Player {}

struct PlayerCount {
mut:
	n int
}

struct PlayerQuery {
	player &Player
}

// PlayerCounter is the param group.
struct PlayerCounter {
mut:
	players ecs.Query[PlayerQuery]
	count   ecs.ResMut[PlayerCount]
}

fn (mut c PlayerCounter) count() {
	mut count := c.count.get_mut()
	count.n = c.players.count()
}

struct Spawn {
mut:
	commands ecs.Commands
}

fn (mut s Spawn) run() ! {
	s.commands.spawn(Player{})
	s.commands.spawn(Player{})
	s.commands.spawn(Player{})
}

struct CountPlayers {
mut:
	counter PlayerCounter
}

fn (mut s CountPlayers) run() ! {
	s.counter.count()
	println('${s.counter.count.get().n} players in the game')
}

fn main() {
	mut a := app.App.new()
	a.insert_resource(PlayerCount{0})
		.add_systems(app.startup, ecs.system(Spawn{}))
		.add_systems(app.update, ecs.system(CountPlayers{}))
		.run()
}
