module shader

import os
import sync

// Run-time shader compilation (tasks/archive/15-11-26-runtime-shader-compilation-plan.md,
// S5): a table made with `VariantTable.from_sources` composes a variant
// from the shader sources the first time it is asked for, compiles it with
// the given compiler (`volery.pkg.shader.compile`, which this module cannot
// import), and keeps it in a `VariantStore`, so a later run reads it back
// instead of compiling again. Only the variants a program uses are ever
// compiled.

// SourceDir is a directory of `.glsl` shaders and the asset path its files
// have: `embedded://` for the engine's shaders (`dir/pbr/render/mesh.glsl`
// is the module `pbr::render::mesh`), `shaders/` for a program's assets
// (the module `/shaders/pbr/render/mesh`). Its `gen` sub-directory (the
// generated output) is skipped.
pub struct SourceDir {
pub:
	dir    string
	prefix string
}

// SourceLibrary is every shader of some source directories, by module
// path. It resolves imports for `compose`.
pub struct SourceLibrary {
pub mut:
	shaders map[string]&Shader
}

// resolve_module implements `ModuleResolver`.
pub fn (l &SourceLibrary) resolve_module(key string) ?&Shader {
	return l.shaders[key] or { return none }
}

// load_sources loads every `.glsl` file under `dirs`, skipping `skip`
// sub-directories. A module found in an earlier directory wins over a
// later one (a program's shaders before the engine's).
pub fn load_sources(dirs []SourceDir, skip []string) !SourceLibrary {
	mut lib := SourceLibrary{}
	for sd in dirs {
		mut files := []string{}
		collect_glsl(sd.dir, sd.dir, skip, mut files)
		files.sort()
		for f in files {
			rel := f[sd.dir.len + 1..].replace('\\', '/')
			s := Shader.from_glsl(os.read_file(f)!, sd.prefix + rel)
			key := s.module_key() or { return error('${rel}: malformed module path') }
			if key !in lib.shaders {
				lib.shaders[key] = &Shader{
					...s
				}
			}
		}
	}
	return lib
}

fn collect_glsl(root string, dir string, skip []string, mut out []string) {
	for e in os.ls(dir) or { [] } {
		p := os.join_path(dir, e)
		if os.is_dir(p) {
			if p[root.len + 1..].replace('\\', '/') !in skip {
				collect_glsl(root, p, skip, mut out)
			}
		} else if e.ends_with('.glsl') {
			out << p
		}
	}
}

// CompileFn compiles a composed shader (annotated GLSL) for `dialect`
// into one variant per program; `name` names it in messages.
pub type CompileFn = fn (source string, dialect Dialect, name string) ![]ShaderVariant

// VariantCompiler is a run-time shader compiler: `version` identifies it
// and every option that changes its output (part of the store's key).
pub struct VariantCompiler {
pub:
	version string
	compile CompileFn = unsafe { nil }
}

// SourceVariants is the run-time side of a table: its sources (loaded on
// first use), compiler, store and the variants made so far.
@[heap]
struct SourceVariants {
mut:
	mu       &sync.Mutex = sync.new_mutex()
	dirs     []SourceDir
	lib      SourceLibrary
	loaded   bool
	compiler VariantCompiler
	store    VariantStore
	made     map[string]&ShaderVariant
	// For hot reload: each made variant's request and composed source, and
	// the sources' modification times when they were read.
	requests map[string]VariantRequest
	composed map[string]string
	stamps   map[string]i64
}

// VariantRequest is a variant asked of a source table.
pub struct VariantRequest {
pub:
	module  string
	dialect Dialect
	defs    []ShaderDefVal // canonical
}

// ReloadResult lists the variants a reload recompiled and the errors that
// kept others at their last good version.
pub struct ReloadResult {
pub:
	changed []VariantRequest
	errors  []string
}

fn source_stamps(dirs []SourceDir) map[string]i64 {
	mut out := map[string]i64{}
	for sd in dirs {
		mut files := []string{}
		collect_glsl(sd.dir, sd.dir, ['gen'], mut files)
		for f in files {
			// The size too: two edits in one second can share a time.
			out[f] = os.file_last_mod_unix(f) * 1_000_003 + i64(os.file_size(f))
		}
	}
	return out
}

