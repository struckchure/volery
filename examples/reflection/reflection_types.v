// reflection_types (Bevy's `examples/reflection/reflection_types.rs`, adapted):
// each reflection kind and its RON form.
import volery.pkg.reflect

enum MyEnum {
	a
	b
}

struct MyStruct {
	x int
}

struct Newtype {
	v f32
}

fn main() {
	mut r := reflect.TypeRegistry.new()
	println('struct: ${r.register[MyStruct]().info.kind} ${reflect.to_value(&MyStruct{1}).to_ron().replace('\n', ' ')}')
	e := MyEnum.b
	println('enum: ${r.register[MyEnum]().info.kind} ${reflect.to_value(&e).to_ron()}')
	println('list: ${r.register[[]int]().info.kind} ${reflect.to_value(&[1, 2]).to_ron().replace('\n', ' ')}')
	m := {
		'k': 1
	}
	println('map: ${r.register[map[string]int]().info.kind} ${reflect.to_value(&m).to_ron().replace('\n', ' ')}')
	text := 'hi'
	println('opaque: ${r.register[string]().info.kind} ${reflect.to_value(&text).to_ron()}')
	nt := reflect.from_value[Newtype](reflect.parse_ron('(3.5)')!)!
	println('newtype from (3.5): ${nt.v}')
}
