// Module shader is Volery's counterpart of Bevy 0.20.1's `bevy_shader`: the
// `Shader` asset, shader defs, and the D5 preprocessor that gives GLSL 450
// (with sokol-shdc annotations) WESL's semantics: module-path imports,
// `@if` / `@elif` / `@else` on declarations, struct members, parameters and
// statements, the generated `constants` module and library-def scoping. It
// is shared with `tools/shaders.vsh` (through `volery.shader.build`), so it
// imports nothing heavier than `volery.log`.
// Spec: docs/phases/phase-05-window-input-render-core.md §3.5.
module shader

import volery.pkg.log as vlog

const log = vlog.target('volery.shader')

// DefKind is the kind of a shader def (the variants of Bevy's
// `ShaderDefVal`).
pub enum DefKind {
	bool
	int
	uint
}

// ShaderDefVal is a compile-time shader value (Bevy's `ShaderDefVal`):
// `Bool(name, value)`, `Int(name, i32)` or `UInt(name, u32)`. Int and uint
// defs also set the flag of the same name and appear in the `constants`
// module.
pub struct ShaderDefVal {
pub:
	name  string
	kind  DefKind
	value i64
}

// def is `ShaderDefVal::Bool(name, true)`, Bevy's `From<&str>`.
pub fn def(name string) ShaderDefVal {
	return ShaderDefVal{name, .bool, 1}
}

// def_bool is `ShaderDefVal::Bool(name, value)`.
pub fn def_bool(name string, value bool) ShaderDefVal {
	return ShaderDefVal{name, .bool, if value { 1 } else { 0 }}
}

// def_int is `ShaderDefVal::Int(name, value)`.
pub fn def_int(name string, value i32) ShaderDefVal {
	return ShaderDefVal{name, .int, value}
}

// def_uint is `ShaderDefVal::UInt(name, value)`.
pub fn def_uint(name string, value u32) ShaderDefVal {
	return ShaderDefVal{name, .uint, value}
}

// value_as_string returns the value as Bevy prints it (`true`, `-3`, `7`).
pub fn (d ShaderDefVal) value_as_string() string {
	return match d.kind {
		.bool {
			if d.value != 0 { 'true' } else { 'false' }
		}
		.int, .uint { d.value.str() }
	}
}

// str is `NAME` for a true bool, `NAME=false`, `NAME=-3` or `NAME=7u`, the
// form the variant manifest and error messages use.
pub fn (d ShaderDefVal) str() string {
	return match d.kind {
		.bool {
			if d.value != 0 { d.name } else { '${d.name}=false' }
		}
		.int { '${d.name}=${d.value}' }
		.uint { '${d.name}=${d.value}u' }
	}
}

// parse_def reads the `str` form back: `NAME`, `NAME=true|false`, `NAME=-3`
// (int) or `NAME=7u` (uint).
pub fn parse_def(text string) !ShaderDefVal {
	t := text.trim_space()
	if !t.contains('=') {
		if !is_ident(t) {
			return error('shader def `${t}`: not an identifier')
		}
		return def(t)
	}
	name := t.all_before('=').trim_space()
	val := t.all_after('=').trim_space()
	if !is_ident(name) {
		return error('shader def `${t}`: not an identifier')
	}
	if val == 'true' || val == 'false' {
		return def_bool(name, val == 'true')
	}
	if val.ends_with('u') {
		digits := val#[..-1]
		if digits.len == 0 || !digits.is_int() || digits.starts_with('-') {
			return error('shader def `${t}`: bad uint value')
		}
		return def_uint(name, u32(digits.u64()))
	}
	if !val.is_int() {
		return error('shader def `${t}`: bad value')
	}
	return def_int(name, i32(val.i64()))
}

// ImportKind tells the two kinds of `ShaderImport` apart.
pub enum ImportKind {
	asset_path
	custom
}

// ShaderImport is an asset path (`/shaders/custom`) or a module import
// path (`pbr::render::mesh_functions`), Bevy's `ShaderImport`.
pub struct ShaderImport {
pub:
	kind ImportKind
	path string
}

// import_asset is `ShaderImport::AssetPath(path)`.
pub fn import_asset(path string) ShaderImport {
	return ShaderImport{.asset_path, path}
}

// import_custom is `ShaderImport::Custom(path)`.
pub fn import_custom(path string) ShaderImport {
	return ShaderImport{.custom, path}
}

