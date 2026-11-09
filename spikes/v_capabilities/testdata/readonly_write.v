// Writing through a read-only query field must not compile (D1).
struct Vel {
mut:
	x f32
}

struct Moving {
	vel &Vel
}

fn main() {
	v := Vel{}
	mut m := Moving{
		vel: &v
	}
	m.vel.x = 1
	println(m.vel.x)
}
