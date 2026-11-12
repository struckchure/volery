module ecs

// Severity says how serious an `EcsError` is; the default handler panics on
// `.panic` (D8). Bevy's default severity is `panic`.
pub enum Severity {
	panic
	error
	warning
	info
	debug
	trace
	ignore
}

// EcsError is the ECS's general error (Bevy's `BevyError`, D8): a message,
// context lines added on the way up, a severity and an optional cause.
pub struct EcsError {
	Error
pub:
	message  string
	context  []string
	severity Severity = .panic
	cause    ?IError
}

// msg returns the message.
pub fn (e EcsError) msg() string {
	return e.message
}
