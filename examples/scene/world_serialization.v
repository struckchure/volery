// world_serialization: Bevy's scene/world_serialization.rs, adapted to run
// headless. It builds a world with reflected components and a resource,
// serializes it to RON, writes the file, loads it back through the asset
// server as a `DynamicWorldRoot`, and prints what the spawned entities and
// resource hold. (Bevy's example also spawns a glTF scene root and draws
// it; the world is the subject here, so this one has no window.)
import os
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.reflect
import volery.pkg.transform
import volery.pkg.world_serialization

// ComponentA is fully serializable.
@[volery.reflect.TypePath('world_serialization::ComponentA')]
struct ComponentA {
	x f32
	y f32
}

// ComponentB has a field left out of the world file (Bevy's
// `#[reflect(skip_serializing)]`).
@[volery.reflect.TypePath('world_serialization::ComponentB')]
struct ComponentB {
	value string
	// time_since_startup is runtime data, never written.
	time_since_startup time.Duration @[reflect.ReflectIgnore]
}

// ResourceA is a reflected resource stored in world files too.
@[volery.reflect.TypePath('world_serialization::ResourceA')]
struct ResourceA {
	score u32
}

const world_file = 'serialized_worlds/world_serialization_example.scn.ron'

// asset_root is where the asset server reads from (the repo's assets/ by
// default, VOLERY_ASSET_ROOT when set).
fn asset_root() string {
	root := os.getenv('VOLERY_ASSET_ROOT')
	base := if root != '' { root } else { os.join_path(os.dir(@FILE), '..', '..') }
	return os.join_path(base, 'assets')
}

fn register(mut w ecs.World) {
	w.register_reflect[ComponentA]()
	w.register_reflect[ComponentB]()
	w.register_reflect[ecs.Name]()
	w.register_reflect[transform.Transform]()
	w.register_reflect_resource[ResourceA]()
}

// save_world builds a separate world, serializes it and writes the file
// (Bevy's save_world_system).
fn save_world() !string {
	mut scene := ecs.World.new()
	register(mut scene)
	joe := scene.spawn(ComponentB{
		value:              'hello'
		time_since_startup: time.second
	})
	scene.insert(joe, ComponentA{1, 2})!
	scene.insert(joe, transform.Transform{})!
	scene.insert(joe, ecs.Name{'joe'})!
	scene.spawn(ComponentA{3, 4})
	scene.insert_resource(ResourceA{1})
	text := world_serialization.DynamicWorld.from_world(scene).serialize()
	path := os.join_path(asset_root(), world_file)
	os.mkdir_all(os.dir(path))!
	os.write_file(path, text)!
	return text
}

struct State {
	root ecs.Entity
mut:
	done bool
}

struct Load {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

// run spawns the world file as a DynamicWorldRoot (Bevy's load_world_system).
fn (mut s Load) run() ! {
	h := s.server.get().load[world_serialization.DynamicWorld](world_file)
	root := s.commands.spawn(world_serialization.DynamicWorldRoot{h})
	s.commands.insert_resource(State{
		root: root.id()
	})
}

struct Loaded {
	a &ComponentA
}

struct Report {
mut:
	world ecs.WorldAccess
}

// run prints the spawned entities once the world is in (Bevy's log_system).
fn (mut s Report) run() ! {
	mut w := s.world.get_mut()
	st := w.resource[State]()
	if st.done {
		return
	}
	if _ := w.get[world_serialization.WorldInstance](st.root) {
	} else {
		return
	}
	mut lines := []string{}
	a_id := w.register_component[ComponentA]()
	for e in w.entities_with_id(a_id) {
		a := w.get[ComponentA](e) or { continue }
		mut line := '  ComponentA { x: ${a.x} y: ${a.y} }'
		if b := w.get[ComponentB](e) {
			line += ', ComponentB { value: ${b.value}, time_since_startup: ${b.time_since_startup} }'
		}
		if n := w.get[ecs.Name](e) {
			line += ', Name ${n.name}'
		}
		lines << line
	}
	lines.sort()
	for l in lines {
		println(l)
	}
	println('  ResourceA { score: ${w.resource[ResourceA]().score} }')
	mut st_mut := w.resource_mut[State]()
	st_mut.get_mut().done = true
	w.write_message(app.AppExit.success())
}

fn main() {
	text := save_world() or {
		eprintln('world_serialization: ${err}')
		exit(1)
	}
	println('saved ${world_file}:')
	println(text)
	mut a := app.App.new()
	a.add_plugins(app.TaskPoolPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(world_serialization.WorldSerializationPlugin{})
	register(mut a.world_mut())
	a.add_systems(app.startup, ecs.system(Load{}))
		.add_systems(app.update, ecs.system(Report{}))
	println('loaded:')
	for _ in 0 .. 2000 {
		a.update()
		if a.should_exit() != none {
			return
		}
	}
	eprintln('world_serialization: the world file never spawned')
	exit(1)
}
