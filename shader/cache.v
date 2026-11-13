module shader

import log

// CachedPipelineId is the id of a pipeline in the render pipeline cache.
pub type CachedPipelineId = int

// ShaderId identifies a shader in a `ShaderCache`; the render world uses
// the shader asset's id.
pub type ShaderId = u64

// ShaderCacheErrorKind is the kind of a `ShaderCacheError`.
pub enum ShaderCacheErrorKind {
	shader_not_loaded
	process_shader_error
	shader_import_not_yet_available
	create_shader_module
}

// ShaderCacheError is Bevy's `ShaderCacheError`.
pub struct ShaderCacheError {
	Error
pub:
	kind    ShaderCacheErrorKind
	id      ShaderId
	message string
}

// msg describes the error as Bevy does.
pub fn (e ShaderCacheError) msg() string {
	return match e.kind {
		.shader_not_loaded {
			'Pipeline could not be compiled because the following shader could not be loaded: ${u64(e.id)}'
		}
		.process_shader_error { 'Failed to process shader:\n${e.message}' }
		.shader_import_not_yet_available { 'Shader import not yet available.' }
		.create_shader_module { 'Could not create shader module: ${e.message}' }
	}
}

@[heap]
struct ShaderData {
mut:
	pipelines        map[int]bool
	processed        map[string]string
	resolved_imports map[string]ShaderId
	dependents       map[u64]bool
}

// ShaderCache keeps shaders and their imports, composes a shader for a
// def set on demand and remembers which pipelines used which shader, so a
// changed shader re-queues them (Bevy's `ShaderCache`). Volery compiles
// shaders at build time, so `get` returns the composed GLSL rather than a
// GPU module: the pipeline cache maps the shader and defs to a built
// variant with `variant_key`.
pub struct ShaderCache {
mut:
	data                  map[u64]&ShaderData
	module_path_to_id     map[string]ShaderId
	shaders               map[u64]&Shader
	import_path_shaders   map[string]ShaderId
	waiting_on_import     map[string][]ShaderId
	missing_import_logged map[u64]bool
}

fn import_key(i ShaderImport) string {
	return if i.kind == .asset_path { 'asset:${i.path}' } else { 'custom:${i.path}' }
}

fn (mut c ShaderCache) data_of(id ShaderId) &ShaderData {
	if d := c.data[u64(id)] {
		return d
	}
	d := &ShaderData{}
	c.data[u64(id)] = d
	return d
}

// resolve_module implements `ModuleResolver`.
pub fn (c &ShaderCache) resolve_module(key string) ?&Shader {
	id := c.module_path_to_id[key] or { return none }
	return c.shaders[u64(id)] or { return none }
}

// shader returns the shader stored under `id`.
pub fn (c &ShaderCache) shader(id ShaderId) ?&Shader {
	return c.shaders[u64(id)] or { return none }
}

// get composes shader `id` with `defs` (cached per def list, in the given
// order, as in Bevy) and records that `pipeline` uses it.
pub fn (mut c ShaderCache) get(pipeline CachedPipelineId, id ShaderId, defs []ShaderDefVal) !string {
	shader := c.shaders[u64(id)] or {
		return ShaderCacheError{
			kind: .shader_not_loaded
			id:   id
		}
	}
	mut data := c.data_of(id)
	data.pipelines[int(pipeline)] = true
	key := defs.map(it.str()).join(',')
	if m := data.processed[key] {
		return m
	}
	// Defs of every library in the import closure, then the pipeline's,
	// then the shader's own.
	mut closure_defs := []ShaderDefVal{}
	mut visited := map[u64]bool{}
	mut to_visit := [id]
	for to_visit.len > 0 {
		dep_id := to_visit.pop()
		if visited[u64(dep_id)] {
			continue
		}
		visited[u64(dep_id)] = true
		dep := c.shaders[u64(dep_id)] or { continue }
		if dep_id != id {
			closure_defs << dep.shader_defs
		}
		for imp in dep.imports {
			if import_id := c.import_path_shaders[import_key(imp)] {
				to_visit << import_id
			}
		}
	}
	defset := DefSet.from(closure_defs, defs, shader.shader_defs)
	composed := compose(shader, defset, c) or {
		if err is ModuleNotFoundError {
			if !c.missing_import_logged[u64(id)] {
				c.missing_import_logged[u64(id)] = true
				log.warn('Shader `${shader.path}` has an unresolved import: ${err.msg()}')
			}
			return ShaderCacheError{
				kind: .shader_import_not_yet_available
				id:   id
			}
		}
		return ShaderCacheError{
			kind:    .process_shader_error
			id:      id
			message: err.msg()
		}
	}
	for m in composed.modules {
		if dep_id := c.module_path_to_id[m] {
			if dep_id != id {
				mut dd := c.data_of(dep_id)
				dd.dependents[u64(id)] = true
			}
		}
	}
	data.processed[key] = composed.source
	return composed.source
}