// VariantTable.from_sources is the table that compiles variants at run time
// from the shaders in `dirs` with `compiler`, keeping them in the store in
// `cache_dir`. Nothing is read until a variant is asked for.
pub fn VariantTable.from_sources(dirs []SourceDir, cache_dir string, compiler VariantCompiler) VariantTable {
	mut src_dirs := dirs.clone()
	mut cache := cache_dir
	$if ios {
		// Generated tables name the checkout's directories (`@FILE`), which
		// an iOS app cannot see: tools/platform.vsh copies them into the app
		// bundle at the same place relative to the checkout, and the bundle
		// is read-only, so the cache goes to the app's Library/Caches.
		src_dirs = dirs.map(SourceDir{bundle_path(it.dir), it.prefix})
		cache = os.join_path(os.home_dir(), 'Library', 'Caches', 'volery',
			checkout_relative(cache_dir))
	} $else $if android || wasm32_emscripten {
		// An Android app cannot see the checkout either: tools/android/main.c
		// copies assets/ and shaders/ out of the APK into the app's internal
		// storage (VOLERY_ASSET_ROOT, also the working directory), and the
		// cache goes to the app's cache directory (XDG_CACHE_HOME there).
		// On the web both are preloaded into emscripten's in-memory file
		// system under `/` (tools/web/main.c sets the same variables).
		src_dirs = dirs.map(SourceDir{asset_root_path(it.dir), it.prefix})
		cache = os.join_path(os.cache_dir(), 'volery', checkout_relative(cache_dir))
	}
	return VariantTable{
		src: &SourceVariants{
			dirs:     src_dirs
			compiler: compiler
			store:    VariantStore.on_disk(cache)
		}
	}
}

// checkout_root is the checkout this module was compiled from.
const checkout_root = os.dir(os.dir(os.dir(@FILE)))

// checkout_relative is `path` relative to the checkout, or `path` itself
// (cleaned) when it lies outside.
fn checkout_relative(path string) string {
	p := os.norm_path(path)
	return if p.starts_with(checkout_root + os.path_separator) {
		p[checkout_root.len + 1..]
	} else {
		p.trim_left(os.path_separator)
	}
}

// bundle_path maps a checkout path to the same place in the directory
// holding the running executable (an iOS app bundle).
fn bundle_path(path string) string {
	return os.join_path(os.dir(os.executable()), checkout_relative(path))
}

// asset_root_path maps a checkout path to the same place under
// VOLERY_ASSET_ROOT (else the working directory): where an Android app's
// copy of the checkout's files is.
fn asset_root_path(path string) string {
	base := os.getenv_opt('VOLERY_ASSET_ROOT') or { os.getwd() }
	return os.join_path(base, checkout_relative(path))
}

// library loads the sources once and returns them; read-only afterwards.
fn (mut s SourceVariants) library() !&SourceLibrary {
	s.mu.lock()
	defer {
		s.mu.unlock()
	}
	if !s.loaded {
		s.stamps = source_stamps(s.dirs)
		s.lib = load_sources(s.dirs, ['gen'])!
		s.loaded = true
	}
	return &s.lib
}

// reload_changed reloads the sources when a `.glsl` file changed and
// recompiles the variants made so far whose composed source changed (an
// edited module or one it imports). A variant that no longer composes or
// compiles keeps its last good version, and the error is returned.
fn (mut s SourceVariants) reload_changed() ReloadResult {
	s.mu.lock()
	if !s.loaded {
		s.mu.unlock()
		return ReloadResult{}
	}
	stamps := source_stamps(s.dirs)
	if stamps == s.stamps {
		s.mu.unlock()
		return ReloadResult{}
	}
	s.stamps = stamps.clone()
	s.mu.unlock()
	lib := load_sources(s.dirs, ['gen']) or {
		return ReloadResult{
			errors: ['shader reload: ${err.msg()}']
		}
	}
	mut changed := []VariantRequest{}
	mut errors := []string{}
	s.mu.lock()
	requests := s.requests.clone()
	old := s.composed.clone()
	s.mu.unlock()
	for id, r in requests {
		v, src := s.compile_variant(&lib, r) or {
			errors << err.msg()
			continue
		}
		if src == old[id] {
			continue
		}
		s.mu.lock()
		s.made[id] = v
		s.composed[id] = src
		s.mu.unlock()
		changed << r
	}
	s.mu.lock()
	s.lib = lib
	s.mu.unlock()
	return ReloadResult{changed, errors}
}

