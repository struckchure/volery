// reflection (Bevy's `examples/reflection/reflection.rs`, adapted): registered
// types are read and changed by field name and path, turned into dynamic values
// and back, and serialised to RON.
import volery.pkg.math
import volery.pkg.reflect

struct Foo {
	a int
	b Bar
	c []f32
}

struct Bar {
	value math.Vec2
}

fn main() {
	mut r := reflect.TypeRegistry.new()
	r.register[Foo]()
	mut value := Foo{
		a: 1
		b: Bar{math.Vec2{1, 2}}
		c: [1.0, 2.0]
	}
	reflect.set_path(mut value, 'a', 2)!
	println('value.a = ${value.a}')
	println('value.b.value.x = ${reflect.get_path[Foo, f32](&value, 'b.value.0')!}')
	info := r.get[Foo]()?.info
	println('Foo has ${info.fields.len} fields: ${info.fields.map(it.name)}')
	dynamic := reflect.to_value(&value)
	println('serialized:\n${dynamic.to_ron()}')
	back := reflect.from_value[Foo](reflect.parse_ron(dynamic.to_ron())!)!
	println('deserialized equals original: ${reflect.partial_eq(&value, &back)}')
}
