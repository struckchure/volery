// ecs_guide is Bevy's `examples/ecs/ecs_guide.rs`: a tour of the ECS
// through a small game in which players score points at random.
//
// Changes from Bevy:
// - Randomness comes from vlib's `rand` with a fixed seed, so every run
//   plays the same game (Bevy's output differs on every run, and this
//   port's rolls differ from any run of Bevy's).
// - The schedule runner updates without waiting; Bevy waits 5 s between
//   rounds. The printed output is the same.
// - Systems are structs with a `run()` method; their fields are the system
//   params (Bevy's function arguments).
import rand
import volery.app
import volery.ecs

// COMPONENTS: Pieces of functionality we add to entities. These are just
// normal V data types.
//
// Our game will have a number of "players". Each player has a name that
// identifies them.
struct Player {
	name string
}

// Each player also has a score. This component holds on to that score.
struct Score {
mut:
	value int
}

// This component tracks how many consecutive rounds a player has/hasn't
// scored in. Bevy's is an enum with data; V's counterpart is a sum type,
// held in a struct field so systems can replace it through a query.
struct PlayerStreak {
mut:
	streak Streak
}

type Streak = Cold | Hot | NoStreak

struct Hot {
	n int
}

struct NoStreak {}

struct Cold {
	n int
}

fn (p PlayerStreak) str() string {
	s := p.streak
	return match s {
		Hot { '${s.n} round hot streak' }
		NoStreak { '0 round streak' }
		Cold { '${s.n} round cold streak' }
	}
}

// A player's components, spawned together (Bevy's tuple bundle).
@[volery.ecs.Bundle]
struct PlayerBundle {
	player Player
	score  Score
	streak PlayerStreak
}

fn new_player(name string) PlayerBundle {
	return PlayerBundle{
		player: Player{name}
		score:  Score{0}
		streak: PlayerStreak{NoStreak{}}
	}
}

// RESOURCES: "Global" state accessible by systems. These are also just
// normal V data types!
//
// This resource holds information about the game:
struct GameState {
mut:
	current_round  int
	total_players  int
	winning_player ?string
}

// This resource provides rules for our "game".
struct GameRules {
	winning_score int
	max_rounds    int
	max_players   int
}

// random_bool is Bevy's `random::<bool>()`.
fn random_bool() bool {
	return rand.u32() & 1 == 1
}

// SYSTEMS: Logic that runs on entities, components, and resources. These
// generally run once each time the app updates.
//
// This is the simplest type of system. It just prints "This game is fun!"
// on each run:
struct PrintMessageSystem {}

fn (mut s PrintMessageSystem) run() ! {
	println('This game is fun!')
}

// Systems can also read and modify resources. This system starts a new
// "round" on each update. `Res[GameRules]` is read-only; `ResMut[GameState]`
// can modify the resource.
struct NewRoundSystem {
mut:
	game_rules ecs.Res[GameRules]
	game_state ecs.ResMut[GameState]
}

fn (mut s NewRoundSystem) run() ! {
	mut game_state := s.game_state.get_mut()
	game_state.current_round += 1
	println('Begin round ${game_state.current_round} of ${s.game_rules.get().max_rounds}')
}

// PlayerScoreQuery reads the player and writes the score and streak.
struct PlayerScoreQuery {
	player &Player
mut:
	score  &Score
	streak &PlayerStreak
}

// This system updates the score for each entity with the `Player`, `Score`
// and `PlayerStreak` components.
struct ScoreSystem {
mut:
	query ecs.Query[PlayerScoreQuery]
}

fn (mut s ScoreSystem) run() ! {
	for mut item in s.query.iter_mut() {
		scored_a_point := random_bool()
		if scored_a_point {
			item.score.value += 1
			streak := item.streak.streak
			item.streak.streak = match streak {
				Hot { Streak(Hot{streak.n + 1}) }
				Cold, NoStreak { Streak(Hot{1}) }
			}
			println('${item.player.name} scored a point! Their score is: ${item.score.value} (${*item.streak})')
		} else {
			streak := item.streak.streak
			item.streak.streak = match streak {
				Hot, NoStreak { Streak(Cold{1}) }
				Cold { Streak(Cold{streak.n + 1}) }
			}
			println('${item.player.name} did not score a point! Their score is: ${item.score.value} (${*item.streak})')
		}
	}
	// this game isn't very fun is it :)
}

