module animation

import volery.pkg.ecs
import volery.pkg.mesh

// StackElement is a value on an evaluator's stack, with the weight and
// the node that pushed it (Bevy's `BasicAnimationCurveEvaluatorStackElement`).
struct StackElement {
	value  AnimValue
	weight f32
	node   u32
}

struct WeightsElement {
	weight f32
	node   u32
}

// Evaluator blends the values of one property (D19: one evaluator per
// property, keyed by an integer, instead of Bevy's boxed
// `AnimationCurveEvaluator`s found by `TypeId`). A field evaluator holds a
// stack of `AnimValue`s; the morph weights evaluator holds flat weights.
struct Evaluator {
mut:
	key     u64
	weights bool
	field   AnimatedField
	comp_id ecs.ComponentId
	has_id  bool
	// field evaluator
	stack      []StackElement
	has_reg    bool
	reg_value  AnimValue
	reg_weight f32
	// weights evaluator (Bevy's `WeightsCurveEvaluator`)
	wstack      []f32
	wnodes      []WeightsElement
	wreg        []f32
	has_wreg    bool
	wreg_weight f32
	morph_count int
}

// apply samples the curve at `t` and pushes it (Bevy's `AnimationCurve::apply`).
fn (mut e Evaluator) apply(vc &VariableCurve, t f32, weight f32, node u32) {
	if e.weights {
		data := vc.data as WideKeyframeCurve
		at := e.wstack.len
		for _ in 0 .. data.width {
			e.wstack << f32(0)
		}
		data.sample_into(t, mut e.wstack, at)
		e.morph_count = data.width
		e.wnodes << WeightsElement{weight, node}
		return
	}
	e.stack << StackElement{vc.data.sample_clamped(t), weight, node}
}

// combine pops the node's value into the blend register: the first one
// initialises it, later ones fold in as a running weighted average, or
// add when `additive` (Bevy's `combine`).
fn (mut e Evaluator) combine(node u32, additive bool) {
	if e.weights {
		e.combine_weights(node, additive)
		return
	}
	if e.stack.len == 0 || e.stack.last().node != node {
		return
	}
	top := e.stack.pop()
	if !e.has_reg {
		e.has_reg = true
		e.reg_weight = top.weight
		e.reg_value = if additive {
			blend(top.value.kind, [BlendInput{top.weight, top.value, true}])
		} else {
			top.value
		}
		return
	}
	e.reg_weight += top.weight
	if additive {
		e.reg_value = blend(top.value.kind, [BlendInput{1.0, e.reg_value, true},
			BlendInput{top.weight, top.value, true}])
	} else {
		e.reg_value = interpolate(e.reg_value, top.value, top.weight / e.reg_weight)
	}
}

fn (mut e Evaluator) combine_weights(node u32, additive bool) {
	if e.wnodes.len == 0 || e.wnodes.last().node != node {
		return
	}
	top := e.wnodes.pop()
	start := e.wstack.len - e.morph_count
	src := e.wstack[start..].clone()
	e.wstack.trim(start)
	if !e.has_wreg {
		e.has_wreg = true
		e.wreg_weight = top.weight
		e.wreg = if additive { src.map(it * top.weight) } else { src }
		return
	}
	e.wreg_weight += top.weight
	n := if src.len < e.wreg.len { src.len } else { e.wreg.len }
	for i in 0 .. n {
		if additive {
			e.wreg[i] += src[i] * top.weight
		} else {
			t := top.weight / e.wreg_weight
			e.wreg[i] = e.wreg[i] * (1.0 - t) + src[i] * t
		}
	}
}

// push_blend_register pushes the register's value as the node's result.
fn (mut e Evaluator) push_blend_register(weight f32, node u32) {
	if e.weights {
		if e.has_wreg {
			e.has_wreg = false
			e.wstack << e.wreg
			e.wreg = []
			e.wnodes << WeightsElement{weight, node}
		}
		return
	}
	if e.has_reg {
		e.has_reg = false
		e.stack << StackElement{e.reg_value, weight, node}
	}
}

// commit writes the final value into the target's component (Bevy's
// `commit`). A missing component is reported once per evaluator.
fn (mut e Evaluator) commit(mut w ecs.World, entity ecs.Entity) ! {
	if e.weights {
		defer {
			e.wstack.clear()
			e.wnodes.clear()
		}
		if e.wstack.len == 0 {
			return
		}
		if !e.has_id {
			e.comp_id = w.register_component[mesh.MorphWeights]()
			e.has_id = true
		}
		p := w.get_mut_by_id(entity, e.comp_id) or {
			return error('component mesh.MorphWeights not present')
		}
		mut mw := unsafe { &mesh.MorphWeights(p) }
		first := e.wstack.len - e.morph_count
		for i in 0 .. e.morph_count {
			if i >= mw.weights.len {
				break
			}
			mw.weights[i] = e.wstack[first + i]
		}
		return
	}
	defer {
		e.stack.clear()
	}
	if e.stack.len == 0 {
		return error('inconsistent evaluator for `${e.field.field_name}`')
	}
	value := e.stack.last().value
	if !e.has_id {
		e.comp_id = e.field.register(mut w)
		e.has_id = true
	}
	p := w.get_mut_by_id(entity, e.comp_id) or {
		return error('component ${e.field.component_name} not present')
	}
	value.write(unsafe { voidptr(u64(p) + u64(e.field.offset)) })
}

// EvaluationState holds the evaluators across targets and frames (Bevy's
// `AnimationEvaluationState`; one per system, as `animate_targets` runs on
// one thread).
pub struct EvaluationState {
mut:
	evaluators []Evaluator
	by_key     map[u64]int
	current    []int
	is_current []bool
}

fn (mut s EvaluationState) evaluator_for(vc &VariableCurve) int {
	key := vc.evaluator_key()
	mut i := s.by_key[key] or { -1 }
	if i < 0 {
		i = s.evaluators.len
		s.evaluators << Evaluator{
			key:     key
			weights: vc.weights
			field:   vc.field
		}
		s.is_current << false
		s.by_key[key] = i
	}
	if !s.is_current[i] {
		s.is_current[i] = true
		s.current << i
	}
	return i
}

fn (mut s EvaluationState) blend_all(node u32) {
	for i in s.current {
		s.evaluators[i].combine(node, false)
	}
}

fn (mut s EvaluationState) add_all(node u32) {
	for i in s.current {
		s.evaluators[i].combine(node, true)
	}
}

fn (mut s EvaluationState) push_blend_register_all(weight f32, node u32) {
	for i in s.current {
		s.evaluators[i].push_blend_register(weight, node)
	}
}

fn (mut s EvaluationState) commit_all(mut w ecs.World, entity ecs.Entity) {
	for i in s.current {
		s.evaluators[i].commit(mut w, entity) or {
			anim_log.warn('Animation application failed: ${err.msg()}')
		}
		s.is_current[i] = false
	}
	s.current.clear()
}
