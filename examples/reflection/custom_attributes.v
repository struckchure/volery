// custom_attributes (Bevy's `examples/reflection/custom_attributes.rs`,
// adapted): typed attribute schemas read at compile time.
import volery.pkg.reflect

// Max is a typed attribute schema. (One argument: on the pinned V, `v fmt`
// rewrites a two-argument attribute into invalid syntax.)
@[attribute]
struct Max {
	max int
}

@[reflect.TypePath('my_game::Slider')]
struct Slider {
	value int @[Max: 10]
}

fn ranges[T]() []string {
	mut out := []string{}
	$for f in T.fields {
		$for a in f.attributes {
			$if a is Max {
				out << '${f.name}: 0..=${a.max}'
			}
		}
	}
	return out
}

fn main() {
	println('type path: ${reflect.type_path[Slider]()}')
	println('ranges: ${ranges[Slider]()}')
}
