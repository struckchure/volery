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
// context lines added on the way up (oldest first), a severity and an
// optional cause, matched with `is` (Bevy's `downcast_ref`).
pub struct EcsError {
	Error
pub:
	message  string
	context  []string
	severity Severity = .panic
	cause    ?IError
}

// msg returns the error as Bevy displays it (see `display`), without the
// trailing newline.
pub fn (e EcsError) msg() string {
	return e.display().trim_right('\n')
}

// display formats the error as Bevy does: the message; with one context
// line, `context: message`; with more, the newest context, a blank line,
// `Caused by:` and the older lines and the message, tab-indented.
pub fn (e EcsError) display() string {
	if e.context.len == 0 {
		return '${e.message}\n'
	}
	if e.context.len == 1 {
		return '${e.context[0].trim_space()}: ${e.message}\n'
	}
	mut out := '${e.context.last().trim_space()}\n\nCaused by:\n'
	for i := e.context.len - 2; i >= 0; i-- {
		out += '\t${e.context[i].trim_space()}\n'
	}
	out += '\t${e.message}\n'
	return out
}

// has_cause reports whether the error was built from another error.
pub fn (e EcsError) has_cause() bool {
	return e.cause != none
}

// ecs_error makes an `EcsError` with a severity.
pub fn ecs_error(severity Severity, message string) EcsError {
	return EcsError{
		message:  message
		severity: severity
	}
}

// with_context adds a context line to `err` (Bevy's `.context(..)`): an
// `EcsError` keeps its message, severity and cause; any other error becomes
// the cause of a new `EcsError`.
pub fn with_context(err IError, context string) EcsError {
	if err is EcsError {
		mut ctx := err.context.clone()
		ctx << context
		return EcsError{
			message:  err.message
			context:  ctx
			severity: err.severity
			cause:    err.cause
		}
	}
	return EcsError{
		message: err.msg()
		context: [context]
		cause:   err
	}
}

// ensure returns an `EcsError` with `message` (at `severity`, `.panic` by
// default) when `cond` is false (Bevy's `ensure!`).
pub fn ensure(cond bool, message string, severity Severity) ! {
	if !cond {
		return EcsError{
			message:  message
			severity: severity
		}
	}
}

// handler_message is the message the default error handler panics or logs
// with (Bevy's handler: "Encountered an error in system `name`: …").
pub fn handler_message(err IError, system string) string {
	return 'Encountered an error in system `${system}`: ${err.msg()}'
}

// ErrorContextKind says where an error came from (Bevy's `ErrorContext`
// variants).
pub enum ErrorContextKind {
	system
	run_condition
	command
	observer
}

// ErrorContext names the source of an error passed to a handler.
pub struct ErrorContext {
pub:
	kind ErrorContextKind
	name string
}

// ErrorHandler handles an error with its context.
pub type ErrorHandler = fn (err IError, ctx ErrorContext)

// FallbackErrorHandler is the world's error handler (Bevy's resource of the
// same name). Schedules read it once per run; without it they use
// `default_error_handler`.
pub struct FallbackErrorHandler {
pub:
	handler ErrorHandler = default_handler
}

// default_handler is `default_error_handler` with a context.
pub fn default_handler(err IError, ctx ErrorContext) {
	default_error_handler(err, ctx.name)
}

fn log_handler(err IError, ctx ErrorContext, level Severity) {
	if err is Skipped {
		return
	}
	msg := handler_message(err, ctx.name)
	match level {
		.panic { panic(msg) }
		.error { logger.error(msg) }
		.warning { logger.warn(msg) }
		.info { logger.info(msg) }
		.debug, .trace { logger.debug(msg) }
		.ignore {}
	}
}

// panic_handler panics on every error but `Skipped` (Bevy's `panic`).
pub fn panic_handler(err IError, ctx ErrorContext) {
	log_handler(err, ctx, .panic)
}

// error_handler logs errors at error level (Bevy's `error`).
pub fn error_handler(err IError, ctx ErrorContext) {
	log_handler(err, ctx, .error)
}

// warn_handler logs errors at warn level (Bevy's `warn`).
pub fn warn_handler(err IError, ctx ErrorContext) {
	log_handler(err, ctx, .warning)
}

// info_handler logs errors at info level (Bevy's `info`).
pub fn info_handler(err IError, ctx ErrorContext) {
	log_handler(err, ctx, .info)
}

// debug_handler logs errors at debug level (Bevy's `debug`).
pub fn debug_handler(err IError, ctx ErrorContext) {
	log_handler(err, ctx, .debug)
}

// ignore_handler drops errors (Bevy's `ignore`).
pub fn ignore_handler(_ IError, _ ErrorContext) {}
