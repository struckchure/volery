# volery.pkg.log

Bevy 0.20's `bevy_log`: a process-global logger with a compiled filter and a list of sinks, standing in for tracing's subscriber, `EnvFilter` and fmt layer. Spec: [Phase 1](../docs/phases/phase-01-foundation-libraries.md) §3.7; Bevy reference: `docs/bevy/03` §9.

```v
import volery.pkg.log as vlog

const log = vlog.target('volery.render') // one target per module, full path

fn main() {
	vlog.install(filter: 'volery.pkg.render=warn')! // Bevy's LogPlugin { level, filter }
	log.info('loading level 1')
	s := log.span('extract')
	defer { s.exit() }
	log.warn_once('fallback font in use')
	if log.enabled(.debug) {
		log.debug(expensive_report())
	}
}
```

```sh
v -W test log
RUST_LOG=volery.render=debug v run game.v    # or VOLERY_LOG, which wins over RUST_LOG
```

| File | What |
|---|---|
| `log.v` | `Level`, `install` / `reset`, the global state, `Target` and its level and `*_once` methods |
| `filter.v` | `LevelFilter`, `Directive`, `Filter`, `parse_filter`, `build_filter` (Bevy's filter rules) |
| `sink.v` | `LogRecord`, the `LogSink` interface, `StderrSink` (tracing's fmt layout, `NO_COLOR`), `CaptureSink` for tests |
| `span.v` | `Span`: per-thread span stacks |
| `testdata/logprog.v` | Fixture the tests build with and without `-d volery_log_max_info` |

## Behaviour

- **Install:** `install(LogConfig{level, filter, sinks, read_env})` sets up the process-global logger. With no sinks it uses `stderr_sink()`. Calling `install` again returns a `LogError` and changes nothing; it never panics (Bevy logs an error and carries on). `reset()` uninstalls and forgets `*_once` flags and spans, for tests.
- **Before `install`, nothing is logged**, as in Bevy without `LogPlugin` (tracing has no subscriber).
- **Filter** (`bevy_log/src/lib.rs:422-450`):
  - `"{level},{filter}"` is parsed leniently: each bad directive is printed on stderr (`volery.pkg.log: ignoring …`) and skipped, as EnvFilter's `parse_lossy` does.
  - Then `RUST_LOG`'s directives, then `VOLERY_LOG`'s, are appended, so the environment wins per target.
  - An environment value with any bad directive is printed on stderr and ignored as a whole, as Bevy does.
  - Directive syntax is EnvFilter's: `level`, `target`, `target=level`. Levels are `off`, `error`, `warn`, `info`, `debug`, `trace` in any case, or `0`–`5`. The longest matching target wins, matched as a plain string prefix as tracing does (`volery.pkg.render` also matches `volery.render_graph`). A later directive for the same target replaces the earlier one.
- **Spans:** `t.span(name)` (info level; `span_at(level, name)` for others) enters a span on the calling thread until `exit()`. Records carry the thread's span names, and the stderr sink prints them before the target: `2026-11-11T09:30:00.123456Z  INFO extract:meshes: volery.pkg.render: hello`. A span the filter drops is not entered. Spans closed out of order are removed from wherever they are.
- **Stderr layout** follows tracing's fmt layer, which Bevy installs: UTC timestamp with microseconds, the level padded to five characters, the span path, the target, the message. Colours (dim timestamp and target, coloured level, bold spans) are on when stderr is a terminal and `NO_COLOR` is unset or empty.
- **`*_once`:** `error_once`, `warn_once`, `info_once`, `debug_once`, `trace_once` and `log_once(level, msg)` fire once per target, level and message. `log_once_at(@FILE_LINE, level, msg)` fires once per call site, for messages that change between calls. As with Bevy's `OnceFlag`, the flag is spent even if the filter drops the record.
- **Tracing (`-d volery_trace`, `-d volery_trace_chrome`, `-d volery_trace_tracy`: Bevy's `trace`, `trace_chrome`, `trace_tracy` features):** every entered span (log spans and `trace_span(name, cat, arg)`) is recorded as a begin and an end event, timestamped with the monotonic clock. `start_chrome_trace(path)` writes them as Trace Event Format JSON (`ph` B/E, `pid` 1, small per-thread ids, `ts` in microseconds; Perfetto and `chrome://tracing` read it); `LogPlugin` starts it in `-d volery_trace_chrome` builds from `chrome_trace`, then `TRACE_CHROME`, then `trace-<unix microseconds>.json`, and `finish_trace()` runs at app shutdown (and at exit) and closes spans still open. The engine records Bevy's spans: `frame`, `sub app` and `extract` (`app`), `schedule` (argument: the label), each system under its own name and `system_commands` (`ecs`), `prepare_view`, `main_pass` and each post-processing stage (`render`; hooks are anonymous, so stages stand in for Bevy's render-graph nodes). Without the flag `trace_span` returns an empty span and records nothing. Buffered events are written every 16384 events. With `-d volery_trace_tracy` each span is also a Tracy zone (its `name` argument as zone text) and each `App.update` ends with Tracy's `FrameMark`; the client (`internal/tracy`, built by `tools/deps.vsh --tracy`) is C++, so these builds link the C++ runtime and need `-cc cc` (tcc cannot link it). Without a profiler attached the client buffers events in memory, as Bevy's default `tracy-client` features do.
- **`-d volery_log_max_info`** makes `debug`, `trace`, their `*_once` forms and `enabled(.debug|.trace)` constant no-ops (`docs/features.md`).

## Thread safety

All state is in one `@[has_globals]` global behind a `sync.Mutex`: the filter, the sinks, the once flags and the span stacks (a map from `sync.thread_id()` to that thread's span names). Sinks are called one record at a time under the lock, so they need no locking of their own and lines never interleave. The most verbose level any target can pass is kept in an atomic `u64` (0 when no logger is installed), so a disabled level returns without taking the lock. Tests cover 8 threads logging 2000 records and racing on one `warn_once`.

## Divergences from Bevy

- **Targets are explicit.** V binds `@MOD` (and `@FILE_LINE`) in a default argument where the function is defined, including in `@[params]` structs (checked 2026-11-11), so a call cannot discover its module. Each module declares `const log = vlog.target('volery.render')` with its full path written out: `@MOD` is only the last part of the module path (`render` for `volery.render`, checked 2026-11-11), so targets are written out in full. Targets are V module paths (`volery.render`), not Rust's `bevy_render::view`.
- **`*_once` is keyed by message, not call site.** Bevy's `once!` puts a static flag at each call site; V has no macros and cannot see the caller. Two `warn_once` calls with the same message share a flag, and a message that changes on every call (`'frame ${n}'`) fires every time; use `log_once_at(@FILE_LINE, …)` for those.
- **No lazy formatting.** Rust's macros skip formatting a filtered message; in V the string is built before the call. Guard expensive messages with `log.enabled(.debug)`; with `-d volery_log_max_info` the guard is a constant and the block is compiled out.
- **`DEFAULT_FILTER` is empty.** Bevy's quiets wgpu, naga, symphonia and calloop, none of which Volery uses.
- **`VOLERY_LOG`** is read after `RUST_LOG`, so it wins. Each value is judged on its own: a bad `RUST_LOG` does not discard `VOLERY_LOG`.
- **Not supported:** span fields and span or field selectors in filters (`target[span{field}]=level`, rejected as invalid directives); record fields (Bevy's `info!(x = 1, "msg")`); the Android, wasm and iOS layers; Tracy's memory profiling (`trace_tracy_memory`); the `LogTracer` bridge. `custom_layer` / `fmt_layer` become custom `LogSink`s, whose `write(rec &LogRecord)` gets the level, target, message, span path and time.
- **`LogPlugin`** (Phase 2, T12) lives in the submodule `volery.pkg.log.plugin` (`log/plugin/`), because this module cannot import `volery.pkg.app`. Its fields are Bevy's: `level`, `filter`, `custom_layer` (a function returning an extra `LogSink`) and `fmt_layer` (one returning a sink that replaces the stderr one), plus `read_env` for tests. Adding it when a logger is installed logs Bevy's error, "Could not set global logger as it is already set. Consider disabling LogPlugin.", and changes nothing.
- **bevy_log has no unit tests.** `log_test.v` has 28 tests of our own for the filter rules, install and reset, spans, the stderr layout, `NO_COLOR`, the `*_once` rules, thread safety, and the `-d volery_log_max_info` and bad-environment behaviour through a fixture program.
