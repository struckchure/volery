module remote

import x.json2
import volery.pkg.app
import volery.pkg.ecs

@[volery.reflect.TypePath: 'game::Player']
struct Player {
	name  string
	speed f32
	lives ?int
}

@[volery.reflect.TypePath: 'game::Phase']
enum Phase {
	menu
	playing
}

struct Tick {}

fn (mut t Tick) run() ! {}

fn send(mut a app.App, world_mailbox chan BrpMessage, method string, params string) string {
	reply := chan BrpReply{cap: 1}
	p := if params == '' { ?json2.Any(none) } else { ?json2.Any(decode(params) or { panic(err) }) }
	world_mailbox <- BrpMessage{method, p, reply}
	a.update()
	mut r := BrpReply{}
	assert reply.try_pop(mut r) == .success
	return if r.ok { encode(r.result) } else { 'error ${r.error.code}: ${r.error.message}' }
}

fn schema_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(RemotePlugin{})
	mut w := a.world_mut()
	w.register_reflect[Player]()
	mut r := w.type_registry()
	r.register[Phase]()
	a.add_systems(app.update, ecs.system(Tick{}))
	return a
}

fn test_registry_schema() {
	mut a := schema_app()
	mb := a.world().resource[BrpMailbox]().ch
	all := send(mut a, mb, 'registry.schema', '')
	assert all.contains('"game::Player":{"shortPath":"Player","typePath":"game::Player","modulePath":"game","crateName":"game","reflectTypes":["Component","Default","Serialize","Deserialize"],"kind":"Struct","type":"object","additionalProperties":false,')
	assert all.contains('"properties":{"name":{"type":{"$ref":"#/$defs/')
	assert all.contains('"required":["name","speed"]')
	assert all.contains('"game::Phase":{"shortPath":"Phase","typePath":"game::Phase","modulePath":"game","crateName":"game","reflectTypes":["Default","Serialize","Deserialize"],"kind":"Enum","type":"string","oneOf":["menu","playing"]}')
	components := send(mut a, mb, 'registry.schema', '{"type_limit":{"with":["Component"]}}')
	assert components.contains('"game::Player"') && !components.contains('"game::Phase"')
	none_left := send(mut a, mb, 'registry.schema', '{"without_crates":["game"]}')
	assert !none_left.contains('"game::')
}

fn test_schedule_list_and_graph() {
	mut a := schema_app()
	mb := a.world().resource[BrpMailbox]().ch
	list := send(mut a, mb, 'schedule.list', '')
	assert list.starts_with('{"schedule_labels":[')
	assert list.contains('"Update"') && list.contains('"RemoteLast"')
	assert list.contains('"unavailable_schedule_labels":[]')
	graph := send(mut a, mb, 'schedule.graph', '{"schedule_label":"Update"}')
	assert graph.starts_with('{"schedule_data":{"name":"Update","systems":[{"name":')
	assert graph.contains('Tick')
	missing := send(mut a, mb, 'schedule.graph', '{"schedule_label":"Nope"}')
	assert missing == 'error -23501: Schedule with label=Nope not found. This may be because this schedule is currently running'
}

fn test_render_world_answers_its_own_requests() {
	mut a := app.App.new()
	mut sub := app.SubApp.new()
	sub.set_update_schedule(render_schedule_label)
	a.insert_sub_app(render_app_label, sub)
	a.add_plugins(RemotePlugin{})
	rsub := a.sub_app(render_app_label)
	rw := rsub.world()
	mb := rw.resource[BrpMailbox]().ch
	out := send(mut a, mb, 'world.list_resources', '')
	assert out == '[]'
}
