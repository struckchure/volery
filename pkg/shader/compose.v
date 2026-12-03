module shader

import strings

// ModuleResolver gives the composer the shader registered for a module
// path (`render::maths`, `/shaders/custom`); Bevy's `ShaderResolver`.
pub interface ModuleResolver {
	resolve_module(key string) ?&Shader
}

// ModuleNotFoundError is returned when an import or qualified name names a
// module that no registered shader provides (yet).
pub struct ModuleNotFoundError {
	Error
pub:
	module_path string
	importer    string
}

// msg names the missing module and its importer.
pub fn (e ModuleNotFoundError) msg() string {
	return '`${e.importer}`: no shader registered for module `${e.module_path}`'
}

// ProcessError is a preprocessing error in one shader, named by its path
// (Bevy's `ShaderCacheError::ProcessShaderError` message).
pub struct ProcessError {
	Error
pub:
	path    string
	message string
}

// msg is the message prefixed by the shader path.
pub fn (e ProcessError) msg() string {
	return '${e.path}: ${e.message}'
}

// DefSet is a resolved set of shader defs: every def as a flag, and the
// int and uint ones as constants. Later defs override earlier ones.
pub struct DefSet {
pub mut:
	flags     map[string]bool
	constants map[string]string
}

// DefSet.from builds a set from def lists, in order of increasing priority.
pub fn DefSet.from(lists ...[]ShaderDefVal) DefSet {
	mut s := DefSet{}
	for list in lists {
		for d in list {
			s.flags[d.name] = d.kind != .bool || d.value != 0
			if d.kind == .bool {
				s.constants.delete(d.name)
			} else {
				s.constants[d.name] = d.value.str()
			}
		}
	}
	return s
}

// Composed is a shader after preprocessing: plain GLSL with sokol
// annotations, and the module paths it inlined.
pub struct Composed {
pub:
	source  string
	modules []string
}

// compose preprocesses `root` with `defs`: conditionals are applied, each
// import is replaced by the imported module's code (once per sokol
// `@vs` / `@fs` / `@cs` / `@block` section, dependencies first), qualified
// names (`render::maths::PI`, `constants::BATCH_SIZE`) are reduced to
// their last part, and the constants a section uses are declared at its
// top as `const int NAME = value;`. GLSL has one namespace, so names must
// be unique across the modules a shader imports.
pub fn compose(root &Shader, defs DefSet, r ModuleResolver) !Composed {
	root_key := root.module_key() or {
		return ProcessError{
			path:    root.path
			message: 'malformed import path `${root.import_path.path}`'
		}
	}
	mut c := Composer{
		resolver: r
	}
	mut out := strings.new_builder(root.source.len * 2)
	for sec in split_sections(root.source) {
		if !sec.code {
			out.write_string(sec.text)
			continue
		}
		mut st := SectionState{
			flags: defs.flags.clone()
		}
		if stage := stage_flag(sec.header) {
			st.flags[stage] = true
		}
		text := apply_conditionals(sec.text, st.flags) or {
			return ProcessError{
				path:    root.path
				message: err.msg()
			}
		}
		check_balanced(text) or {
			return ProcessError{
				path:    root.path
				message: err.msg()
			}
		}
		st.included[root_key] = true
		deps, mut body := c.expand(root, root_key, text, mut st)!
		if st.flags['VOLERY_VERTEX'] && !st.flags['VOLERY_GL_CLIP_CONTROL'] {
			body = wrap_vertex_main(body, !st.flags['VOLERY_GL_WINDOW'])
		}
		out.write_string(sec.header)
		for name in st.constants {
			value := defs.constants[name] or {
				return ProcessError{
					path:    root.path
					message: 'unknown constant `constants::${name}` (no int or uint shader def `${name}`)'
				}
			}
			out.write_string('const int ${name} = ${value};\n')
		}
		out.write_string(deps)
		out.write_string(body)
		out.write_string(sec.footer)
	}
	return Composed{
		source:  out.str()
		modules: c.used.clone()
	}
}

