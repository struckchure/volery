// volery.log: Bevy's `bevy_log` (tracing + EnvFilter + fmt) as a
// process-global logger with a compiled filter and a list of sinks.
// Spec: docs/phases/phase-01-foundation-libraries.md §3.7; notes in README.md.
//
// Each module declares its target once and logs through it:
//
//	import volery.log as vlog
//
//	const log = vlog.target('volery.render')
//
//	fn load(path string) {
//		log.info('loading ${path}')
//		log.warn_once('fallback font in use')
//	}
@[has_globals]
module log

import os
import sync
import sync.stdatomic
import time

// Level is a record's severity, most severe first (tracing's order).
pub enum Level {
	error = 1
	warn
	info
	debug
	trace
}

// padded returns the level as tracing's fmt layer prints it, five
// characters wide (`ERROR`, ` WARN`, ` INFO`, `DEBUG`, `TRACE`).
pub fn (l Level) padded() string {
	return match l {
		.error { 'ERROR' }
		.warn { ' WARN' }
		.info { ' INFO' }
		.debug { 'DEBUG' }
		.trace { 'TRACE' }
	}
}

// color returns the ANSI colour tracing's fmt layer uses for the level.
fn (l Level) color() string {
	return match l {
		.error { '\e[31m' }
		.warn { '\e[33m' }
		.info { '\e[32m' }
		.debug { '\e[34m' }
		.trace { '\e[35m' }
	}
}

// LogConfig is Bevy's `LogPlugin` configuration.
@[params]
pub struct LogConfig {
pub:
	// level is the default level, written before `filter` (Bevy's `level`).
	level Level = .info
	// filter holds directives such as `volery.render=warn` (Bevy's `filter`).
	filter string = default_filter
	// sinks receive the records; empty means one `stderr_sink()`.
	sinks []LogSink
	// read_env appends `RUST_LOG` and then `VOLERY_LOG` to the filter.
	read_env bool = true
}

// LogError reports a logger that cannot be installed.
pub struct LogError {
	Error
pub:
	message string
}

// msg describes the error.
pub fn (e LogError) msg() string {
	return e.message
}

// LoggerState is the process-global logger. `mu` guards every field except
// `max_level`, which is read without the lock on the fast path.
struct LoggerState {
mut:
	installed bool
	filter    Filter
	sinks     []LogSink
	once      map[string]bool
	spans     map[u64][]string // span names per thread, outermost first
	// max_level is the most verbose level any target passes, 0 when no
	// logger is installed; checked atomically before taking the lock.
	max_level u64
}

__global log_mu = sync.new_mutex()
__global log_state = LoggerState{}

// install sets up the process-global logger, as Bevy's `LogPlugin` does.
// Calling it again while a logger is installed returns an error and changes
// nothing (Bevy logs the error and carries on; it never panics). Problems in
// the filter string or in `RUST_LOG` / `VOLERY_LOG` are printed on stderr and
// the bad parts ignored.
pub fn install(cfg LogConfig) ! {
	log_mu.lock()
	if log_state.installed {
		log_mu.unlock()
		return LogError{
			message: 'a global logger is already installed; this one is ignored'
		}
	}
	mut rust_log := ''
	mut volery_log := ''
	$if !freestanding {
		// No environment without an OS.
		if cfg.read_env {
			rust_log = os.getenv('RUST_LOG')
			volery_log = os.getenv('VOLERY_LOG')
		}
	}
	res := build_filter(cfg.level, cfg.filter, rust_log, volery_log)
	mut sinks := cfg.sinks.clone()
	if sinks.len == 0 {
		sinks << LogSink(stderr_sink())
	}
	log_state.installed = true
	log_state.filter = res.filter
	log_state.sinks = sinks
	stdatomic.store_u64(&log_state.max_level, u64(res.filter.max_level()))
	log_mu.unlock()
	for w in res.warnings {
		eprintln('volery.log: ${w}')
	}
}

// is_installed reports whether a global logger is installed.
pub fn is_installed() bool {
	log_mu.lock()
	defer {
		log_mu.unlock()
	}
	return log_state.installed
}

// reset removes the global logger and forgets every `*_once` flag and open
// span, so a test can install its own. Not for use in programs.
pub fn reset() {
	log_mu.lock()
	stdatomic.store_u64(&log_state.max_level, 0)
	log_state = LoggerState{}
	log_mu.unlock()
}

// current_filter returns the installed filter (the default filter when none
// is installed).
pub fn current_filter() Filter {
	log_mu.lock()
	defer {
		log_mu.unlock()
	}
	return log_state.filter
}

// enabled reports whether a record from `target` at `level` would be
// logged. Without a logger nothing is (as in Bevy without `LogPlugin`).
pub fn enabled(target string, level Level) bool {
	$if volery_log_max_info ? {
		if int(level) > int(Level.info) {
			return false
		}
	}
	if u64(level) > stdatomic.load_u64(&log_state.max_level) {
		return false
	}
	log_mu.lock()
	defer {
		log_mu.unlock()
	}
	return log_state.filter.enabled(target, level)
}