struct PlayerAndScore {
	player &Player
	score  &Score
}

// This system runs on all entities with the `Player` and `Score`
// components, but it also accesses the `GameRules` resource to determine if
// a player has won.
struct ScoreCheckSystem {
mut:
	game_rules ecs.Res[GameRules]
	game_state ecs.ResMut[GameState]
	query      ecs.Query[PlayerAndScore]
}

fn (mut s ScoreCheckSystem) run() ! {
	winning_score := s.game_rules.get().winning_score
	for item in s.query.iter() {
		if item.score.value == winning_score {
			mut game_state := s.game_state.get_mut()
			game_state.winning_player = item.player.name
		}
	}
}

// This system ends the game if we meet the right conditions. This fires an
// AppExit message, which tells our App to quit. Check out the "message"
// example if you want to learn more about using messages.
struct GameOverSystem {
mut:
	game_rules      ecs.Res[GameRules]
	game_state      ecs.Res[GameState]
	app_exit_writer ecs.MessageWriter[app.AppExit]
}

fn (mut s GameOverSystem) run() ! {
	game_state := s.game_state.get()
	if player := game_state.winning_player {
		println('${player} won the game!')
		s.app_exit_writer.write(app.AppExit.success())
	} else if game_state.current_round == s.game_rules.get().max_rounds {
		println('Ran out of rounds. Nobody wins!')
		s.app_exit_writer.write(app.AppExit.success())
	}
}

// This is a "startup" system that runs exactly once when the app starts up.
// Startup systems are generally used to create the initial "state" of our
// game. The only thing that distinguishes a "startup" system from a
// "normal" system is how it is registered:
//      Startup: a.add_systems(app.startup, ecs.system(StartupSystem{}))
//      Normal:  a.add_systems(app.update, ecs.system(NormalSystem{}))
struct StartupSystem {
mut:
	commands   ecs.Commands
	game_state ecs.ResMut[GameState]
}

fn (mut s StartupSystem) run() ! {
	// Create our game rules resource
	s.commands.insert_resource(GameRules{
		max_rounds:    10
		winning_score: 4
		max_players:   4
	})
	// Add some players to our world. Players start with a score of 0 ... we
	// want our game to be fair!
	s.commands.spawn_batch([new_player('Alice'), new_player('Bob')])
	// set the total players to "2"
	mut game_state := s.game_state.get_mut()
	game_state.total_players = 2
}

// This system uses a command buffer to (potentially) add a new player to
// our game on each iteration. Normal systems cannot safely access the World
// instance directly because they run in parallel. Our World contains all of
// our components, so mutating arbitrary parts of it in parallel is not
// thread safe. Command buffers give us the ability to queue up changes to
// our World without directly accessing it.
struct NewPlayerSystem {
mut:
	commands   ecs.Commands
	game_rules ecs.Res[GameRules]
	game_state ecs.ResMut[GameState]
}

fn (mut s NewPlayerSystem) run() ! {
	// Randomly add a new player
	add_new_player := random_bool()
	mut game_state := s.game_state.get_mut()
	if add_new_player && game_state.total_players < s.game_rules.get().max_players {
		game_state.total_players += 1
		s.commands.spawn(new_player('Player ${game_state.total_players}'))
		println('Player ${game_state.total_players} joined the game!')
	}
}

// If you really need full, immediate read/write access to the world or
// resources, you can use an "exclusive system".
// WARNING: These will block all parallel execution of other systems until
// they finish, so they should generally be avoided if you want to maximize
// parallelism.
struct ExclusivePlayerSystem {
mut:
	world ecs.WorldAccess
}

fn (mut s ExclusivePlayerSystem) run() ! {
	mut world := s.world.get_mut()
	// this does the same thing as "NewPlayerSystem"
	total_players := world.resource[GameState]().total_players
	add_new_player := random_bool()
	should_add_player := add_new_player && total_players < world.resource[GameRules]().max_players
	// Randomly add a new player
	if should_add_player {
		println('Player ${total_players + 1} has joined the game!')
		world.spawn(new_player('Player ${total_players + 1}'))
		mut game_state := world.resource_mut[GameState]()
		game_state.get_mut().total_players += 1
	}
}

