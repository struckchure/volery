module compile

// The annotated source sokol-shdc reads, as `pkg/shader`'s composer writes
// it: `@vs name` / `@fs name` / `@cs name` ... `@end` snippets,
// `@program name vs fs` (render) or `@program name cs` (compute), and
// `@image_sample_type` / `@sampler_type` hints. Ported from sokol-tools
// 8ddcfe3 src/shdc/input.cc for those tags; the others (`@block`,
// `@include`, `@module`, options) are not used by volery and are rejected
// as unknown.

enum SnippetKind {
	vertex
	fragment
	compute
}

struct Snippet {
	kind  SnippetKind
	name  string
	lines []int // indices into Input.lines
}

struct Program {
	name    string
	vs_name string
	fs_name string
	cs_name string // a compute program has only this
}

struct Input {
mut:
	lines        []string
	snippets     []Snippet
	programs     []Program         // sorted by name, as sokol-shdc's std::map
	sample_types map[string]string // @image_sample_type texture -> type
	smp_types    map[string]string // @sampler_type sampler -> type
}

fn (inp &Input) snippet(name string) ?int {
	for i, s in inp.snippets {
		if s.name == name {
			return i
		}
	}
	return none
}

const image_sample_types = ['float', 'unfilterable_float', 'sint', 'uint', 'depth']

const sampler_types = ['filtering', 'nonfiltering', 'comparison']

// parse_input splits `src` into lines with comments blanked out (line
// numbers unchanged) and reads the tags.
fn parse_input(src string) !Input {
	mut inp := Input{
		lines: split_lines(remove_comments(src))
	}
	mut in_snippet := false
	mut cur_kind := SnippetKind.vertex
	mut cur_name := ''
	mut cur_lines := []int{}
	mut programs := map[string]Program{}
	for i, line in inp.lines {
		tokens := line.fields()
		mut add_line := in_snippet
		if tokens.len > 0 && tokens[0].starts_with('@') {
			match tokens[0] {
				'@vs', '@fs', '@cs' {
					if tokens.len != 2 {
						return error('line ${i + 1}: ${tokens[0]} must have one arg (name)')
					}
					if in_snippet {
						return error('line ${i + 1}: ${tokens[0]} inside another block')
					}
					if _ := inp.snippet(tokens[1]) {
						return error('line ${i + 1}: `${tokens[1]}` already defined')
					}
					cur_kind = match tokens[0] {
						'@vs' { SnippetKind.vertex }
						'@fs' { .fragment }
						else { .compute }
					}
					cur_name = tokens[1]
					cur_lines = []int{}
					in_snippet = true
					add_line = false
				}
				'@end' {
					if !in_snippet {
						return error('line ${i + 1}: @end outside a block')
					}
					inp.snippets << Snippet{
						kind:  cur_kind
						name:  cur_name
						lines: cur_lines
					}
					in_snippet = false
					add_line = false
				}
				'@program' {
					if tokens.len != 4 && tokens.len != 3 {
						return error('line ${i + 1}: @program must have 2 or 3 args (name vs fs, or name cs)')
					}
					if in_snippet {
						return error('line ${i + 1}: @program inside a block')
					}
					programs[tokens[1]] = if tokens.len == 3 {
						Program{
							name:    tokens[1]
							cs_name: tokens[2]
						}
					} else {
						Program{
							name:    tokens[1]
							vs_name: tokens[2]
							fs_name: tokens[3]
						}
					}
					add_line = false
				}
				'@image_sample_type' {
					if tokens.len != 3 || tokens[2] !in image_sample_types {
						return error('line ${i + 1}: @image_sample_type needs a texture and one of ${image_sample_types.join(', ')}')
					}
					// A module imported by both stages repeats its
					// annotations; only a conflicting repeat is an error.
					if old := inp.sample_types[tokens[1]] {
						if old != tokens[2] {
							return error('line ${i + 1}: conflicting @image_sample_type for `${tokens[1]}`')
						}
					}
					inp.sample_types[tokens[1]] = tokens[2]
					add_line = false
				}
				'@sampler_type' {
					if tokens.len != 3 || tokens[2] !in sampler_types {
						return error('line ${i + 1}: @sampler_type needs a sampler and one of ${sampler_types.join(', ')}')
					}
					if old := inp.smp_types[tokens[1]] {
						if old != tokens[2] {
							return error('line ${i + 1}: conflicting @sampler_type for `${tokens[1]}`')
						}
					}
					inp.smp_types[tokens[1]] = tokens[2]
					add_line = false
				}
				else {
					return error('line ${i + 1}: unknown meta tag: ${tokens[0]}')
				}
			}
		}
		if add_line {
			cur_lines << i
		}
	}
	if in_snippet {
		return error('final @end missing')
	}
	mut names := programs.keys()
	names.sort()
	for n in names {
		p := programs[n]
		if p.cs_name != '' {
			cs := inp.snippet(p.cs_name) or {
				return error('@program ${n}: compute shader `${p.cs_name}` not found')
			}
			if inp.snippets[cs].kind != .compute {
				return error('@program ${n}: needs a @cs')
			}
			inp.programs << p
			continue
		}
		vs := inp.snippet(p.vs_name) or {
			return error('@program ${n}: vertex shader `${p.vs_name}` not found')
		}
		fs := inp.snippet(p.fs_name) or {
			return error('@program ${n}: fragment shader `${p.fs_name}` not found')
		}
		if inp.snippets[vs].kind != .vertex || inp.snippets[fs].kind != .fragment {
			return error('@program ${n}: needs a @vs and a @fs')
		}
		inp.programs << p
	}
	return inp
}

// remove_comments blanks out `//` and `/* */` comments with spaces,
// keeping newlines (input.cc's remove_comments, including its quirks).
fn remove_comments(src string) string {
	mut s := src.bytes()
	mut in_winged := false
	mut in_block := false
	mut maybe_start := false
	mut maybe_end := false
	for pos in 0 .. s.len {
		c := s[pos]
		if !(in_winged || in_block) {
			if maybe_start {
				if c == `/` {
					in_winged = true
					s[pos - 1] = ` `
					s[pos] = ` `
				} else if c == `*` {
					in_block = true
					s[pos - 1] = ` `
					s[pos] = ` `
				}
				maybe_start = false
			} else if c == `/` {
				maybe_start = true
			}
		} else if in_winged {
			if c == `\r` || c == `\n` {
				in_winged = false
			} else {
				s[pos] = ` `
			}
		} else {
			if c != `\r` && c != `\n` {
				s[pos] = ` `
			}
			if maybe_end {
				if c == `/` {
					in_block = false
				}
				maybe_end = false
			} else if c == `*` {
				maybe_end = true
			}
		}
	}
	return s.bytestr()
}

// split_lines splits at `\n`, `\r\n` and `\r`, without a final empty line
// for a trailing break (pystring::splitlines).
fn split_lines(s string) []string {
	mut out := []string{}
	mut start := 0
	mut i := 0
	for i < s.len {
		c := s[i]
		if c == `\n` || c == `\r` {
			out << s[start..i]
			if c == `\r` && i + 1 < s.len && s[i + 1] == `\n` {
				i++
			}
			start = i + 1
		}
		i++
	}
	if start < s.len {
		out << s[start..]
	}
	return out
}
