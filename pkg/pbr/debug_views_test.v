module pbr

import volery.pkg.shader
import volery.shaders.gen

// Bevy's cascade and cluster debug views are shader defs of the forward
// program (`DIRECTIONAL_LIGHT_SHADOW_MAP_DEBUG_CASCADES`,
// `CLUSTERED_FORWARD_DEBUG_*`), set by a material's `specialize`. Each
// compiles on every dialect and reads nothing the plain program does not
// (GL 4.1's image budget is unchanged).
fn test_debug_view_defs_compile_without_new_inputs() {
	t := gen.table()
	debug_defs := [
		['DIRECTIONAL_LIGHT_SHADOW_MAP_DEBUG_CASCADES'],
		['CLUSTERED_FORWARD_DEBUG_Z_SLICES'],
		['CLUSTERED_FORWARD_DEBUG_CLUSTER_COMPLEXITY'],
		['CLUSTERED_FORWARD_DEBUG_CLUSTER_COHERENCY'],
		['DIRECTIONAL_LIGHT_SHADOW_MAP_DEBUG_CASCADES', 'CLUSTERED_FORWARD_DEBUG_Z_SLICES',
			'CLUSTERED_FORWARD_DEBUG_CLUSTER_COMPLEXITY', 'CLUSTERED_FORWARD_DEBUG_CLUSTER_COHERENCY'],
	]
	for d in shader.all_dialects() {
		mut base := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS',
			true)]
		if d == .glsl410 {
			base << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
		}
		plain := t.get('pbr::render::standard_material', d, base) or { panic('${d}: ${err}') }
		for names in debug_defs {
			mut defs := base.clone()
			for n in names {
				defs << shader.def_bool(n, true)
			}
			v := t.get('pbr::render::standard_material', d, defs) or {
				panic('${d} ${names}: ${err}')
			}
			assert v.views.map(it.slot) == plain.views.map(it.slot), '${d} ${names}'
			assert v.uniform_blocks.map(it.slot) == plain.uniform_blocks.map(it.slot), '${d} ${names}'
		}
	}
}
