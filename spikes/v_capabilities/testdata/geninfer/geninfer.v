// Module for generic_iface_infer.v: generic functions whose type argument
// is inferred from an interface-typed parameter.
module geninfer

pub interface Source[T] {
	get() T
}

pub struct Box[T] {
pub:
	v T
}

pub fn (b Box[T]) get() T {
	return b.v
}

pub fn pick[T](s Source[T], ok bool) ?T {
	if ok {
		return s.get()
	}
	return none
}

pub fn scaled(s f32) !f32 {
	return s
}

pub fn at[T](s Source[T], k f32) T {
	return s.get()
}