// Sometimes systems need to be stateful. A plain field of a system struct
// is its local state (Bevy's `Local<T>`), owned by the system. It starts at
// its zero value, or from a `from_world` method when its type has one.
// Here `counter` is an `int`, so on the first turn it is 0.
struct PrintAtEndRound {
mut:
	counter int
}

fn (mut s PrintAtEndRound) run() ! {
	s.counter += 1
	println("In set 'Last' for the ${s.counter}th time")
	// Print an empty line between rounds
	println('')
}

// A group of related system sets, used for controlling the order of
// systems. Systems can be added to any number of sets.
enum MySystems {
	before_round
	round
	after_round
}

// Our app's entry point
fn main() {
	rand.seed([u32(2026), 11])
	// Apps are created with `App.new()`, then systems, resources and plugins
	// are added to them.
	mut a := app.App.new()
	// Resources with a zero value or a `from_world` method can be added like
	// this:
	a.init_resource[GameState]()
		.add_plugins(
		// Plugins are just a grouped set of app builder calls (just like we're
		// doing here). We could easily turn our game into a plugin, but you can
		// check out the plugin example for that :) Bevy's runs the schedule once
		// every 5 seconds; this port runs it without waiting.
		app.ScheduleRunnerPlugin.run_loop(0))
		.add_systems(
		// `Startup` systems run exactly once BEFORE all other systems. These are
		// generally used for app initialization code (ex: adding entities and
		// resources)
		app.startup, ecs.system(StartupSystem{}))
		.add_systems(
		// `Update` systems run once every update. These are generally used for
		// "real-time app logic"
		app.update, ecs.system(PrintMessageSystem{}))
		.add_systems(
		// SYSTEM EXECUTION ORDER
		//
		// Each system belongs to a `Schedule`, which controls the execution
		// strategy and broad order of the systems within each tick. The
		// `Startup` schedule holds startup systems, which are run a single time
		// before `Update` runs. `Update` runs once per app update, which is
		// generally one "frame" or one "tick".
		//
		// Systems run in an order that respects their dependencies; sometimes
		// that order matters. For example, we want our "game over" system to
		// execute after all other systems to ensure we don't accidentally run
		// the game for an extra round.
		//
		// You can force an explicit ordering between systems using the
		// `.before` or `.after` methods.
		// There are other schedules, such as `Last` which runs at the very end
		// of each run.
		app.last, ecs.system(PrintAtEndRound{}))
		.configure_sets(
		// We can also create new system sets, and order them relative to other
		// system sets. Here is what our games execution order will look like:
		// "before_round": NewPlayerSystem, NewRoundSystem
		// "round": PrintMessageSystem, ScoreSystem
		// "after_round": ScoreCheckSystem, GameOverSystem
		app.update,
			// chain_sets() will ensure sets run in the order they are listed
			ecs.chain_sets([ecs.set(MySystems.before_round), ecs.set(MySystems.round),
				ecs.set(MySystems.after_round)]))
		.add_systems(
		// The add_systems function is powerful. You can define complex system
		// configurations with ease!
		app.update,
			// These `before_round` systems will run before `round` systems,
			// thanks to the chained set configuration
			ecs.group([
				// You can also chain systems! NewRoundSystem will run first,
				// followed by NewPlayerSystem
				ecs.chain([ecs.system(NewRoundSystem{}), ecs.system(NewPlayerSystem{})]),
				ecs.system(ExclusivePlayerSystem{}),
			])
				.in_set(
				// All of the systems in the group above will be added to this set
				ecs.set(MySystems.before_round)),
			// This `round` system will run after the `before_round` systems
			// thanks to the chained set configuration
			ecs.system(ScoreSystem{}).in_set(ecs.set(MySystems.round)),
			// These `after_round` systems will run after the `round` systems
			// thanks to the chained set configuration
			ecs.group([
				ecs.system(ScoreCheckSystem{}),
				// In addition to chain(), you can also use `before(set)` and
				// `after(set)`. This also works with a system's type set!
				ecs.system(GameOverSystem{}).after(ecs.system_set[ScoreCheckSystem]()),
			]).in_set(ecs.set(MySystems.after_round)))
		.run()
	// This call to run() starts the app we just built!
}
