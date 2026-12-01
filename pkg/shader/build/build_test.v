module build

import os
import volery.pkg.shader

const repo = os.real_path(os.join_path(os.dir(@FILE), '..', '..', '..'))

fn shdc() ?string {
	res := os.exec([@VEXE, 'run', os.join_path(repo, 'tools', 'deps.vsh'), '--path'])
	if res.exit_code != 0 {
		eprintln('skipping: sokol-shdc unavailable (tools/deps.vsh --path failed)')
		return none
	}
	return res.output.trim_space()
}

fn test_manifest_axes() {
	specs := parse_manifest('root a/b.glsl\naxis - | X | Y+N=2\naxis Z\ndialect glsl410 B=4u\n')!
	assert specs.len == 1
	sets := specs[0].def_sets()
	assert sets.len == 3
	assert sets.map(shader.defs_string(it)) == ['Z', 'X,Z', 'N=2,Y,Z']
	assert specs[0].dialect_defs['glsl410'][0].str() == 'B=4u'
	parse_manifest('axis X') or { return }
	assert false, 'axis before root'
}

fn test_variant_key_ignores_order() {
	a := shader.variant_key('pbr::render::mesh', [shader.def('B'), shader.def('A')])
	b := shader.variant_key('pbr::render::mesh', [shader.def('A'), shader.def('B')])
	assert a == b
	assert a != shader.variant_key('pbr::render::mesh', [shader.def('A')])
}

// Every engine variant compiles for every backend dialect; D18: sokol-shdc
// applies no clip-space fixup of its own, so GL vertex code has exactly
// the one depth remap Volery adds and the other dialects none.
//
// Opt-in since sokol-shdc left the build (runtime shader compilation plan,
// S6): about 20 minutes for every variant. VOLERY_SHDC_TESTS=1 runs it;
// tools/shader_parity.vsh covers the same build.
fn test_engine_variants_compile_for_every_dialect() {
	if os.getenv('VOLERY_SHDC_TESTS') != '1' {
		eprintln('skipping: set VOLERY_SHDC_TESTS=1 to build every variant with sokol-shdc')
		return
	}
	bin := shdc() or { return }
	src := os.join_path(repo, 'shaders')
	// Per process: two runs at once must not delete each other's output.
	out := os.join_path(os.temp_dir(), 'volery_shader_build_test_${os.getpid()}')
	os.rmdir_all(out) or {}
	defer {
		os.rmdir_all(out) or {}
		os.rmdir_all(os.join_path(out, '..', 'volery_shader_build_test_app_${os.getpid()}')) or {}
	}
	lib := load_library(src, 'embedded://', ['gen'])!
	specs := parse_manifest(os.read_file(os.join_path(src, 'variants.manifest'))!)!
	mut expected := 0
	for s in specs {
		expected += s.def_sets().len * shader.all_dialects().len
	}
	res := build(lib, specs, Options{
		shdc:          bin
		out_dir:       out
		log:           false
		keep_variants: true
	})!
	assert res.variants.len == expected
	assert res.compiled == expected
	for d in shader.all_dialects() {
		assert res.variants.filter(it.dialect == d).len == expected / shader.all_dialects().len
	}
	for v in res.variants {
		if v.vertex.is_empty() {
			continue
		}
		remaps := v.vertex.source.count('gl_Position.z =')
		if v.dialect.is_gl() {
			assert remaps == 1, '${v.module} ${v.dialect}: ${remaps} depth remaps'
		} else {
			assert remaps == 0 && !v.vertex.source.contains('gl_Position.z'), '${v.module} ${v.dialect}'
		}
	}
	// Reflection: slots from the slot map; GL names as sokol's C output.
	t := shader.VariantTable.new(res.variants)
	blit := t.get('core_pipeline::blit', .glsl410, [shader.def('SRGB_TO_LINEAR')])!
	assert blit.views.len == 1 && blit.views[0].slot == 0 && blit.samplers[0].slot == 0
	assert blit.pairs[0].glsl_name.len > 0
	mesh := t.get('pbr::render::mesh', .glsl410, [shader.def('VERTEX_POSITIONS'),
		shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)])!
	view := mesh.uniform_blocks.filter(it.slot == shader.ub_view)[0]
	assert view.size == 784 // Bevy's ViewUniform
	assert mesh.uniform_blocks.any(it.slot == shader.ub_mesh)
	assert mesh.views.len == 0 // uniform batch, no storage buffer on GL 4.1
	metal := t.get('pbr::render::mesh', .metal_macos, [shader.def('VERTEX_POSITIONS')])!
	assert metal.views.any(it.kind == .storage_buffer && it.slot == shader.view_mesh_storage)
	t.get('pbr::render::mesh', .metal_macos, [shader.def('NOPE')]) or {
		assert err.msg().contains('pbr::render::mesh') && err.msg().contains('NOPE')
	}
	// Unchanged sources are skipped.
	again := build(lib, specs, Options{
		shdc:    bin
		out_dir: out
		log:     false
	})!
	assert again.compiled == 0 && again.skipped == expected
	// The generated table compiles and reads its variants from disk.
	app := os.join_path(out, '..', 'volery_shader_build_test_app_${os.getpid()}')
	os.rmdir_all(app) or {}
	os.mkdir_all(app)!
	os.cp_all(out, os.join_path(app, 'gen'), true)!
	os.write_file(os.join_path(app, 'main.v'), 'module main\nimport gen\nfn main() {\n\tt := gen.table()\n\tvs := t.load_all(.glsl410, 1) or { panic(err) }\n\tassert vs[0].vertex.source.len + vs[0].compute.source.len > 0\n\tprintln(t.len())\n}\n')!
	vpath := '@vlib|${os.dir(repo)}|@vmodules'
	r := os.exec([@VEXE, '-path', vpath, 'run', app])
	assert r.exit_code == 0, r.output
	assert r.output.trim_space().int() == expected / shader.all_dialects().len // the glsl410 index
}

fn test_relative_path() {
	assert relative_path('/a/b/gen', '/a/b') == '..'
	assert relative_path('/a/x/gen', '/a/b/shaders') == '../../b/shaders'
	assert relative_path('/a/b', '/a/b') == '.'
}

// The generated table points at its sources relative to itself.
fn test_write_source_table() {
	out := os.join_path(os.temp_dir(), 'volery_source_table_${os.getpid()}', 'gen')
	defer {
		os.rmdir_all(os.dir(out)) or {}
	}
	path := write_source_table(out, 'gen', [shader.SourceDir{os.dir(out), 'shaders/'}])!
	text := os.read_file(path)!
	assert text.contains("shader.SourceDir{os.join_path(here, '..'), 'shaders/'}")
	assert text.contains('compile.variant_compiler()')
}
