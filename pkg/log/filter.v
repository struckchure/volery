module log

// Filter strings in tracing's `EnvFilter` directive syntax, as Bevy's
// `LogPlugin` uses them (bevy_log/src/lib.rs:422-450):
//
// | Directive | Meaning |
// |---|---|
// | `info` | default level for every target |
// | `volery.pkg.render=warn` | level for targets that start with `volery.pkg.render` |
// | `volery.pkg.render` | every level (`trace`) for those targets |
// | `volery.pkg.render=off` | nothing from those targets |
//
// Directives are separated by commas. The most specific (longest) matching
// target wins; a later directive for the same target replaces an earlier one,
// which is how `RUST_LOG` and `VOLERY_LOG` override the configured filter.
// Levels are case-insensitive and may also be written `0` (off) to `5` (trace).
// tracing's span and field selectors (`target[span{field}]=level`) are not
// supported and are reported as errors.

// default_filter is Bevy's `DEFAULT_FILTER` for Volery. Bevy's entries quiet
// wgpu, naga, symphonia and calloop, none of which Volery uses, so it is empty.
pub const default_filter = ''

// LevelFilter is a level threshold: a record passes when its level is at or
// below the threshold (`.off` passes nothing, `.trace` everything).
pub enum LevelFilter {
	off
	error
	warn
	info
	debug
	trace
}

// Directive sets the level for targets starting with `target` (an empty
// target sets the default level).
pub struct Directive {
pub:
	target string
	level  LevelFilter
}

// Filter decides which records are logged: a default level plus per-target
// directives, most specific first.
pub struct Filter {
pub:
	default_level LevelFilter = .info
	directives    []Directive // longest target first
}

// FilterError reports a directive that cannot be parsed.
pub struct FilterError {
	Error
pub:
	directive string
	reason    string
}

// msg describes the error.
pub fn (e FilterError) msg() string {
	return 'invalid filter directive `${e.directive}`: ${e.reason}'
}

// parse_level_filter parses `off`, `error`, `warn`, `info`, `debug`,
// `trace` (any case) or `0` to `5`.
pub fn parse_level_filter(s string) ?LevelFilter {
	return match s.to_lower() {
		'off', '0' { LevelFilter.off }
		'error', '1' { LevelFilter.error }
		'warn', '2' { LevelFilter.warn }
		'info', '3' { LevelFilter.info }
		'debug', '4' { LevelFilter.debug }
		'trace', '5' { LevelFilter.trace }
		else { none }
	}
}

// parse_directive parses one directive (`level`, `target`, or
// `target=level`).
pub fn parse_directive(s string) !Directive {
	d := s.trim_space()
	if d == '' {
		return FilterError{
			directive: s
			reason:    'empty directive'
		}
	}
	if d.contains('[') || d.contains('{') {
		return FilterError{
			directive: s
			reason:    'span and field filters are not supported'
		}
	}
	if d.contains('=') {
		tgt := d.all_before('=').trim_space()
		level_str := d.all_after('=').trim_space()
		if tgt == '' {
			return FilterError{
				directive: s
				reason:    'missing target before `=`'
			}
		}
		level := parse_level_filter(level_str) or {
			return FilterError{
				directive: s
				reason:    'unknown level `${level_str}`'
			}
		}
		return Directive{tgt, level}
	}
	if level := parse_level_filter(d) {
		return Directive{'', level}
	}
	// A bare target enables every level for it, as in EnvFilter.
	return Directive{d, .trace}
}

// add_directive returns the filter with `d` added: an empty target sets the
// default level, and a directive for a target already present replaces it.
pub fn (f Filter) add_directive(d Directive) Filter {
	if d.target == '' {
		return Filter{
			default_level: d.level
			directives:    f.directives
		}
	}
	mut ds := f.directives.filter(it.target != d.target)
	ds << d
	ds.sort_with_compare(fn (a &Directive, b &Directive) int {
		// Longest target first, so the first match is the most specific.
		return b.target.len - a.target.len
	})
	return Filter{
		default_level: f.default_level
		directives:    ds
	}
}

// parse_filter parses a comma-separated filter string, failing on the first
// invalid directive (EnvFilter's strict parse). Empty entries are skipped.
pub fn parse_filter(s string) !Filter {
	return Filter{}.add_directives(s)!
}

// add_directives adds each directive of the comma-separated `s`, failing on
// the first invalid one without changing the filter.
pub fn (f Filter) add_directives(s string) !Filter {
	mut out := f
	for part in s.split(',') {
		if part.trim_space() == '' {
			continue
		}
		out = out.add_directive(parse_directive(part)!)
	}
	return out
}

// add_directives_lossy adds the valid directives of `s` and returns a
// message for each invalid one (EnvFilter's `parse_lossy`).
pub fn (f Filter) add_directives_lossy(s string) (Filter, []string) {
	mut out := f
	mut warnings := []string{}
	for part in s.split(',') {
		if part.trim_space() == '' {
			continue
		}
		d := parse_directive(part) or {
			warnings << 'ignoring `${part.trim_space()}`: ${err.msg()}'
			continue
		}
		out = out.add_directive(d)
	}
	return out, warnings
}

// level_for returns the threshold that applies to `target`: the most
// specific directive whose target is a prefix of it, else the default.
// Matching is a plain string prefix, as in tracing.
pub fn (f &Filter) level_for(target string) LevelFilter {
	for d in f.directives {
		if target.starts_with(d.target) {
			return d.level
		}
	}
	return f.default_level
}

// enabled reports whether a record at `level` from `target` passes.
pub fn (f &Filter) enabled(target string, level Level) bool {
	return int(level) <= int(f.level_for(target))
}

// max_level returns the most verbose threshold any target can reach.
pub fn (f &Filter) max_level() LevelFilter {
	mut m := int(f.default_level)
	for d in f.directives {
		if int(d.level) > m {
			m = int(d.level)
		}
	}
	return unsafe { LevelFilter(m) }
}

// str formats the filter as a directive string (`info,volery.pkg.render=warn`).
pub fn (f Filter) str() string {
	mut parts := [f.default_level.str()]
	for d in f.directives {
		parts << '${d.target}=${d.level}'
	}
	return parts.join(',')
}

// FilterResult is a built filter and the problems found on the way, which
// `install` prints on stderr.
pub struct FilterResult {
pub:
	filter   Filter
	warnings []string
}

// build_filter builds the filter as Bevy's `LogPlugin::build_filter_layer`
// does: `"{level},{filter}"` parsed leniently (bad directives are reported
// and skipped), then each environment value appended after it so the
// environment wins per target. Volery reads `RUST_LOG` (as Bevy does) and
// then `VOLERY_LOG`, so `VOLERY_LOG` wins over both. An environment value
// with any invalid directive is reported and ignored as a whole, as in Bevy.
pub fn build_filter(level Level, filter string, rust_log string, volery_log string) FilterResult {
	base, mut warnings := Filter{}.add_directives_lossy('${level},${filter}')
	mut out := base
	for name, value in {
		'RUST_LOG':   rust_log
		'VOLERY_LOG': volery_log
	} {
		out = out.add_directives(value) or {
			warnings << 'failed to parse filter from ${name}: ${err.msg()}'
			continue
		}
	}
	return FilterResult{out, warnings}
}
