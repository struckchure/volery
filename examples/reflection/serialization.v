// serialization (Bevy's `examples/reflection/serialization.rs`, adapted): a
// value is serialised to RON keyed by its type path and deserialised through
// the registry, as Bevy's `ReflectSerializer` does.
import volery.pkg.reflect

@[reflect.TypePath('serialization::Player')]
struct Player {
	name  string
	lives int
}

fn main() {
	mut r := reflect.TypeRegistry.new()
	reg := r.register[Player]()
	p := Player{'Alice', 3}
	text := reflect.map_value([
		reflect.Entry{reflect.str_value(reg.info.type_path), reflect.to_value(&p)},
	]).to_ron()
	println(text)
	v := reflect.parse_ron(text)!
	entry := v.entries[0]
	found := r.get_by_path(entry.key.text)?
	mut out := Player{}
	found.apply_fn(voidptr(&out), entry.value)!
	println('deserialized: ${out.name} with ${out.lives} lives')
}
