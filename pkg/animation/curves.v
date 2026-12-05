module animation

import math as stdmath
import volery.pkg.curve
import volery.pkg.ecs

// AnimatedField is an animatable field of a component (Bevy's
// `AnimatedField`, built by `animated_field!`). The field is found at
// compile time and kept as its byte offset, so a write is a copy into the
// component's storage. Its evaluator key is the component's type index and
// the field's index, as Bevy keys by `(TypeId, field index)`.
pub struct AnimatedField {
pub:
	component_type_idx int
	component_name     string
	field_index        int
	field_name         string
	offset             int
	kind               ValueKind
	register           fn (mut w ecs.World) ecs.ComponentId = unsafe { nil }
}

// animated_field returns the field `name` of component `C`, of value type
// `V` (Bevy's `animated_field!(C::name)`). It panics if `C` has no field
// of that name and type, which is a compile error in Bevy.
pub fn animated_field[C, V](name string) AnimatedField {
	c := C{}
	kind := value_kind[V]()
	want := field_type_idx(kind)
	mut offset := -1
	mut index := -1
	mut i := 0
	$for f in C.fields {
		// Compared at run time: `$if f.typ is V` misses aliases such as
		// `math.Vec3` (pinned V compiler).
		if f.name == name && (f.typ == typeof[V]().idx || f.typ == want) {
			offset = int(u64(voidptr(&c.$(f.name))) - u64(voidptr(&c)))
			index = i
		}
		i++
	}
	if offset < 0 {
		panic('animation: ${C.name} has no field `${name}` of type ${typeof[V]().name}')
	}
	return AnimatedField{
		component_type_idx: typeof[C]().idx
		component_name:     C.name
		field_index:        index
		field_name:         name
		offset:             offset
		kind:               kind
		register:           register_of[C]
	}
}

fn register_of[C](mut w ecs.World) ecs.ComponentId {
	return w.register_component[C]()
}

// evaluator_key is the field's evaluator id (Bevy's
// `EvaluatorId::ComponentField`).
pub fn (f &AnimatedField) evaluator_key() u64 {
	return (u64(u32(f.component_type_idx)) << 32) | u64(u32(f.field_index))
}

// weights_evaluator_key is the morph weights evaluator's id (Bevy's
// `EvaluatorId::Type(TypeId::of::<WeightsCurveEvaluator>())`); no field
// key has these high bits.
pub const weights_evaluator_key = u64(0xffff_ffff_ffff_fffe)

// Interpolation is how a keyframe curve goes from one key to the next.
pub enum Interpolation {
	linear // Bevy's `AnimatableKeyframeCurve` / glTF LINEAR
	step   // Bevy's `SteppedKeyframeCurve` / glTF STEP
	cubic  // Bevy's `CubicKeyframeCurve` / glTF CUBICSPLINE
}

// ConstantCurve holds one value over a domain (Bevy's `ConstantCurve`).
pub struct ConstantCurve {
pub:
	domain curve.Interval
	value  AnimValue
}

// KeyframeCurve is the built-in keyframe container of D19: sorted key
// times and their values, `width` f32 each, flat. A cubic curve stores
// three values per key, in-tangent, value, out-tangent, as glTF does.
pub struct KeyframeCurve {
pub:
	kind          ValueKind
	interpolation Interpolation
	times         []f32
	values        []f32
}

// WideKeyframeCurve animates `width` f32 together (morph target weights;
// Bevy's `WideLinearKeyframeCurve`, `WideSteppedKeyframeCurve`,
// `WideCubicKeyframeCurve`).
pub struct WideKeyframeCurve {
pub:
	interpolation Interpolation
	width         int
	times         []f32
	values        []f32
	// everywhere marks a constant curve (one key) defined for all times,
	// Bevy's `ConstantCurve::new(Interval::EVERYWHERE, weights)`.
	everywhere bool
}

