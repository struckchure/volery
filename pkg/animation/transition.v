module animation

import time

// AnimationTransition is an animation fading out (Bevy's).
pub struct AnimationTransition {
pub mut:
	current_weight         f32
	weight_decline_per_sec f32
	animation              AnimationNodeIndex
}

// AnimationTransitions cross-fades a player's animations (Bevy's
// component): the newest transition takes the weight it wants, the older
// ones share what is left, and the main animation gets the rest.
pub struct AnimationTransitions {
pub mut:
	main_animation ?AnimationNodeIndex
	transitions    []AnimationTransition
}

// play starts `new_animation` as the main animation, fading the previous
// one out over `duration` (Bevy's `AnimationTransitions::play`).
pub fn (mut t AnimationTransitions) play(mut player AnimationPlayer, new_animation AnimationNodeIndex, duration time.Duration) &ActiveAnimation {
	if old := t.main_animation {
		if a := player.animation(old) {
			if !a.is_paused() {
				t.transitions << AnimationTransition{
					current_weight:         a.weight
					weight_decline_per_sec: f32(1.0 / duration.seconds())
					animation:              old
				}
			}
		}
	}
	t.main_animation = new_animation
	t.transitions = t.transitions.filter(it.animation != new_animation)
	return player.start(new_animation)
}

// get_main_animation returns the main animation.
pub fn (t &AnimationTransitions) get_main_animation() ?AnimationNodeIndex {
	return t.main_animation
}

// advance updates the weights by `delta` seconds (Bevy's
// `advance_transitions`, for one player).
pub fn (mut t AnimationTransitions) advance(mut player AnimationPlayer, delta f32) {
	mut remaining := f32(1.0)
	for i := t.transitions.len - 1; i >= 0; i-- {
		mut tr := &t.transitions[i]
		w := tr.current_weight - tr.weight_decline_per_sec * delta
		tr.current_weight = if w > 0.0 { w } else { 0.0 }
		mut a := player.animation(tr.animation) or { continue }
		a.weight = tr.current_weight * remaining
		remaining -= a.weight
	}
	if main := t.main_animation {
		if mut a := player.animation(main) {
			a.weight = remaining
		}
	}
}

// expire stops the animations whose transitions ended (Bevy's
// `expire_completed_transitions`, for one player).
pub fn (mut t AnimationTransitions) expire(mut player AnimationPlayer) {
	mut kept := []AnimationTransition{cap: t.transitions.len}
	for tr in t.transitions {
		if tr.current_weight <= 0.0 {
			player.stop(tr.animation)
		} else {
			kept << tr
		}
	}
	t.transitions = kept
}
