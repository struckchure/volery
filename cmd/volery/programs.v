module main

import os

// Program is what build and run work on: a `.v` file or a directory.
struct Program {
	path string // absolute
	name string // output name: the file's stem or the directory's name
}

// resolve_program finds `arg`: a path, or (in the engine checkout) the name
// of an example or demo. Without `arg`, a project builds `src`.
fn resolve_program(c &Ctx, arg string) !Program {
	if arg == '' || (arg == '.' && c.kind == .project) {
		if c.kind == .project {
			src := os.join_path(c.root, 'src')
			if !os.is_dir(src) {
				return error('no src/ directory; specify a program path')
			}
			return Program{os.real_path(src), project_name(c.root)}
		}
		return error('which program? (`volery list` shows the examples and demos)')
	}
	for cand in [arg, os.join_path(c.root, arg)] {
		if os.is_file(cand) && cand.ends_with('.v') {
			p := os.real_path(cand)
			if c.kind != .engine && os.file_name(p) == 'main.v' {
				dir := os.dir(p)
				if c.kind == .project && dir == os.join_path(c.root, 'src') {
					return Program{dir, project_name(c.root)}
				}
				if c.kind == .project && dir == c.root {
					return error('move your game sources to `src/` beside `volery/`, then run `volery build`')
				}
				if c.kind == .external && os.is_file(os.join_path(dir, 'player.v')) {
					return named_program(dir, os.file_name(dir))
				}
			}
			return named_program(p, os.file_name(p).all_before_last('.v'))
		}
		if os.is_dir(cand) {
			p := os.real_path(cand)
			name := if c.kind == .project && p == os.real_path(os.join_path(c.root, 'src')) {
				project_name(c.root)
			} else {
				os.file_name(p)
			}
			return named_program(p, name)
		}
	}
	if c.kind == .engine {
		matches := list_programs(c.engine).filter(it.name == arg
			|| it.name == arg.all_before_last('.v'))
		if matches.len == 1 {
			return named_program(os.real_path(os.join_path(c.engine, matches[0].rel)),
				matches[0].name)
		}
		if matches.len > 1 {
			return error('`${arg}` is ambiguous: ${matches.map(it.rel).join(', ')}')
		}
	}
	return error('no program `${arg}`')
}

// project_name is the project directory's name as a program name.
fn project_name(root string) string {
	name := portable_name(os.file_name(root))
	return if name.bytes().any(it.is_alnum()) { name } else { 'game' }
}

fn portable_name(raw string) string {
	return raw.bytes().map(if it.is_alnum() || it in [`_`, `-`] {
		it
	} else {
		u8(`_`)
	}).bytestr()
}

fn named_program(path string, raw_name string) !Program {
	name := portable_name(raw_name)
	if !name.bytes().any(it.is_alnum()) {
		return error('program name must contain a letter or digit: ${path}')
	}
	return Program{path, name}
}

struct Listed {
	rel   string // relative to the engine checkout
	name  string
	group string // examples/<group>, or demos
}

// list_programs lists the engine's examples (`.v` files under examples/,
// grouped by directory) and demos (directories under demos/).
fn list_programs(engine string) []Listed {
	mut out := []Listed{}
	ex := os.join_path(engine, 'examples')
	mut files := os.walk_ext(ex, '.v')
	files.sort()
	for f in files {
		rel := f[engine.len + 1..]
		parts := rel.split(os.path_separator)
		if f.ends_with('_test.v') || 'ci' in parts || 'assets' in parts || parts.len < 2 {
			continue
		}
		src := os.read_file(f) or { continue }
		if !src.contains('fn main()') {
			continue
		}
		out << Listed{rel, os.file_name(f).all_before_last('.v'), if parts.len == 2 {
			'examples'
		} else {
			parts[1]
		}}
	}
	demos := os.join_path(engine, 'demos')
	mut dirs := os.ls(demos) or { []string{} }
	dirs.sort()
	for d in dirs {
		if os.is_dir(os.join_path(demos, d)) {
			out << Listed{'demos/${d}', d, 'demos'}
		}
	}
	return out
}

fn cmd_list(c &Ctx, o Opts) !int {
	if o.positional.len != 0 {
		return error('usage: volery list')
	}
	if c.kind == .project {
		println("This project builds src/ (`volery run`). The engine's examples are in volery/examples/.")
		return 0
	}
	mut group := ''
	for p in list_programs(c.engine) {
		if p.group != group {
			group = p.group
			println('${group}:')
		}
		println('  ${p.name:-36} ${p.rel}')
	}
	return 0
}
