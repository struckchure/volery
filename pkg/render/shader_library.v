@[has_globals]
module render

import log
import time
import volery.pkg.app
import volery.pkg.shader
import volery.internal.sokol_gfx as sg

// A program's own shader variants (its `assets/shaders`, compiled by
// `tools/shaders.vsh` into a generated table, as the engine's are) next to
// the engine's: Bevy loads a material's shader as an asset and compiles it
// at runtime; Volery compiles every variant at build time and reads it from
// disk when first used, so a program hands its table to the render app
// with `ShaderVariantsPlugin`.

// extra_shader_tables are the tables added by `ShaderVariantsPlugin`.
__global extra_shader_tables = []shader.VariantTable{}

// ShaderVariantsPlugin adds a program's compiled shader variants (the
// `table()` of its generated module) to the lookup of `make_shader`.
pub struct ShaderVariantsPlugin {
pub:
	table shader.VariantTable
}

// is_unique is false: a program may add several tables.
pub fn (p ShaderVariantsPlugin) is_unique() bool {
	return false
}

// build registers the table.
pub fn (p ShaderVariantsPlugin) build(mut _ app.App) {
	extra_shader_tables << p.table
}

// make_shader creates the sokol shader of `module` with `defs`, from the
// program's tables first, then the engine's. Each call makes a new shader;
// callers cache it.
pub fn (c &RenderContext) make_shader(module string, defs []shader.ShaderDefVal) !sg.Shader {
	engine := c.shaders or { return error('render: no shaders for backend ${c.device.backend}') }
	for t in extra_shader_tables {
		if v := t.get(module, engine.dialect, defs) {
			d := shader_desc(v)!
			h := sg.make_shader(d)
			if sg.query_shader_state(h) != .valid {
				return error('render: creating shader ${module} [${v.defs}] failed')
			}
			return h
		}
	}
	return engine.make_shader(module, defs)
}

// shader_dialect returns the dialect of the device's shaders.
pub fn (c &RenderContext) shader_dialect() ?shader.Dialect {
	s := c.shaders?
	return s.dialect
}

// shader_cache holds the shaders made by `cached_shader`.
__global shader_cache = map[string]sg.Shader{}

// cached_shader returns the shader of `module` with `defs`, making it the
// first time (from the program's tables, then the engine's).
pub fn (c &RenderContext) cached_shader(module string, defs []shader.ShaderDefVal) !sg.Shader {
	k := module + '|' + shader.defs_string(shader.canonical_defs(defs))
	if s := shader_cache[k] {
		return s
	}
	s := c.make_shader(module, defs)!
	shader_cache[k] = s
	return s
}

// shader_variant returns the compiled variant of `module` with `defs` for
// the device's dialect (its reflection: uniform blocks, views, samplers).
pub fn (c &RenderContext) shader_variant(module string, defs []shader.ShaderDefVal) !&shader.ShaderVariant {
	engine := c.shaders or { return error('render: no shaders for backend ${c.device.backend}') }
	for t in extra_shader_tables {
		if v := t.get(module, engine.dialect, defs) {
			return v
		}
	}
	return engine.table.get(module, engine.dialect, defs)
}

// reported_shader_errors keeps shader reload errors already logged, so an
// edit that stays broken logs once.
__global reported_shader_errors = map[string]bool{}

// shader_reload_last is when shader sources were last looked at.
__global shader_reload_last = i64(0)

// poll_shader_reload reloads changed shaders at most every 300 ms (the
// asset watcher's debounce), with `-d volery_hot_reload`.
fn poll_shader_reload(mut cache PipelineCache) {
	$if volery_hot_reload ? {
		now := time.ticks()
		if now - shader_reload_last < 300 {
			return
		}
		shader_reload_last = now
		p := contexts[render_app.name] or { return }
		ctx := unsafe { &RenderContext(p) }
		ctx.reload_shaders(mut cache)
	} $else {
		_ = cache
	}
}

// reload_shaders recompiles the shader variants whose `.glsl` sources (or
// their imports) changed, then rebuilds the pipelines made from them in
// place; a variant that does not compile keeps its last good pipeline and
// logs the error once (Bevy reloads shaders as assets).
pub fn (c &RenderContext) reload_shaders(mut cache PipelineCache) {
	engine := c.shaders or { return }
	mut tables := extra_shader_tables.clone()
	tables << engine.table
	for t in tables {
		r := t.reload_changed()
		for e in r.errors {
			if !reported_shader_errors[e] {
				reported_shader_errors[e] = true
				log.error('shader reload: ${e}')
			}
		}
		for v in r.changed {
			if v.dialect != engine.dialect {
				continue
			}
			defs := shader.defs_string(v.defs)
			k := v.module + '|' + defs
			old := shader_cache[k] or { sg.Shader{} }
			shader_cache.delete(k)
			n := cache.rebuild_shader_pipelines(v.module, defs)
			if old.id != 0 {
				sg.destroy_shader(old)
			}
			log.info('shader ${v.module} [${defs}] reloaded, ${n} pipelines rebuilt')
		}
	}
}
