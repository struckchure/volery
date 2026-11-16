// fallible_params (Bevy's `examples/ecs/fallible_params.rs`, adapted): `Single`
// and `Populated` skip a system (no error) when nothing matches.
import volery.pkg.app
import volery.pkg.ecs

struct Player {}

struct Enemy {}

struct PlayerItem {
	p &Player
}

struct EnemyItem {
	e &Enemy
}

struct TrackPlayer {
mut:
	player ecs.Single[PlayerItem]
}

fn (mut s TrackPlayer) run() ! {
	println('tracking the player')
}

struct CountEnemies {
mut:
	enemies ecs.Populated[EnemyItem]
}

fn (mut s CountEnemies) run() ! {
	println('enemies: ${s.enemies.count()}')
}

fn main() {
	mut a := app.App.new()
	a.add_systems(app.update, ecs.chain([
		ecs.IntoSystemConfigs(ecs.system(TrackPlayer{})),
		ecs.system(CountEnemies{}),
	]))
	println('-- frame 1 (empty world: both skipped)')
	a.update()
	mut w := a.world_mut()
	w.spawn(Player{})
	w.spawn(Enemy{})
	w.spawn(Enemy{})
	println('-- frame 2')
	a.update()
}