// wide_constant_curve holds `weights` for all times.
pub fn wide_constant_curve(weights []f32) WideKeyframeCurve {
	return WideKeyframeCurve{
		interpolation: .step
		width:         weights.len
		times:         [f32(0)]
		values:        weights.clone()
		everywhere:    true
	}
}

// CustomCurve is a curve of the user's own type (D19's interface path):
// any domain, sampled already clamped to it.
pub interface CustomCurve {
	domain() curve.Interval
	sample_value(t f32) AnimValue
}

// CustomCurveBox holds a `CustomCurve` in `CurveData`.
pub struct CustomCurveBox {
pub:
	kind  ValueKind
	inner CustomCurve
}

// CurveData is the closed curve sum type of D19, replacing Bevy's
// `Box<dyn AnimationCurve>`.
pub type CurveData = ConstantCurve | CustomCurveBox | KeyframeCurve | WideKeyframeCurve

// VariableCurve is one curve of a clip with the property it animates
// (Bevy's `VariableCurve` holding an `AnimatableCurve` or `WeightsCurve`).
// A weights curve has no field: it drives `mesh.MorphWeights`.
pub struct VariableCurve {
pub:
	field   AnimatedField
	weights bool
	data    CurveData
}

// evaluator_key is the curve's evaluator id.
pub fn (c &VariableCurve) evaluator_key() u64 {
	if c.weights {
		return weights_evaluator_key
	}
	return c.field.evaluator_key()
}

// animatable_curve pairs a field with a built-in curve (Bevy's
// `AnimatableCurve::new`). It panics when their value types differ.
pub fn animatable_curve(field AnimatedField, data CurveData) VariableCurve {
	k := match data {
		ConstantCurve { data.value.kind }
		KeyframeCurve { data.kind }
		CustomCurveBox { data.kind }
		WideKeyframeCurve {
			panic('animation: a wide curve animates morph weights; use weights_curve')
		}
	}
	if k != field.kind {
		panic('animation: curve of ${k} for field `${field.field_name}` of ${field.kind}')
	}
	return VariableCurve{
		field: field
		data:  data
	}
}

// weights_curve drives `mesh.MorphWeights` (Bevy's `WeightsCurve`).
pub fn weights_curve(data WideKeyframeCurve) VariableCurve {
	return VariableCurve{
		weights: true
		data:    data
	}
}

// CurveAdapter wraps any `curve.Curve[V]` as a `CustomCurve`.
pub struct CurveAdapter[V] {
pub:
	inner curve.Curve[V]
}

// domain is the wrapped curve's domain.
pub fn (a CurveAdapter[V]) domain() curve.Interval {
	return a.inner.domain()
}

// sample_value samples the wrapped curve clamped to its domain.
pub fn (a CurveAdapter[V]) sample_value(t f32) AnimValue {
	return anim_value[V](a.inner.sample_unchecked(a.inner.domain().clamp(t)))
}

// animatable_curve_from pairs a field with any `curve.Curve[V]` (an
// easing curve, a sample curve, an adaptor), as Bevy's
// `AnimatableCurve::new` takes any `Curve<P::Property>`.
pub fn animatable_curve_from[V](field AnimatedField, c curve.Curve[V]) VariableCurve {
	return animatable_curve(field, CustomCurveBox{
		kind:  value_kind[V]()
		inner: CurveAdapter[V]{c}
	})
}

// constant_curve returns a constant curve over `domain`.
pub fn constant_curve[V](domain curve.Interval, value V) ConstantCurve {
	return ConstantCurve{domain, anim_value[V](value)}
}

// keyframe_curve builds a linear keyframe curve from times and values
// (Bevy's `AnimatableKeyframeCurve::new`): non-finite times are dropped,
// keys sorted by time and a repeated time keeps its first value. It fails
// with fewer than two distinct times (`curve.UnevenCoreError`).
pub fn keyframe_curve[V](times []f32, values []V) !KeyframeCurve {
	return keyframes_with[V](times, values, .linear)
}