// gl_clip_remap is D18's clip-space fixup for GL, what naga's GLSL writer
// does for Bevy on GL (`ADJUST_COORDINATE_SPACE`): GL clip space has z in
// [-w, w] where Bevy (and Metal, D3D11) have [0, w], and y is negated, so
// GL stores render targets top row first, like the other backends. A
// texture a camera renders into then samples the same way everywhere, and
// `gl_FragCoord` counts rows from the top in a target. sokol-shdc applies
// no clip-space fixup itself (checked in T10), so every vertex shader gets
// it once, for the GL dialects only (`SOKOL_GLSL` is set by sokol-shdc).
const gl_clip_remap = '#if SOKOL_GLSL\n    gl_Position.z = gl_Position.z * 2.0 - gl_Position.w;\n#endif\n'
const gl_y_flip = '#if SOKOL_GLSL\n    gl_Position.y = -gl_Position.y;\n#endif\n'

// wrap_vertex_main renames a vertex section's `void main()` to
// `volery_vertex_main` and adds a `main` that calls it and then applies
// `gl_clip_remap` (and the y flip when `flip_y`), so shaders (engine or
// user) need not remember it. The `VOLERY_GL_CLIP_CONTROL` def turns the
// whole fixup off, for contexts with `glClipControl` (which would set
// `GL_UPPER_LEFT, GL_ZERO_TO_ONE`). `VOLERY_GL_WINDOW` keeps y as is: it is
// for the one pass that draws into the window's default framebuffer, whose
// origin stays bottom left (naga's flip back at presentation).
fn wrap_vertex_main(body string, flip_y bool) string {
	fixup := if flip_y { gl_clip_remap + gl_y_flip } else { gl_clip_remap }
	toks := lex(body)
	mut prev := -1
	for i, t in toks {
		if t.trivia() {
			continue
		}
		if t.is(body, 'main') && prev >= 0 && toks[prev].is(body, 'void') {
			n := next_sig(toks, i + 1)
			if n < toks.len && toks[n].is(body, '(') {
				return body[..t.start] + 'volery_vertex_main' + body[t.end..] +
					'\nvoid main() {\n    volery_vertex_main();\n' + fixup + '}\n'
			}
		}
		prev = i
	}
	return body
}

// stage_flag is the flag set while composing a sokol section:
// `VOLERY_VERTEX` in `@vs`, `VOLERY_FRAGMENT` in `@fs`, `VOLERY_COMPUTE`
// in `@cs`. Shared modules use them to declare a stage's inputs and
// outputs (WGSL passes structs between stages; GLSL needs `in` / `out`).
fn stage_flag(header string) ?string {
	t := header.trim_space()
	if t.starts_with('@vs') {
		return 'VOLERY_VERTEX'
	}
	if t.starts_with('@fs') {
		return 'VOLERY_FRAGMENT'
	}
	if t.starts_with('@cs') {
		return 'VOLERY_COMPUTE'
	}
	return none
}

struct Composer {
	resolver ModuleResolver
mut:
	used []string
}

struct SectionState {
mut:
	flags     map[string]bool
	included  map[string]bool
	constants []string
}

struct Section {
	code   bool // false: text outside any sokol section, copied as is
	header string
	text   string
	footer string
}

const section_tags = ['@vs', '@fs', '@cs', '@block']

// split_sections splits a root shader at sokol-shdc's section tags. A
// shader without any is one code section (a library composed on its own).
fn split_sections(text string) []Section {
	lines := text.split_into_lines()
	if !lines.any(is_section_start(it)) {
		return [Section{
			code: true
			text: text
		}]
	}
	mut out := []Section{}
	mut plain := strings.new_builder(256)
	mut i := 0
	for i < lines.len {
		line := lines[i]
		if is_section_start(line) {
			if plain.len > 0 {
				out << Section{
					text: plain.str()
				}
			}
			mut body := strings.new_builder(1024)
			mut j := i + 1
			for j < lines.len && lines[j].trim_space() != '@end' {
				body.writeln(lines[j])
				j++
			}
			out << Section{
				code:   true
				header: line + '\n'
				text:   body.str()
				footer: if j < lines.len { lines[j] + '\n' } else { '' }
			}
			i = j + 1
			continue
		}
		plain.writeln(line)
		i++
	}
	if plain.len > 0 {
		out << Section{
			text: plain.str()
		}
	}
	return out
}

