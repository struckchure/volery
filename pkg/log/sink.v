module log

import os
import time

// LogRecord is one message as the sinks receive it.
pub struct LogRecord {
pub:
	level   Level
	target  string
	message string
	spans   []string // names of the spans the thread is in, outermost first
	time    time.Time
}

// LogSink receives every record that passes the filter. The logger calls
// sinks one record at a time under its lock, so a sink needs no locking of
// its own.
pub interface LogSink {
mut:
	write(rec &LogRecord)
}

// StderrSink writes records to stderr in tracing's fmt layout, which Bevy
// uses: `2026-11-11T09:30:00.123456Z  INFO outer:inner: volery.render: message`.
pub struct StderrSink {
pub:
	color bool
}

// stderr_sink creates the default sink. Colour is on when stderr is a
// terminal and `NO_COLOR` is unset or empty (https://no-color.org).
pub fn stderr_sink() &StderrSink {
	$if freestanding {
		// No terminal or environment: plain text through V's bare eprint.
		return &StderrSink{}
	} $else {
		return &StderrSink{
			color: os.getenv('NO_COLOR') == '' && os.is_atty(2) > 0
		}
	}
}

// write prints the record on stderr.
pub fn (mut s StderrSink) write(rec &LogRecord) {
	eprintln(format_record(rec, s.color))
}

// format_record lays a record out as tracing's fmt layer does, with ANSI
// colours when `color` is set: dim timestamp and target, coloured level,
// bold span names.
pub fn format_record(rec &LogRecord, color bool) string {
	ts := rec.time.format_rfc3339_micro()
	lvl := rec.level.padded()
	mut sb := []string{cap: 5}
	if color {
		sb << '\e[2m${ts}\e[0m ${rec.level.color()}${lvl}\e[0m '
	} else {
		sb << '${ts} ${lvl} '
	}
	for name in rec.spans {
		sb << if color { '\e[1m${name}\e[0m:' } else { '${name}:' }
	}
	if rec.spans.len > 0 {
		sb << ' '
	}
	if color {
		sb << '\e[2m${rec.target}:\e[0m ${rec.message}'
	} else {
		sb << '${rec.target}: ${rec.message}'
	}
	return sb.join('')
}

// CaptureSink keeps every record, for tests: pass `&CaptureSink{}` to
// `install` and read `records` afterwards.
pub struct CaptureSink {
pub mut:
	records []LogRecord
}

// write keeps the record.
pub fn (mut s CaptureSink) write(rec &LogRecord) {
	s.records << *rec
}

// messages returns the captured messages in order.
pub fn (s &CaptureSink) messages() []string {
	return s.records.map(it.message)
}

// clear forgets the captured records.
pub fn (mut s CaptureSink) clear() {
	s.records.clear()
}
