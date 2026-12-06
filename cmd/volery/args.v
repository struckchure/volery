module main

import strconv

// Opts is a parsed command line.
struct Opts {
mut:
	cmd        string
	positional []string
	target     string
	release    bool
	debug      bool
	gl         bool
	env        []string // K=V
	timeout    int      // seconds; 0: none
	dry_run    bool
	prog_args  []string          // after `--`
	values     map[string]string // the other options with a value, by name
	switches   []string          // the other switches, by name
}

// value_options take a value; switch_options do not.
const value_options = ['--volery', '--ref', '--with', '--prefix', '--port', '--shader-keys',
	'--closure-pool', '--udid', '--simulator', '--bundle-id', '--serial', '--package']
const switch_options = ['--clone', '--no-setup', '--headless', '--precompiled-shaders', '--device',
	'--landscape', '--open', '--no-open', '--no-build', '--force', '--all', '--shader-keys-only',
	'--nocache']

fn parse_args(args []string) !Opts {
	mut o := Opts{}
	mut i := 0
	for i < args.len {
		a := args[i]
		i++
		if a == '--' {
			o.prog_args = args[i..].clone()
			break
		}
		if !a.starts_with('-') || a == '-' {
			if o.cmd == '' {
				o.cmd = a
			} else {
				o.positional << a
			}
			continue
		}
		mut name := a
		mut inline := ''
		mut has_inline := false
		if a.starts_with('--') && a.contains('=') {
			name = a.all_before('=')
			inline = a.all_after('=')
			has_inline = true
		}
		takes_value := name in ['--target', '-t', '--env', '-e', '--timeout'] || name in value_options
		mut value := ''
		if takes_value {
			if has_inline {
				value = inline
			} else {
				if i >= args.len {
					return error('${name} needs a value')
				}
				value = args[i]
				i++
			}
		} else if has_inline {
			return error('${name} takes no value')
		}
		match name {
			'--target', '-t' {
				if value !in all_targets {
					return error('unknown target `${value}` (${all_targets.join(', ')})')
				}
				o.target = value
			}
			'--env', '-e' {
				if !value.contains('=') || !valid_env_key(value.all_before('=')) {
					return error('--env wants K=V, got `${value}`')
				}
				o.env << value
			}
			'--timeout' {
				seconds := strconv.atoi(value) or { return error('--timeout wants a positive number of seconds') }
				if seconds <= 0 || seconds > 86400 {
					return error('--timeout wants 1 to 86400 seconds')
				}
				o.timeout = seconds
			}
			'--release' {
				o.release = true
			}
			'--debug' {
				o.debug = true
			}
			'--gl' {
				o.gl = true
			}
			'--dry-run', '-n' {
				o.dry_run = true
			}
			'--help', '-h' {
				o.positional << o.cmd
				o.cmd = 'help'
			}
			'--version' {
				o.cmd = 'version'
			}
			else {
				if name in value_options {
					o.values[name] = value
				} else if name in switch_options {
					o.switches << name
				} else {
					return error('unknown option `${name}`')
				}
			}
		}
	}
	if o.release && o.debug {
		return error('--release and --debug together')
	}
	return o
}

fn (o Opts) has(name string) bool {
	return name in o.switches
}

fn valid_env_key(key string) bool {
	return key.len > 0 && (key[0].is_letter() || key[0] == `_`)
		&& key.bytes().all(it.is_alnum() || it == `_`)
}

fn (o Opts) value(name string) string {
	return o.values[name] or { '' }
}

// env_map is `--env` as a map.
fn (o Opts) env_map() map[string]string {
	mut m := map[string]string{}
	for kv in o.env {
		m[kv.all_before('=')] = kv.all_after('=')
	}
	return m
}
