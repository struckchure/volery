module remote

import x.json2
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math

@[volery.reflect.TypePath: 'test::Position']
struct Position {
	x f32
	y f32
}

@[volery.reflect.TypePath: 'test::Health']
struct Health {
	hp int
}

@[volery.reflect.TypePath: 'test::Score']
struct Score {
	points int
	best   ?int
}

@[volery.reflect.TypePath: 'test::Ping']
struct Ping {
	n int
}

struct Pinged {
mut:
	n int
}

struct OnPing {
mut:
	ev    ecs.On[Ping]
	count ecs.ResMut[Pinged]
}

fn (mut o OnPing) run() ! {
	o.count.get_mut().n += o.ev.event().n
}

fn world_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(RemotePlugin{})
	mut w := a.world_mut()
	w.register_reflect[Position]()
	w.register_reflect[Health]()
	w.register_reflect_resource[Score]()
	a.insert_resource(Score{
		points: 3
	})
	a.insert_resource(Pinged{})
	register_event[Ping](mut a)
	a.add_observer(ecs.observer(OnPing{}))
	return a
}

fn call(mut a app.App, method string, params string) BrpReply {
	p := if params == '' { ?json2.Any(none) } else { ?json2.Any(decode(params) or { panic(err) }) }
	reply := chan BrpReply{cap: 1}
	a.world().resource[BrpMailbox]().ch <- BrpMessage{method, p, reply}
	a.update()
	mut r := BrpReply{}
	assert reply.try_pop(mut r) == .success
	return r
}

fn ok_json(mut a app.App, method string, params string) string {
	r := call(mut a, method, params)
	assert r.ok, '${method}: ${r.error.message}'
	return encode(r.result)
}

fn test_spawn_get_mutate_remove_despawn() {
	mut a := world_app()
	spawned := ok_json(mut a, 'world.spawn_entity', '{"components":{"test::Position":{"x":1,"y":2.5},"test::Health":{"hp":10}}}')
	assert spawned.starts_with('{"entity":')
	id := spawned.all_after(':').trim_right('}')
	assert ok_json(mut a, 'world.get_components', '{"entity":${id},"components":["test::Position","test::Health","test::Score","no::Such"]}') == '{"components":{"test::Position":{"x":1.0,"y":2.5},"test::Health":{"hp":10}},"errors":{"test::Score":{"code":-23403,"message":"Component `test::Score` not present in Entity ${ecs.Entity.from_bits(id.u64())}"},"no::Such":{"code":-23402,"message":"Unknown component type: `no::Such`"}}}'
	// Strict fails on the first problem.
	strict := call(mut a, 'world.get_components', '{"entity":${id},"components":["no::Such"],"strict":true}')
	assert !strict.ok && strict.error.code == component_error
	assert ok_json(mut a, 'world.mutate_components', '{"entity":${id},"component":"test::Position","path":".y","value":-4}') == 'null'
	assert ok_json(mut a, 'world.get_components', '{"entity":${id},"components":["test::Position"],"strict":true}') == '{"test::Position":{"x":1.0,"y":-4.0}}'
	assert ok_json(mut a, 'world.list_components', '{"entity":${id}}') == '["test::Health","test::Position"]'
	assert ok_json(mut a, 'world.remove_components', '{"entity":${id},"components":["test::Health"]}') == 'null'
	assert ok_json(mut a, 'world.insert_components', '{"entity":${id},"components":{"test::Health":{"hp":3}}}') == 'null'
	assert ok_json(mut a, 'world.despawn_entity', '{"entity":${id}}') == 'null'
	gone := call(mut a, 'world.get_components', '{"entity":${id},"components":[]}')
	assert !gone.ok && gone.error.code == entity_not_found
	missing := call(mut a, 'world.get_components', '')
	assert !missing.ok && missing.error.code == invalid_params && missing.error.message == 'Params not provided'
	no_field := call(mut a, 'world.despawn_entity', '{}')
	assert no_field.error.message == 'missing field `entity`'
}