// module_key returns the module path an import resolves to: the custom
// path itself (`pbr::render::mesh`) or the asset path with a leading
// `/` (`/shaders/custom`), the two origins of WESL's module paths. None if
// the path is malformed (Bevy's `wesl_module_path`).
pub fn (i ShaderImport) module_key() ?string {
	match i.kind {
		.custom {
			parts := i.path.split('::')
			if parts.len == 0 || parts.any(it.len == 0) {
				return none
			}
			return parts.join('::')
		}
		.asset_path {
			parts := i.path.split('/').filter(it.len > 0)
			if parts.len == 0 {
				return none
			}
			return '/' + parts.join('/')
		}
	}
}

// ValidateShader is Bevy's runtime-check switch; sokol has no equivalent,
// so it is recorded but has no effect.
pub enum ValidateShader {
	disabled
	enabled
}

// Shader is an unprocessed shader (Bevy's `Shader`): GLSL 450 with sokol
// annotations and Volery's WESL-style imports and conditionals.
pub struct Shader {
pub mut:
	// path is the asset path (`shaders/custom.glsl`) or an
	// `embedded://crate/path.glsl` path for engine shaders.
	path string
	// source is the GLSL text.
	source string
	// import_path is how other shaders import this one.
	import_path ShaderImport
	// imports are the module paths this shader may depend on, scanned from
	// its import statements and qualified names (both the module and the
	// item candidate of each, as in Bevy).
	imports []ShaderImport
	// shader_defs apply to this shader and to every shader importing it.
	shader_defs []ShaderDefVal
	// file_dependencies are the asset paths of imported asset-path shaders.
	file_dependencies []string
	validate_shader   ValidateShader
}

// Shader.from_glsl creates a shader from source and its path (Bevy's
// `Shader::from_wesl`). `embedded://pbr/render/mesh.glsl` gets the
// import path `pbr::render::mesh`; any other path `p.glsl` gets the
// asset import path `/p`.
pub fn Shader.from_glsl(source string, path string) Shader {
	import_path := if path.starts_with('embedded://') {
		rest := strip_extension(path.all_after('embedded://'))
		import_custom(rest.split('/').filter(it.len > 0).join('::'))
	} else {
		import_asset('/' + strip_extension(path.replace('\\', '/')).trim_left('/'))
	}
	mut s := Shader{
		path:        path
		source:      source
		import_path: import_path
	}
	if key := import_path.module_key() {
		s.imports = scan_imports(source, key)
	}
	for imp in s.imports {
		if imp.kind == .asset_path {
			s.file_dependencies << imp.path.trim_left('/') + '.glsl'
		}
	}
	return s
}

// Shader.from_glsl_with_defs is `from_glsl` with shader defs.
pub fn Shader.from_glsl_with_defs(source string, path string, defs []ShaderDefVal) Shader {
	mut s := Shader.from_glsl(source, path)
	s.shader_defs = defs.clone()
	return s
}

// module_key is the shader's own module path.
pub fn (s &Shader) module_key() ?string {
	return s.import_path.module_key()
}

// ShaderSettings are the loader settings (Bevy's `ShaderSettings`).
pub struct ShaderSettings {
pub mut:
	shader_defs []ShaderDefVal
}

// ShaderRefKind tells what a `ShaderRef` holds.
pub enum ShaderRefKind {
	default
	handle
	path
}

// ShaderRef names the shader a material or pipeline uses (Bevy's
// `ShaderRef`): the default one, an asset id, or an asset path. Handles are
// kept as the asset id's integer form so this module does not import
// `volery.asset`.
pub struct ShaderRef {
pub:
	kind ShaderRefKind
	id   u64
	path string
}

// shader_ref_path is `ShaderRef::Path(path)`, Bevy's `From<&str>`.
pub fn shader_ref_path(path string) ShaderRef {
	return ShaderRef{
		kind: .path
		path: path
	}
}

fn strip_extension(p string) string {
	name := p.all_after_last('/')
	if name.contains('.') {
		return p.all_before_last('.')
	}
	return p
}

fn is_ident(s string) bool {
	if s == '' || !(s[0].is_letter() || s[0] == `_`) {
		return false
	}
	for c in s {
		if !(c.is_letter() || c.is_digit() || c == `_`) {
			return false
		}
	}
	return true
}