fn is_section_start(line string) bool {
	t := line.trim_space()
	for tag in section_tags {
		if t == tag || t.starts_with(tag + ' ') || t.starts_with(tag + '\t') {
			return true
		}
	}
	return false
}

// ModPath is a WESL module path: a package path (`pbr::render::mesh`)
// or an absolute asset path (`/shaders/custom`).
struct ModPath {
	absolute bool
	parts    []string
}

fn (m ModPath) key() string {
	return if m.absolute { '/' + m.parts.join('/') } else { m.parts.join('::') }
}

fn mod_path_of(key string) ModPath {
	if key.starts_with('/') {
		return ModPath{true, key.split('/').filter(it.len > 0)}
	}
	return ModPath{false, key.split('::')}
}

fn (m ModPath) to_import() ShaderImport {
	return if m.absolute { import_asset(m.key()) } else { import_custom(m.key()) }
}

// ImportLeaf is one imported path and the name it is used under.
struct ImportLeaf {
	path  []string
	alias string
}

// candidates returns the module paths a leaf may name, the full path
// first and then its parent (the leaf names an item of that module), with
// `package::`, `super::` and `self::` resolved against the importer.
fn candidates(importer string, path []string) []ModPath {
	me := mod_path_of(importer)
	mut full := ModPath{}
	match path[0] {
		'package' {
			if me.absolute {
				full = ModPath{true, path[1..].clone()}
			} else {
				mut p := [me.parts[0]]
				p << path[1..]
				full = ModPath{false, p}
			}
		}
		'super', 'self' {
			mut p := me.parts.clone()
			mut rest := path.clone()
			for rest.len > 0 && rest[0] in ['super', 'self'] {
				if rest[0] == 'super' && p.len > 0 {
					p.delete_last()
				}
				rest.delete(0)
			}
			p << rest
			full = ModPath{me.absolute, p}
		}
		else {
			full = ModPath{false, path.clone()}
		}
	}
	mut out := []ModPath{}
	if full.parts.len > 0 {
		out << full
	}
	if full.parts.len > 1 {
		out << ModPath{full.absolute, full.parts[..full.parts.len - 1].clone()}
	}
	return out
}

// Refs is what a module's text imports and names.
struct Refs {
mut:
	leaves    []ImportLeaf
	removed   [][]int // token ranges of import statements
	qualified [][]int // token ranges of qualified names
}

// scan_refs finds import statements (`import a::b::{c, d as e};`, also
// written `#import a::b::{c}`) and qualified names (`a::b::c`).
fn scan_refs(src string, toks []Tok) !Refs {
	mut r := Refs{}
	mut depth := 0
	mut i := 0
	for i < toks.len {
		t := toks[i]
		if t.kind == .directive && t.text(src).starts_with('#import') {
			body := t.text(src).all_after('#import')
			r.leaves << parse_import(body) or {
				return error('line ${line_of(src, t.start)}: ${err.msg()}')
			}
			r.removed << [i, i + 1]
			i++
			continue
		}
		if t.kind == .punct {
			c := src[t.start]
			if c == `{` {
				depth++
			} else if c == `}` {
				depth--
			}
		}
		if t.kind == .ident && depth == 0 && t.is(src, 'import') {
			mut j := i + 1
			for j < toks.len && !toks[j].is(src, ';') {
				j++
			}
			if j >= toks.len {
				return error('line ${line_of(src, t.start)}: import without `;`')
			}
			r.leaves << parse_import(src[toks[i].end..toks[j].start]) or {
				return error('line ${line_of(src, t.start)}: ${err.msg()}')
			}
			r.removed << [i, j + 1]
			i = j + 1
			continue
		}
		if t.kind == .ident {
			n := i + 1
			if n < toks.len && toks[n].is(src, '::') {
				mut j := i
				for j + 2 < toks.len && toks[j + 1].is(src, '::') && toks[j + 2].kind == .ident {
					j += 2
				}
				if j == i {
					return error('line ${line_of(src, t.start)}: `::` must be followed by a name')
				}
				r.qualified << [i, j + 1]
				i = j + 1
				continue
			}
		}
		i++
	}
	return r
}

