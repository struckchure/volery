// generic_reflection (Bevy's `examples/reflection/generic_reflection.rs`):
// generic types get distinct registrations with composed type paths.
import volery.pkg.reflect

struct MyType[T] {
	value T
}

fn main() {
	mut r := reflect.TypeRegistry.new()
	a := r.register[MyType[u32]]()
	b := r.register[MyType[string]]()
	println(a.info.type_path)
	println(b.info.type_path)
	println(reflect.to_value(&MyType[u32]{5}).to_ron().replace('\n', ' '))
}
