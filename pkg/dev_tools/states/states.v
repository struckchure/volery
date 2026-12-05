// Port of Bevy 0.20's `bevy_dev_tools/src/states.rs`: log state
// transitions.
//
// Divergence: Volery's `StateTransitionEvent` has no
// `allow_same_state_transitions`, so the "(disallowing same-state
// transitions)" note is never printed.
module states

import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.pkg.state

const logger = vlog.target('volery.dev_tools.states')

// LogTransitions logs the last transition of `S` each frame (Bevy's
// `log_transitions::<S>` system). Add it with `log_transitions[S]()`.
pub struct LogTransitions[S] {
mut:
	transitions ecs.MessageReader[state.StateTransitionEvent[S]]
}

fn (mut s LogTransitions[S]) run() ! {
	events := s.transitions.read()
	if events.len == 0 {
		return
	}
	logger.info(transition_line[S](events.last()))
}

// transition_line formats a transition as Bevy does:
// `<type> transition: Some(A) => Some(B)`.
pub fn transition_line[S](t state.StateTransitionEvent[S]) string {
	return '${S.name} transition: ${option_text(t.exited)} => ${option_text(t.entered)}'
}

fn option_text[S](v ?S) string {
	if x := v {
		return 'Some(${x})'
	}
	return 'None'
}

// log_transitions returns the system that logs transitions of `S`, for
// `app.add_systems(app.update, states.log_transitions[MyState]())`.
pub fn log_transitions[S]() ecs.SystemConfig {
	return ecs.system(LogTransitions[S]{})
}