// parse_import parses the part of an import statement after `import`.
fn parse_import(text string) ![]ImportLeaf {
	toks := lex(text).filter(!it.trivia() && !it.is(text, ';'))
	mut p := ImportParser{
		src:  text
		toks: toks
	}
	mut out := []ImportLeaf{}
	p.tree([], mut out)!
	if p.pos != toks.len {
		return error('unexpected `${toks[p.pos].text(text)}` in import `${text.trim_space()}`')
	}
	return out
}

struct ImportParser {
	src  string
	toks []Tok
mut:
	pos int
}

fn (p &ImportParser) peek(s string) bool {
	return p.pos < p.toks.len && p.toks[p.pos].is(p.src, s)
}

fn (mut p ImportParser) tree(prefix []string, mut out []ImportLeaf) ! {
	if p.peek('{') {
		p.list(prefix, mut out)!
		return
	}
	mut path := prefix.clone()
	for {
		if p.pos >= p.toks.len || p.toks[p.pos].kind != .ident {
			return error('expected a name in import `${p.src.trim_space()}`')
		}
		path << p.toks[p.pos].text(p.src)
		p.pos++
		if !p.peek('::') {
			break
		}
		p.pos++
		if p.peek('{') {
			p.list(path, mut out)!
			return
		}
	}
	mut alias := path.last()
	if p.peek('as') {
		p.pos++
		if p.pos >= p.toks.len || p.toks[p.pos].kind != .ident {
			return error('expected a name after `as` in import `${p.src.trim_space()}`')
		}
		alias = p.toks[p.pos].text(p.src)
		p.pos++
	}
	out << ImportLeaf{path, alias}
}

fn (mut p ImportParser) list(prefix []string, mut out []ImportLeaf) ! {
	p.pos++ // {
	for !p.peek('}') {
		p.tree(prefix, mut out)!
		if p.peek(',') {
			p.pos++
		} else if !p.peek('}') {
			return error('expected `,` or `}` in import `${p.src.trim_space()}`')
		}
	}
	p.pos++ // }
}

// scan_imports lists the imports of `source` for `Shader.imports`: for
// each imported or qualified path, its module candidate and its full path
// (Bevy's `scan_wesl_imports`). Conditions are ignored.
pub fn scan_imports(source string, key string) []ShaderImport {
	toks := lex(source)
	refs := scan_refs(source, toks) or { return [] }
	mut paths := []ModPath{}
	for leaf in refs.leaves {
		if leaf.path[0] == 'constants' {
			continue
		}
		paths << candidates(key, leaf.path).reverse()
	}
	aliases := refs.leaves.map(it.alias)
	for q in refs.qualified {
		first := toks[q[0]].text(source)
		if first == 'constants' || first in aliases {
			continue
		}
		mut parts := []string{}
		for k := q[0]; k < q[1]; k += 2 {
			parts << toks[k].text(source)
		}
		paths << candidates(key, parts).reverse()
	}
	mut out := []ShaderImport{}
	for p in paths {
		imp := p.to_import()
		if imp !in out {
			out << imp
		}
	}
	return out
}

// check_balanced reports unbalanced brackets, so a broken module is
// named in the error rather than surfacing in the shader that imports it.
fn check_balanced(src string) ! {
	mut stack := []u8{}
	mut lines := []int{}
	for t in lex(src) {
		if t.kind != .punct {
			continue
		}
		c := src[t.start]
		if c in [`(`, `[`, `{`] {
			stack << c
			lines << t.start
		} else if c in [`)`, `]`, `}`] {
			want := match c {
				`)` { `(` }
				`]` { `[` }
				else { `{` }
			}
			if stack.len == 0 || stack.last() != want {
				return error('line ${line_of(src, t.start)}: unbalanced `${c.ascii_str()}`')
			}
			stack.pop()
			lines.pop()
		}
	}
	if stack.len > 0 {
		return error('line ${line_of(src, lines.last())}: unclosed `${stack.last().ascii_str()}`')
	}
}