// stepped_keyframe_curve is `keyframe_curve` holding each value until the
// next key (Bevy's `SteppedKeyframeCurve`).
pub fn stepped_keyframe_curve[V](times []f32, values []V) !KeyframeCurve {
	return keyframes_with[V](times, values, .step)
}

fn keyframes_with[V](times []f32, values []V, interp Interpolation) !KeyframeCurve {
	if times.len != values.len {
		return error('animation: ${times.len} times for ${values.len} values')
	}
	k := value_kind[V]()
	mut flat := []f32{cap: values.len * k.width()}
	for v in values {
		a := anim_value[V](v)
		for i in 0 .. k.width() {
			flat << a.v[i]
		}
	}
	return keyframes_from_flat(k, interp, times, flat)
}

// keyframes_from_flat builds a keyframe curve from flat values, `width`
// (three times that for cubic) per key, with `keyframe_curve`'s rules.
pub fn keyframes_from_flat(kind ValueKind, interp Interpolation, times []f32, values []f32) !KeyframeCurve {
	per := kind.width() * if interp == .cubic { 3 } else { 1 }
	if values.len != times.len * per {
		return error('animation: ${values.len} values for ${times.len} keys of ${per}')
	}
	ts, vs := sorted_keys(times, values, per)
	if ts.len < 2 {
		return curve.UnevenCoreError{
			samples: ts.len
		}
	}
	return KeyframeCurve{kind, interp, ts, vs}
}

// wide_keyframe_curve builds a morph weights curve; `width` is inferred
// from the value count (Bevy's `new_width_inferred`).
pub fn wide_keyframe_curve(interp Interpolation, times []f32, values []f32) !WideKeyframeCurve {
	if times.len == 0 {
		return curve.ChunkedUnevenCoreError{
			kind:    .not_enough_samples
			samples: 0
		}
	}
	div := times.len * if interp == .cubic { 3 } else { 1 }
	if values.len % div != 0 {
		return error('number of values (${values.len}) is not divisible by ${div}')
	}
	width := values.len / div
	if width == 0 {
		return curve.ChunkedUnevenCoreError{
			kind: .zero_width
		}
	}
	per := width * if interp == .cubic { 3 } else { 1 }
	ts, vs := sorted_keys(times, values, per)
	if ts.len < 2 {
		return curve.ChunkedUnevenCoreError{
			kind:    .not_enough_samples
			samples: ts.len
		}
	}
	return WideKeyframeCurve{interp, width, ts, vs, false}
}

// sorted_keys drops non-finite times, sorts the keys by time (stable) and
// keeps the first of repeated times, moving `per` values with each key.
fn sorted_keys(times []f32, values []f32, per int) ([]f32, []f32) {
	mut idx := []int{cap: times.len}
	for i, t in times {
		if !stdmath.is_nan(t) && !stdmath.is_inf(t, 0) {
			idx << i
		}
	}
	// insertion sort: stable, keys are few and usually sorted already
	for i in 1 .. idx.len {
		x := idx[i]
		mut j := i - 1
		for j >= 0 && times[idx[j]] > times[x] {
			idx[j + 1] = idx[j]
			j--
		}
		idx[j + 1] = x
	}
	mut ts := []f32{cap: idx.len}
	mut vs := []f32{cap: idx.len * per}
	for i in idx {
		if ts.len > 0 && ts.last() == times[i] {
			continue
		}
		ts << times[i]
		vs << values[i * per..(i + 1) * per]
	}
	return ts, vs
}

// domain returns the curve data's domain.
pub fn (d CurveData) domain() curve.Interval {
	return match d {
		ConstantCurve { d.domain }
		CustomCurveBox { d.inner.domain() }
		KeyframeCurve {
			curve.interval(d.times[0], d.times.last()) or { curve.interval_everywhere }
		}
		WideKeyframeCurve {
			if d.everywhere {
				curve.interval_everywhere
			} else {
				curve.interval(d.times[0], d.times.last()) or { curve.interval_everywhere }
			}
		}
	}
}