// get composes, then reads the variant from the store or compiles it.
// Compiles run outside the lock, so threads warming a table up compile in
// parallel; two threads asking for the same new variant both compile it.
fn (mut s SourceVariants) get(module string, dialect Dialect, defs []ShaderDefVal) !&ShaderVariant {
	canon := canonical_defs(defs)
	key := variant_key(module, canon)
	id := '${dialect}:${key}'
	s.mu.lock()
	if v := s.made[id] {
		s.mu.unlock()
		return v
	}
	s.mu.unlock()
	lib := s.library()!
	r := VariantRequest{module, dialect, canon}
	v, src := s.compile_variant(lib, r)!
	s.mu.lock()
	s.made[id] = v
	s.requests[id] = r
	s.composed[id] = src
	record_key(s.store.dir, r)
	s.mu.unlock()
	return v
}

// record_key appends a made variant to the file named by
// VOLERY_SHADER_KEYS, one `<table cache, relative to the checkout>\t<module>\t<defs>`
// line per variant, so a build tool can precompile exactly the variants a
// program uses (`tools/shaders.vsh --keys`, `tools/platform.vsh web
// --precompiled-shaders`; Phase 12 decision 6). The dialect is not
// recorded: the tool compiles each key for its target's dialect.
fn record_key(cache string, r VariantRequest) {
	path := os.getenv('VOLERY_SHADER_KEYS')
	if path == '' {
		return
	}
	mut f := os.open_append(path) or { return }
	f.writeln('${checkout_relative(cache)}\t${r.module}\t${defs_string(r.defs)}') or {}
	f.close()
}

// compile_variant composes the request from `lib`, then reads the variant
// from the store or compiles it; it returns the composed source too.
fn (mut s SourceVariants) compile_variant(lib &SourceLibrary, r VariantRequest) !(&ShaderVariant, string) {
	module := r.module
	canon := r.defs
	dialect := r.dialect
	key := variant_key(module, canon)
	root := lib.shaders[module] or {
		return error('shader `${module}`: no source among ${s.dirs.map(it.dir)}')
	}
	composed := compose(root, DefSet.from(canon, root.shader_defs), lib) or {
		return error('shader `${module}` [${defs_string(canon)}]: ${err.msg()}')
	}
	ck := VariantCacheKey.new(module, canon, dialect, composed.source, s.compiler.version)
	mut v := &ShaderVariant{}
	if stored := s.store.get(ck) {
		v = &ShaderVariant{
			...stored
		}
	} else {
		if isnil(s.compiler.compile) {
			return error('shader `${module}` [${defs_string(canon)}]: no ${dialect} variant and no shader compiler')
		}
		progs := s.compiler.compile(composed.source, dialect, module) or {
			return error('shader `${module}` [${defs_string(canon)}] (${dialect}): ${err.msg()}')
		}
		if progs.len != 1 {
			return error('shader `${module}`: ${progs.len} programs, want one')
		}
		v = &ShaderVariant{
			...progs[0]
			module: module
			key:    key
			defs:   defs_string(canon)
		}
		check_slots(v)!
		for u in v.uniform_blocks {
			if dialect.is_gl() && u.glsl_uniforms.any(it.typ == .invalid) {
				return error('shader `${module}` (${dialect}): uniform block `${u.struct_name}` has a member type sokol cannot upload on GL (mixed blocks allow float, vecN, int, ivecN and mat4 only)')
			}
		}
		// The store is a cache: a variant that cannot be written is still
		// used, and compiled again next run.
		s.store.put(ck, *v) or {}
	}
	return v, composed.source
}