fn (mut c ShaderCache) clear(id ShaderId) []CachedPipelineId {
	mut to_clear := [id]
	mut visited := map[u64]bool{}
	mut pipelines := []CachedPipelineId{}
	for to_clear.len > 0 {
		h := to_clear.pop()
		if visited[u64(h)] {
			continue
		}
		visited[u64(h)] = true
		if mut d := c.data[u64(h)] {
			d.processed.clear()
			for p, _ in d.pipelines {
				pipelines << CachedPipelineId(p)
			}
			for dep, _ in d.dependents {
				to_clear << ShaderId(dep)
			}
		}
	}
	return pipelines
}

// set_shader inserts or replaces shader `id` and returns the pipelines
// that used it, directly or through an import, and must be re-queued.
pub fn (mut c ShaderCache) set_shader(id ShaderId, shader Shader) []CachedPipelineId {
	c.missing_import_logged.clear()
	mut pipelines := c.clear(id)
	path := import_key(shader.import_path)
	c.import_path_shaders[path] = id
	if waiting := c.waiting_on_import[path] {
		for w in waiting {
			mut wd := c.data_of(w)
			wd.resolved_imports[path] = id
			mut d := c.data_of(id)
			d.dependents[u64(w)] = true
		}
		c.waiting_on_import[path] = []ShaderId{}
	}
	for imp in shader.imports {
		k := import_key(imp)
		if import_id := c.import_path_shaders[k] {
			mut d := c.data_of(id)
			d.resolved_imports[k] = import_id
			mut idd := c.data_of(import_id)
			idd.dependents[u64(id)] = true
		} else {
			mut w := c.waiting_on_import[k] or { []ShaderId{} }
			w << id
			c.waiting_on_import[k] = w
		}
	}
	if key := shader.module_key() {
		if existing := c.module_path_to_id[key] {
			if existing != id {
				log.warn('Shader module path `${key}` was registered to a different shader, replacing with `${shader.path}`')
				pipelines << c.clear(existing)
			}
		}
		c.module_path_to_id[key] = id
	} else {
		log.warn('Shader `${shader.path}` has a malformed import path `${shader.import_path.path}`')
	}
	c.shaders[u64(id)] = &Shader{
		...shader
	}
	return pipelines
}

// remove removes shader `id` and returns the pipelines that must be
// re-queued.
pub fn (mut c ShaderCache) remove(id ShaderId) []CachedPipelineId {
	pipelines := c.clear(id)
	if shader := c.shaders[u64(id)] {
		k := import_key(shader.import_path)
		if p := c.import_path_shaders[k] {
			if p == id {
				c.import_path_shaders.delete(k)
			}
		}
		if key := shader.module_key() {
			if m := c.module_path_to_id[key] {
				if m == id {
					c.module_path_to_id.delete(key)
				}
			}
		}
		c.shaders.delete(u64(id))
	}
	return pipelines
}
