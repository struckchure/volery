// type_data (Bevy's `examples/reflection/type_data.rs`, adapted): custom type
// data (a table of functions) attached to a registration and used without
// knowing the type.
import volery.pkg.reflect

struct Damage {
	amount int
}

fn (d Damage) describe() string {
	return 'deals ${d.amount} damage'
}

// ReflectDescribe is type data: how to describe a value of the type.
struct ReflectDescribe {
	describe fn (p voidptr) string @[required]
}

fn reflect_describe[T]() &ReflectDescribe {
	return &ReflectDescribe{
		describe: fn [T](p voidptr) string {
			return unsafe { &T(p) }.describe()
		}
	}
}

fn main() {
	mut r := reflect.TypeRegistry.new()
	mut reg := r.register[Damage]()
	reflect.insert_data(mut reg, reflect_describe[Damage]())
	d := Damage{7}
	found := r.get_by_path('Damage')?
	td := reflect.data[ReflectDescribe](found)?
	println(td.describe(voidptr(&d)))
}