// emit logs `msg` from `target` at `level` if the filter passes it.
pub fn emit(target string, level Level, msg string) {
	if u64(level) > stdatomic.load_u64(&log_state.max_level) {
		return
	}
	now := time.utc()
	log_mu.lock()
	defer {
		log_mu.unlock()
	}
	if !log_state.filter.enabled(target, level) {
		return
	}
	rec := LogRecord{
		level:   level
		target:  target
		message: msg
		spans:   log_state.spans[sync.thread_id()] or { []string{} }.clone()
		time:    now
	}
	for mut s in log_state.sinks {
		s.write(&rec)
	}
}

// first_time reports whether `key` has not been seen before, and marks it.
// Like Bevy's `OnceFlag`, the flag is spent even if the filter then drops
// the record.
fn first_time(key string) bool {
	log_mu.lock()
	defer {
		log_mu.unlock()
	}
	if key in log_state.once {
		return false
	}
	log_state.once[key] = true
	return true
}

// Target logs records under one target name, normally the module's full
// path: `const log = vlog.target('volery.render')`. V binds `@MOD` in a
// default argument where the function is defined, and `@MOD` is only the last
// part of the path (`render`), so each module spells its target out.
pub struct Target {
pub:
	name string
}

// target creates a Target named `name` (usually the module's full path).
pub fn target(name string) Target {
	return Target{name}
}

// enabled reports whether a record at `level` from this target would be
// logged; use it to skip building expensive messages (V has no lazy
// formatting). With `-d volery_log_max_info`, `.debug` and `.trace` are
// constant false, so the guarded code is compiled out.
pub fn (t Target) enabled(level Level) bool {
	return enabled(t.name, level)
}

// log logs `msg` at `level`.
pub fn (t Target) log(level Level, msg string) {
	$if volery_log_max_info ? {
		if int(level) > int(Level.info) {
			return
		}
	}
	emit(t.name, level, msg)
}

// error logs `msg` at the error level (Bevy's `error!`).
pub fn (t Target) error(msg string) {
	emit(t.name, .error, msg)
}

// warn logs `msg` at the warn level (Bevy's `warn!`).
pub fn (t Target) warn(msg string) {
	emit(t.name, .warn, msg)
}

// info logs `msg` at the info level (Bevy's `info!`).
pub fn (t Target) info(msg string) {
	emit(t.name, .info, msg)
}

// debug logs `msg` at the debug level (Bevy's `debug!`); removed by
// `-d volery_log_max_info`.
pub fn (t Target) debug(msg string) {
	$if volery_log_max_info ? {
		return
	}
	emit(t.name, .debug, msg)
}

// trace logs `msg` at the trace level (Bevy's `trace!`); removed by
// `-d volery_log_max_info`.
pub fn (t Target) trace(msg string) {
	$if volery_log_max_info ? {
		return
	}
	emit(t.name, .trace, msg)
}

// log_once logs `msg` at `level` the first time this target logs this
// message at this level, and never again (Bevy's `*_once!`, keyed by message
// because V cannot see the call site; use `log_once_at` to key by call site).
pub fn (t Target) log_once(level Level, msg string) {
	$if volery_log_max_info ? {
		if int(level) > int(Level.info) {
			return
		}
	}
	if first_time('${t.name}|${int(level)}|m|${msg}') {
		emit(t.name, level, msg)
	}
}

// log_once_at logs `msg` at `level` the first time it is called with this
// `site`, normally `@FILE_LINE` (Bevy's `*_once!`, per call site). Use it
// when the message changes between calls.
pub fn (t Target) log_once_at(site string, level Level, msg string) {
	$if volery_log_max_info ? {
		if int(level) > int(Level.info) {
			return
		}
	}
	if first_time('${t.name}|${int(level)}|s|${site}') {
		emit(t.name, level, msg)
	}
}

// error_once logs `msg` at the error level once (Bevy's `error_once!`).
pub fn (t Target) error_once(msg string) {
	t.log_once(.error, msg)
}

// warn_once logs `msg` at the warn level once (Bevy's `warn_once!`).
pub fn (t Target) warn_once(msg string) {
	t.log_once(.warn, msg)
}

// info_once logs `msg` at the info level once (Bevy's `info_once!`).
pub fn (t Target) info_once(msg string) {
	t.log_once(.info, msg)
}

// debug_once logs `msg` at the debug level once (Bevy's `debug_once!`).
pub fn (t Target) debug_once(msg string) {
	t.log_once(.debug, msg)
}

// trace_once logs `msg` at the trace level once (Bevy's `trace_once!`).
pub fn (t Target) trace_once(msg string) {
	t.log_once(.trace, msg)
}
