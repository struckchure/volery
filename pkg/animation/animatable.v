module animation

import volery.pkg.math

// ValueKind is the closed set of value types an animation curve can
// produce (D19; Bevy's `Animatable` implementations). Colours of four f32
// channels (`LinearRgba`, `Srgba`, `Laba`, `Oklaba`, `Xyza`) and `Vec4`
// share `.vec4`: Bevy interpolates them channel by channel in their own
// space, as it does `Vec4`.
pub enum ValueKind {
	f32
	vec2
	vec3
	vec4
	quat
	rot2
	boolean
}

// width is the number of f32 a value of the kind holds.
pub fn (k ValueKind) width() int {
	return match k {
		.f32, .boolean { 1 }
		.vec2, .rot2 { 2 }
		.vec3 { 3 }
		.vec4, .quat { 4 }
	}
}

// size is the byte size of the V field the kind is written into.
fn (k ValueKind) size() int {
	return match k {
		.boolean { 1 }
		else { k.width() * 4 }
	}
}

// AnimValue is one animated value of any kind: up to four f32, a bool as
// 0 or 1. It replaces Bevy's per-type `A: Animatable` values on the
// evaluator stacks, so the evaluators are not generic.
pub struct AnimValue {
pub mut:
	kind ValueKind
	v    [4]f32
}

// anim_value converts a V value to an `AnimValue`. `V` is f32, bool,
// `math.Vec2`, `math.Vec3`, `math.Vec4`, `math.Quat`, `math.Rot2` or a
// struct of four f32 (the colours).
pub fn anim_value[V](x V) AnimValue {
	k := value_kind[V]()
	mut out := AnimValue{
		kind: k
	}
	$if V is bool {
		out.v[0] = if x { f32(1) } else { f32(0) }
	} $else {
		unsafe { vmemcpy(&out.v[0], &x, k.size()) }
	}
	return out
}

// value_of converts an `AnimValue` back to `V`.
pub fn value_of[V](a AnimValue) V {
	mut out := V{}
	$if V is bool {
		return a.v[0] != 0
	} $else {
		unsafe { vmemcpy(&out, &a.v[0], int(sizeof(V))) }
	}
	return out
}

// value_kind maps a V type to its kind; it panics for other types, as a
// type without `Animatable` is a compile error in Bevy.
pub fn value_kind[V]() ValueKind {
	$if V is f32 {
		return .f32
	} $else $if V is bool {
		return .boolean
	}
	// Matched by name: inside generic code the type index of an alias such
	// as `math.Vec3` differs from the alias's own (pinned V compiler).
	name := typeof[V]().name
	if name.starts_with('volery.pkg.math.') || name.starts_with('math.') {
		match name.all_after_last('.') {
			'Vec2', 'Vec2T[f32]' { return .vec2 }
			'Vec3T[f32]' { return .vec3 }
			'Vec4T[f32]' { return .vec4 }
			'Vec3' { return .vec3 }
			'Vec4' { return .vec4 }
			'Quat' { return .quat }
			'Rot2' { return .rot2 }
			else {}
		}
	}
	$if V is $struct {
		if sizeof(V) == 16 {
			mut n := 0
			mut all_f32 := true
			$for f in V.fields {
				n++
				$if f.typ !is f32 {
					all_f32 = false
				}
			}
			if n == 4 && all_f32 {
				return .vec4
			}
		}
	}
	panic('animation: ${typeof[V]().name} is not animatable')
}

// field_type_idx is the type index a struct field of the kind declares
// (non-generic, so aliases resolve as in field declarations).
fn field_type_idx(k ValueKind) int {
	return match k {
		.f32 { typeof[f32]().idx }
		.boolean { typeof[bool]().idx }
		.vec2 { typeof[math.Vec2]().idx }
		.vec3 { typeof[math.Vec3]().idx }
		.vec4 { typeof[math.Vec4]().idx }
		.quat { typeof[math.Quat]().idx }
		.rot2 { typeof[math.Rot2]().idx }
	}
}

// write stores the value into the field at `p` (its size is the kind's).
fn (a AnimValue) write(p voidptr) {
	if a.kind == .boolean {
		unsafe {
			*(&bool(p)) = a.v[0] != 0
		}
		return
	}
	unsafe { vmemcpy(p, &a.v[0], a.kind.size()) }
}

fn (a AnimValue) quat() math.Quat {
	return math.Quat{a.v[0], a.v[1], a.v[2], a.v[3]}
}

fn (a AnimValue) rot2() math.Rot2 {
	return math.Rot2{a.v[0], a.v[1]}
}

fn from_quat(q math.Quat) AnimValue {
	return AnimValue{
		kind: .quat
		v:    [q.x, q.y, q.z, q.w]!
	}
}