// sample_clamped samples a single-value curve at `t` clamped to its
// domain. A wide curve returns its first weight; use `sample_wide`.
// The receiver is a reference: by value, V copied the curve to the heap on
// every sample (its variants' methods take references).
pub fn (d &CurveData) sample_clamped(t f32) AnimValue {
	return match d {
		ConstantCurve { d.value }
		CustomCurveBox { d.inner.sample_value(t) }
		KeyframeCurve { d.sample(t) }
		WideKeyframeCurve {
			AnimValue{
				v: [d.sample_wide(t)[0], 0, 0, 0]!
			}
		}
	}
}

fn (c &KeyframeCurve) key(i int, slot int) AnimValue {
	w := c.kind.width()
	per := if c.interpolation == .cubic { 3 * w } else { w }
	base := i * per + slot * w
	mut out := AnimValue{
		kind: c.kind
	}
	for j in 0 .. w {
		out.v[j] = c.values[base + j]
	}
	return out
}

// sample samples the keyframes at `t`, clamped (Bevy's `sample_clamped`
// of `AnimatableKeyframeCurve`, `SteppedKeyframeCurve`,
// `CubicKeyframeCurve` and `CubicRotationCurve`).
pub fn (c &KeyframeCurve) sample(t f32) AnimValue {
	d := curve.uneven_interp(c.times, t)
	value_slot := if c.interpolation == .cubic { 1 } else { 0 }
	if d.kind != .between {
		return c.key(d.a, value_slot)
	}
	match c.interpolation {
		.linear {
			return interpolate(c.key(d.a, 0), c.key(d.b, 0), d.s)
		}
		.step {
			return if d.s >= 1.0 { c.key(d.b, 0) } else { c.key(d.a, 0) }
		}
		.cubic {
			u1 := c.key(d.a, 1)
			u2 := c.key(d.a, 2)
			v0 := c.key(d.b, 0)
			v1 := c.key(d.b, 1)
			dt := c.times[d.b] - c.times[d.a]
			mut out := AnimValue{
				kind: c.kind
			}
			for j in 0 .. c.kind.width() {
				out.v[j] = cubic_spline_interpolation(u1.v[j], u2.v[j], v0.v[j], v1.v[j],
					d.s, dt)
			}
			if c.kind == .quat {
				return from_quat(out.quat().normalize())
			}
			return out
		}
	}
}

// sample_wide samples every weight at `t`, clamped.
pub fn (c &WideKeyframeCurve) sample_wide(t f32) []f32 {
	mut out := []f32{len: c.width}
	c.sample_into(t, mut out, 0)
	return out
}

// sample_into writes the weights at `t` into `out[at..at + width]`.
fn (c &WideKeyframeCurve) sample_into(t f32, mut out []f32, at int) {
	d := curve.uneven_interp(c.times, t)
	w := c.width
	per := if c.interpolation == .cubic { 3 * w } else { w }
	if d.kind != .between {
		off := d.a * per + if c.interpolation == .cubic { w } else { 0 }
		for j in 0 .. w {
			out[at + j] = c.values[off + j]
		}
		return
	}
	a := d.a * per
	b := d.b * per
	match c.interpolation {
		.linear {
			for j in 0 .. w {
				x := c.values[a + j]
				y := c.values[b + j]
				out[at + j] = x * (1.0 - d.s) + y * d.s
			}
		}
		.step {
			src := if d.s >= 1.0 { b } else { a }
			for j in 0 .. w {
				out[at + j] = c.values[src + j]
			}
		}
		.cubic {
			dt := c.times[d.b] - c.times[d.a]
			for j in 0 .. w {
				out[at + j] = cubic_spline_interpolation(c.values[a + w + j], c.values[a + 2 * w + j],
					c.values[b + j], c.values[b + w + j], d.s, dt)
			}
		}
	}
}
