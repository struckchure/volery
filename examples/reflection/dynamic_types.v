// dynamic_types (Bevy's `examples/reflection/dynamic_types.rs`, adapted):
// dynamic values are built, patched and applied to typed values.
import volery.pkg.reflect

struct Player {
	name  string
	speed f32 = 5.0
	hp    int = 100
}

fn main() {
	mut patch := reflect.struct_value('', [])
	patch.set_field('speed', reflect.number('7.5'))
	mut p := Player{
		name: 'joe'
	}
	reflect.apply_value(mut p, patch)!
	println('after applying a partial dynamic struct: ${p.name} ${p.speed} ${p.hp}')
	mut whole := reflect.to_value(&p)
	whole.path_set(reflect.parse_path('hp')!, reflect.number('42'))!
	q := reflect.from_value[Player](whole)!
	println('from dynamic: ${q.name} ${q.speed} ${q.hp}')
	list := reflect.list_value([reflect.number('1'), reflect.number('2')])
	println('dynamic list: ${reflect.from_value[[]int](list)!}')
}