// resolve finds the module a leaf names.
fn (c &Composer) resolve(importer string, path []string) ?string {
	for cand in candidates(importer, path) {
		key := cand.key()
		if _ := c.resolver.resolve_module(key) {
			return key
		}
	}
	return none
}

// expand returns the code of the modules `text` depends on (not yet in the
// section) and `text` with imports removed and qualified names reduced.
fn (mut c Composer) expand(owner &Shader, key string, text string, mut st SectionState) !(string, string) {
	toks := lex(text)
	refs := scan_refs(text, toks) or {
		return ProcessError{
			path:    owner.path
			message: err.msg()
		}
	}
	mut deps := []string{}
	mut aliases := map[string]bool{}
	for leaf in refs.leaves {
		aliases[leaf.alias] = true
		if leaf.path[0] == 'constants' {
			continue
		}
		dep := c.resolve(key, leaf.path) or {
			return ModuleNotFoundError{
				module_path: candidates(key, leaf.path).map(it.key()).last()
				importer:    owner.path
			}
		}
		if dep !in deps {
			deps << dep
		}
	}
	mut replace := map[int]string{} // first token of a qualified name → its last part
	for q in refs.qualified {
		first := toks[q[0]].text(text)
		last := toks[q[1] - 1].text(text)
		replace[q[0]] = last
		if first == 'constants' {
			if q[1] - q[0] != 3 {
				return ProcessError{
					path:    owner.path
					message: 'line ${line_of(text, toks[q[0]].start)}: `constants` has no submodules'
				}
			}
			if last !in st.constants {
				st.constants << last
			}
			continue
		}
		if first in aliases {
			continue
		}
		mut parts := []string{}
		for k := q[0]; k < q[1] - 2; k += 2 {
			parts << toks[k].text(text)
		}
		mut full := parts.clone()
		full << last
		dep := c.resolve(key, full) or {
			return ModuleNotFoundError{
				module_path: candidates(key, full).map(it.key()).last()
				importer:    owner.path
			}
		}
		if dep !in deps {
			deps << dep
		}
	}
	mut out_deps := strings.new_builder(0)
	for dep in deps {
		if st.included[dep] {
			continue
		}
		st.included[dep] = true
		shader := c.resolver.resolve_module(dep) or {
			return ModuleNotFoundError{
				module_path: dep
				importer:    owner.path
			}
		}
		if dep !in c.used {
			c.used << dep
		}
		dep_text := apply_conditionals(shader.source, st.flags) or {
			return ProcessError{
				path:    shader.path
				message: err.msg()
			}
		}
		check_balanced(dep_text) or {
			return ProcessError{
				path:    shader.path
				message: err.msg()
			}
		}
		if dep_text.split_into_lines().any(is_section_start(it)) {
			return ProcessError{
				path:    shader.path
				message: 'an imported module cannot contain sokol `@vs` / `@fs` / `@cs` / `@block` sections'
			}
		}
		dd, db := c.expand(shader, dep, dep_text, mut st)!
		out_deps.write_string(dd)
		out_deps.write_string('// module ${dep}\n')
		out_deps.write_string(db)
		if !db.ends_with('\n') {
			out_deps.write_u8(`\n`)
		}
	}
	mut body := strings.new_builder(text.len)
	mut removed_at := map[int]int{}
	for r in refs.removed {
		removed_at[r[0]] = r[1]
	}
	mut i := 0
	for i < toks.len {
		if end := removed_at[i] {
			body.write_string(newlines(text[toks[i].start..toks[end - 1].end]))
			i = end
			continue
		}
		if name := replace[i] {
			mut j := i
			for j + 2 < toks.len && toks[j + 1].is(text, '::') && toks[j + 2].kind == .ident {
				j += 2
			}
			body.write_string(name)
			i = j + 1
			continue
		}
		body.write_string(text[toks[i].start..toks[i].end])
		i++
	}
	return out_deps.str(), body.str()
}