fn test_query() {
	mut a := world_app()
	mut w := a.world_mut()
	e1 := w.spawn(Position{1, 1})
	w.insert(e1, Health{5}) or { panic(err) }
	e2 := w.spawn(Position{2, 2})
	ok := ok_json(mut a, 'world.query', '{"data":{"components":["test::Position"],"has":["test::Health"]},"filter":{"without":[]}}')
	// Rows come in archetype order, as in Bevy.
	assert ok.len == 202
	assert ok.contains('{"entity":${e1.to_bits()},"components":{"test::Position":{"x":1.0,"y":1.0}},"has":{"test::Health":true}}')
	assert ok.contains('{"entity":${e2.to_bits()},"components":{"test::Position":{"x":2.0,"y":2.0}},"has":{"test::Health":false}}')
	with := ok_json(mut a, 'world.query', '{"data":{"option":"all"},"filter":{"with":["test::Health"]}}')
	assert with == '[{"entity":${e1.to_bits()},"components":{"test::Position":{"x":1.0,"y":1.0},"test::Health":{"hp":5}}}]'
	// An unknown required component matches nothing; strict makes it an error.
	assert ok_json(mut a, 'world.query', '{"data":{"components":["no::Such"]}}') == '[]'
	bad := call(mut a, 'world.query', '{"data":{"components":["no::Such"]},"strict":true}')
	assert bad.error.message == "Component `no::Such` isn't registered or used in the world"
}

fn test_reparent() {
	mut a := world_app()
	mut w := a.world_mut()
	p := w.spawn(Position{})
	c := w.spawn(Position{})
	assert ok_json(mut a, 'world.reparent_entities', '{"entities":[${c.to_bits()}],"parent":${p.to_bits()}}') == 'null'
	assert (w.get[ecs.ChildOf](c) or { panic('') }).parent == p
	self := call(mut a, 'world.reparent_entities', '{"entities":[${p.to_bits()}],"parent":${p.to_bits()}}')
	assert self.error.code == self_reparent
	assert self.error.message == 'Cannot reparent Entity ${p} to itself'
	assert ok_json(mut a, 'world.reparent_entities', '{"entities":[${c.to_bits()}]}') == 'null'
	assert w.get[ecs.ChildOf](c) == none
}

fn test_resources_and_events() {
	mut a := world_app()
	assert ok_json(mut a, 'world.list_resources', '') == '["test::Score"]'
	assert ok_json(mut a, 'world.list_components', '').contains('"test::Position"')
	assert ok_json(mut a, 'world.get_resources', '{"resource":"test::Score"}') == '{"value":{"points":3,"best":null}}'
	assert ok_json(mut a, 'world.mutate_resources', '{"resource":"test::Score","path":".best","value":9}') == 'null'
	assert ok_json(mut a, 'world.get_resources', '{"resource":"test::Score"}') == '{"value":{"points":3,"best":9}}'
	assert ok_json(mut a, 'world.insert_resources', '{"resource":"test::Score","value":{"points":8}}') == 'null'
	assert ok_json(mut a, 'world.get_resources', '{"resource":"test::Score"}') == '{"value":{"points":8,"best":null}}'
	assert ok_json(mut a, 'world.remove_resources', '{"resource":"test::Score"}') == 'null'
	gone := call(mut a, 'world.get_resources', '{"resource":"test::Score"}')
	assert gone.error.code == resource_not_present
	assert gone.error.message == 'Resource `test::Score` not present in the world'
	assert ok_json(mut a, 'world.trigger_event', '{"event":"test::Ping","value":{"n":4}}') == 'null'
	assert a.world().resource[Pinged]().n == 4
	unknown := call(mut a, 'world.trigger_event', '{"event":"no::Such"}')
	assert unknown.error.message == 'Unknown event type: `no::Such`'
	_ = math.vec2(0, 0)
}
