module ecs

struct Pos {
mut:
	x f32
}

struct Vel {
	x f32
}

struct Health {
	hp int
}

struct Name {
	s string
}

struct Player {}

@[Bundle]
struct Mover {
	pos Pos
	vel Vel = Vel{1}
}

@[Bundle]
struct PlayerBundle {
	Mover // embedded bundle, flattened
	hp     Health = Health{100} // field default replaces ..default()
	player Player
}

@[Bundle]
struct Named {
	body PlayerBundle // named nested bundle
	name Name
}

@[Bundle]
struct Dup {
	a Pos
	m Mover // Mover also has a Pos
}

// Looks like a bundle, but is not marked: spawned as one component.
struct Unmarked {
	pos Pos
	vel Vel
}

fn test_flat_and_embedded_bundles_with_defaults() {
	mut w := World.new()
	e := w.spawn(PlayerBundle{
		Mover: Mover{
			pos: Pos{5}
		}
	})
	assert (w.get[Pos](e) or { panic('') }).x == 5
	assert (w.get[Vel](e) or { panic('') }).x == 1
	assert (w.get[Health](e) or { panic('') }).hp == 100
	assert w.get[Player](e) != none
	assert w.get[Mover](e) == none
	assert w.get[PlayerBundle](e) == none
}

fn test_named_nested_bundle() {
	mut w := World.new()
	e := w.spawn(Named{
		name: Name{'hero'}
	})
	assert (w.get[Name](e) or { panic('') }).s == 'hero'
	assert (w.get[Health](e) or { panic('') }).hp == 100
	assert (w.get[Vel](e) or { panic('') }).x == 1
}

fn test_one_move_per_spawn_and_cached_transition() {
	mut w := World.new()
	before := w.moves
	w.spawn(PlayerBundle{})
	assert w.moves - before == 1
	archetypes := w.archetypes.len
	for _ in 0 .. 10 {
		w.spawn(PlayerBundle{})
	}
	assert w.moves - before == 11
	assert w.archetypes.len == archetypes
	assert typeof[PlayerBundle]().idx in w.archetypes[0].edges
}

fn test_duplicate_component_in_bundle_is_an_error() {
	mut w := World.new()
	e := w.spawn(Health{})
	w.insert(e, Dup{}) or {
		assert err.msg() == 'bundle ecs.Dup contains ecs.Pos twice', err.msg()
		return
	}
	assert false, 'expected an error'
}

fn test_insert_bundle_moves_once_and_replaces_in_place() {
	mut w := World.new()
	e := w.spawn(Health{1})
	before := w.moves
	w.insert(e, Mover{
		pos: Pos{3}
	})!
	assert w.moves - before == 1
	assert (w.get[Pos](e) or { panic('') }).x == 3
	assert (w.get[Health](e) or { panic('') }).hp == 1
	// Every component already present: written in place, no move.
	w.insert(e, Mover{
		pos: Pos{4}
	})!
	assert w.moves - before == 1
	assert (w.get[Pos](e) or { panic('') }).x == 4
}

fn test_unmarked_bundle_warns_once() {
	mut w := World.new()
	w.component_id[Pos]()
	w.component_id[Vel]()
	w.spawn(Unmarked{})
	w.spawn(Unmarked{})
	assert w.warnings.len == 1
	assert w.warnings[0].contains('did you forget @[ecs.Bundle]')
	w.spawn(Health{})
	assert w.warnings.len == 1
}

struct Spawner {
mut:
	commands Commands
	ids      ResMut[Ids]
}

struct Ids {
mut:
	list []Entity
}

fn (mut s Spawner) run() ! {
	a := s.commands.spawn(Player{}).insert(Health{7}).insert(Name{'chained'}).id()
	b := s.commands.spawn(PlayerBundle{}).insert(Name{'bundle+name'}).id()
	mut ids := s.ids.bypass()
	ids.list << a
	ids.list << b
}

fn test_commands_merge_chains_into_one_move() {
	mut r := Runner.new()
	r.world.insert_resource(Ids{})
	r.add_systems[Spawner](.startup)!
	before := r.world.moves
	r.update()
	assert r.errors.len == 0, r.errors.str()
	// Two entities, each placed with exactly one move.
	assert r.world.moves - before == 2
	ids := (r.world.resource[Ids]() or { panic('') }).list
	assert (r.world.get[Health](ids[0]) or { panic('') }).hp == 7
	assert (r.world.get[Name](ids[0]) or { panic('') }).s == 'chained'
	assert r.world.get[Player](ids[0]) != none
	assert (r.world.get[Name](ids[1]) or { panic('') }).s == 'bundle+name'
	assert (r.world.get[Health](ids[1]) or { panic('') }).hp == 100
}

struct Despawner {
mut:
	commands Commands
	q        Query[PlayerRow]
}

struct PlayerRow {
	e Entity
	p With[Player]
}

fn (mut s Despawner) run() ! {
	for m in s.q.iter() {
		s.commands.entity(m.e).despawn()
	}
}

fn test_despawn_command_and_reserved_ids() {
	mut r := Runner.new()
	for _ in 0 .. 3 {
		r.world.spawn(PlayerBundle{})
	}
	r.add_systems[Despawner](.update)!
	r.update()
	assert r.world.entity_count() == 0
}

struct NameSpawner {
mut:
	commands Commands
}

fn (mut s NameSpawner) run() ! {
	for i in 0 .. 500 {
		s.commands.spawn(Name{'queued-${i}'})
		// Garbage between queueing and applying.
		_ := []u8{len: 4096}
	}
	gc_collect()
}

fn test_queued_references_survive_gc() {
	mut r := Runner.new()
	r.add_systems[NameSpawner](.startup)!
	r.update()
	mut q := Query.new[NameRow](mut r.world)
	mut n := 0
	for m in q.iter() {
		assert m.name.s.starts_with('queued-')
		n++
	}
	assert n == 500
}

struct NameRow {
	name &Name
}