fn from_rot2(r math.Rot2) AnimValue {
	return AnimValue{
		kind: .rot2
		v:    [r.cos, r.sin, f32(0), 0]!
	}
}

// identity is the kind's `Default` as Bevy's `blend` starts from it:
// zero for the vector kinds and false, the identity for rotations.
pub fn identity(k ValueKind) AnimValue {
	return match k {
		.quat { from_quat(math.quat_identity) }
		.rot2 { from_rot2(math.rot2_identity) }
		else {
			AnimValue{
				kind: k
			}
		}
	}
}

// interpolate is Bevy's `Animatable::interpolate`: `a*(1-t) + b*t` per
// component, slerp for `Quat` and `Rot2`, and a step at t = 1 for bool.
pub fn interpolate(a AnimValue, b AnimValue, t f32) AnimValue {
	match a.kind {
		.quat {
			return from_quat(a.quat().slerp(b.quat(), t))
		}
		.rot2 {
			return from_rot2(a.rot2().slerp(b.rot2(), t))
		}
		.boolean {
			return if t < 1.0 { a } else { b }
		}
		else {
			mut out := AnimValue{
				kind: a.kind
			}
			for i in 0 .. a.kind.width() {
				out.v[i] = a.v[i] * (1.0 - t) + b.v[i] * t
			}
			return out
		}
	}
}

// BlendInput is Bevy's `BlendInput`.
pub struct BlendInput {
pub:
	weight   f32
	value    AnimValue
	additive bool
}

// blend is Bevy's `Animatable::blend`: starting from the identity, an
// additive input adds `weight * value` (for rotations it multiplies by
// `slerp(I, value, weight)` on the left), any other input interpolates
// toward the value by its weight. bool takes the value of the input with
// the highest weight (the last of equal ones, Rust's `max_by_key`).
pub fn blend(kind ValueKind, inputs []BlendInput) AnimValue {
	if kind == .boolean {
		if inputs.len == 0 {
			return identity(kind)
		}
		mut best := 0
		for i in 1 .. inputs.len {
			if inputs[i].weight >= inputs[best].weight {
				best = i
			}
		}
		return inputs[best].value
	}
	mut value := identity(kind)
	for input in inputs {
		if input.additive {
			value = add_weighted(value, input.value, input.weight)
		} else {
			value = interpolate(value, input.value, input.weight)
		}
	}
	return value
}

// add_weighted is one additive step of `blend`.
fn add_weighted(acc AnimValue, v AnimValue, w f32) AnimValue {
	match acc.kind {
		.quat {
			return from_quat(math.quat_identity.slerp(v.quat(), w) * acc.quat())
		}
		.rot2 {
			return from_rot2(math.rot2_identity.slerp(v.rot2(), w) * acc.rot2())
		}
		.boolean {
			return blend(.boolean, [BlendInput{1, acc, true}, BlendInput{w, v, true}])
		}
		else {
			mut out := acc
			for i in 0 .. acc.kind.width() {
				out.v[i] += w * v.v[i]
			}
			return out
		}
	}
}

// cubic_spline_interpolation is the glTF cubic Hermite step Bevy's
// keyframe curves use (`gltf_curves.rs`), on one f32 component.
@[inline]
fn cubic_spline_interpolation(value_start f32, tangent_out_start f32, tangent_in_end f32, value_end f32,
	lerp f32, step_duration f32) f32 {
	cx := (2.0 * lerp + -3.0) * lerp
	cy := (1.0 * lerp + -2.0) * lerp
	cz := (-2.0 * lerp + 3.0) * lerp
	cw := (1.0 * lerp + -1.0) * lerp
	return value_start * (cx * lerp + 1.0) + tangent_out_start * step_duration * lerp * (cy + 1.0) +
		value_end * lerp * cz + tangent_in_end * step_duration * lerp * cw
}

// interpolate_with_cubic_bezier evaluates the cubic Bézier between `p0`
// and `p3` with derivatives `d0` and `d3` using only additive blending and
// interpolation (Bevy's `interpolate_with_cubic_bezier`).
pub fn interpolate_with_cubic_bezier(p0 AnimValue, d0 AnimValue, d3 AnimValue, p3 AnimValue, t f32, duration f32) AnimValue {
	p1 := blend(p0.kind, [BlendInput{duration / 3.0, d0, true}, BlendInput{1.0, p0, true}])
	p2 := blend(p0.kind, [BlendInput{duration / -3.0, d3, true}, BlendInput{1.0, p3, true}])
	p0p1 := interpolate(p0, p1, t)
	p1p2 := interpolate(p1, p2, t)
	p2p3 := interpolate(p2, p3, t)
	p0p1p2 := interpolate(p0p1, p1p2, t)
	p1p2p3 := interpolate(p1p2, p2p3, t)
	return interpolate(p0p1p2, p1p2p3, t)
}
