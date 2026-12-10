module shader

import crypto.sha256
import os
import rand

fn store_test_key() VariantCacheKey {
	return VariantCacheKey.new('test::shader', [def('TEXTURED'), def_uint('COUNT', 4)],
		.glsl410, '// composed source\n', 'test-compiler-1/options-1')
}

fn store_test_variant(key VariantCacheKey) ShaderVariant {
	return ShaderVariant{
		module:         key.module
		program:        'test_program'
		dialect:        key.dialect
		key:            variant_key_from_canonical_defs(key.module, key.defs)
		defs:           key.defs
		vertex:         StageFunc{
			source:       '// vertex\nvoid main() { }\n'
			entry:        'main'
			d3d11_target: 'vs_5_0'
		}
		fragment:       StageFunc{
			source:       '// fragment\nvoid main() { }\n'
			entry:        'main'
			d3d11_target: 'ps_5_0'
		}
		attrs:          [
			VertexAttr{
				slot:           2
				base_type:      .uint
				glsl_name:      'position'
				hlsl_sem_name:  'TEXCOORD'
				hlsl_sem_index: 3
			},
		]
		uniform_blocks: [
			UniformBlock{
				stage:             .vertex
				slot:              0
				size:              64
				struct_name:       'View'
				msl_buffer_n:      1
				hlsl_register_b_n: 2
				glsl_uniforms:     [
					GlslUniform{
						typ:         .float4
						array_count: 4
						offset:      0
						glsl_name:   'view'
					},
				]
			},
		]
		views:          [
			ShaderView{
				kind:              .texture
				stage:             .fragment
				slot:              3
				name:              'color'
				image_type:        .cube
				sample_type:       .sint
				multisampled:      true
				readonly:          true
				msl_texture_n:     2
				hlsl_register_t_n: 4
				glsl_binding_n:    5
			},
		]
		samplers:       [
			ShaderSampler{
				stage:             .fragment
				slot:              1
				name:              'color_sampler'
				sampler_type:      .nonfiltering
				msl_sampler_n:     2
				hlsl_register_s_n: 3
			},
		]
		pairs:          [
			TextureSamplerPair{
				stage:        .fragment
				view_slot:    3
				sampler_slot: 1
				glsl_name:    'color_color_sampler'
			},
		]
	}
}

fn test_variant_cache_key_canonical_defs_and_identity() {
	a := VariantCacheKey.new('test::shader', [def('B'), def_int('A', 2), def_uint('A', 4)],
		.glsl410, 'source', 'compiler')
	b := VariantCacheKey.new('test::shader', [def_uint('A', 4), def('B')], .glsl410,
		'source', 'compiler')
	assert a == b
	assert a.id() == b.id()
	assert a.defs == 'A=4u,B'
	assert a.source_hash == sha256.hexhash('source')
	assert a.id() != VariantCacheKey.new('other', [def_uint('A', 4), def('B')],
		.glsl410, 'source', 'compiler').id()
	assert a.id() != VariantCacheKey.new('test::shader', [def_uint('A', 4), def('B')],
		.glsl430, 'source', 'compiler').id()
	assert a.id() != VariantCacheKey.new('test::shader', [def_uint('A', 4), def('B')],
		.glsl410, 'source changed', 'compiler').id()
	assert a.id() != VariantCacheKey.new('test::shader', [def_uint('A', 4), def('B')],
		.glsl410, 'source', 'compiler-2').id()
	for defs in [[def_int('A', 4), def('B')], [def_uint('A', 5), def('B')],
		[def_uint('A', 4), def_bool('B', false)], [def_uint('A', 4)]] {
		assert a.id() != VariantCacheKey.new('test::shader', defs, .glsl410, 'source',
			'compiler').id()
	}
}

fn test_variant_store_round_trip_and_miss_then_write() {
	dir := os.join_path(os.temp_dir(), 'volery_variant_store_${rand.uuid_v4()}')
	defer {
		os.rmdir_all(dir) or {}
	}
	store := VariantStore.on_disk(dir)
	key := store_test_key()
	assert store.get(key) == none
	assert !os.exists(dir)
	variant := store_test_variant(key)
	store.put(key, variant)!
	// Reopening proves this is a disk cache, not just a process-local map.
	reopened := VariantStore.on_disk(dir)
	assert reopened.get(key)? == variant
	assert store.get(key)? == variant
	assert reopened.get(VariantCacheKey{ ...key, source_hash: sha256.hexhash('changed import') }) == none
	assert reopened.get(VariantCacheKey{ ...key, compiler_version: 'compiler-2' }) == none
	// Entries for stale inputs coexist and do not overwrite one another.
	new_key := VariantCacheKey{ ...key, source_hash: sha256.hexhash('changed source') }
	new_variant := store_test_variant(new_key)
	store.put(new_key, new_variant)!
	assert store.get(key)? == variant
	assert store.get(new_key)? == new_variant
	compute := ShaderVariant{
		...variant
		vertex:   StageFunc{}
		fragment: StageFunc{}
		compute:  StageFunc{
			source: 'void main() { }\n'
			entry:  'compute_main'
		}
	}
	// Replacing an entry also round-trips an absent vertex/fragment stage.
	store.put(key, compute)!
	assert reopened.get(key)? == compute
	assert os.ls(dir)!.len == 2
}

fn test_variant_store_corrupt_entries_are_misses_and_can_be_repaired() {
	dir := os.join_path(os.temp_dir(), 'volery_variant_store_${rand.uuid_v4()}')
	defer {
		os.rmdir_all(dir) or {}
	}
	store := VariantStore.on_disk(dir)
	key := store_test_key()
	variant := store_test_variant(key)
	store.put(key, variant)!
	text := os.read_file(store.path(key))!
	entry := decode_stored(text)!
	for damaged in ['', '{', '{}', encode_stored(StoredVariant{
		...entry
		format: variant_cache_format + 1
	}), encode_stored(StoredVariant{
		...entry
		identity: VariantCacheKey{ ...key, compiler_version: 'wrong' }
	}), encode_stored(StoredVariant{
		...entry
		checksum: 'wrong'
	}), encode_stored(StoredVariant{
		...entry
		payload:  '{'
		checksum: sha256.hexhash('{')
	}), encode_stored(StoredVariant{
		...entry
		payload:  '{}'
		checksum: sha256.hexhash('{}')
	})] {
		os.write_file(store.path(key), damaged)!
		assert store.get(key) == none
	}
	// A valid envelope must still contain a variant with the right identity
	// and legal reflection, not merely a decodable payload with a matching hash.
	for invalid in [ShaderVariant{ ...variant, module: 'wrong' },
		ShaderVariant{ ...variant, samplers: [ShaderSampler{ slot: 12 }] }] {
		payload := encode_variant(invalid)
		os.write_file(store.path(key), encode_stored(StoredVariant{
			...entry
			payload:  payload
			checksum: sha256.hexhash(payload)
		}))!
		assert store.get(key) == none
	}
	store.put(key, variant)!
	assert store.get(key)? == variant
	os.rm(store.path(key))!
	assert store.get(key) == none
	// An unreadable/non-file entry is equally disposable.
	os.mkdir(store.path(key))!
	assert store.get(key) == none
}

fn test_variant_store_rejects_invalid_writes_and_reports_io_errors() {
	dir := os.join_path(os.temp_dir(), 'volery_variant_store_${rand.uuid_v4()}')
	defer {
		os.rmdir_all(dir) or {}
	}
	store := VariantStore.on_disk(dir)
	key := store_test_key()
	variant := store_test_variant(key)
	for invalid in [ShaderVariant{ ...variant, module: 'wrong' },
		ShaderVariant{ ...variant, defs: '' }, ShaderVariant{ ...variant, dialect: .hlsl5 },
		ShaderVariant{ ...variant, key: 0 },
		ShaderVariant{ ...variant, vertex: StageFunc{}, fragment: StageFunc{} },
		ShaderVariant{ ...variant, samplers: [ShaderSampler{ slot: 12 }] }] {
		mut rejected := false
		store.put(key, invalid) or { rejected = true }
		assert rejected
	}
	mut rejected := false
	store.put(VariantCacheKey{ ...key, compiler_version: '' }, variant) or { rejected = true }
	assert rejected
	assert !os.exists(dir)
	os.mkdir_all(dir)!
	blocker := os.join_path(dir, 'file')
	os.write_file(blocker, 'not a directory')!
	blocked := VariantStore.on_disk(blocker)
	mut failed := false
	blocked.put(key, variant) or { failed = true }
	assert failed
	assert blocked.get(key) == none
}

// S2 must not change S1's manifest keys, lazy stage loading or error-based
// VariantTable.get contract. This fixture needs no shader compiler.
fn test_variant_store_preserves_s1_table_contract() {
	dir := os.join_path(os.temp_dir(), 'volery_variant_s1_${rand.uuid_v4()}')
	defer {
		os.rmdir_all(dir) or {}
	}
	defs := [def_uint('COUNT', 4), def('TEXTURED')]
	key := store_test_key()
	variant := store_test_variant(key)
	assert variant.key == variant_key(key.module, defs)
	table := VariantTable.new([variant])
	assert *table.get(key.module, key.dialect, defs)! == variant
	os.mkdir_all(os.join_path(dir, 'glsl410'))!
	os.write_file(os.join_path(dir, 'glsl410', index_file_name),
		'${variant.key:016x}\t${variant.module}\ttest_program\t${variant.defs}\treflection.yaml\tvertex.glsl\t-\t-\n')!
	os.write_file(os.join_path(dir, 'reflection.yaml'), 'shaders:
  -
    slang: glsl410
    programs:
      -
        name: test_program
        vertex_func:
          entry_point: main
')!
	disk := VariantTable.on_disk(dir)
	assert disk.len() == 0
	// Creating the source after opening the table verifies lazy I/O.
	os.write_file(os.join_path(dir, 'vertex.glsl'), variant.vertex.source)!
	loaded := disk.get(key.module, key.dialect, defs)!
	assert loaded.key == variant.key
	assert loaded.defs == variant.defs
	assert loaded.vertex.source == variant.vertex.source
	assert loaded.vertex.entry == 'main'
	assert loaded.fragment.is_empty()
	assert disk.len() == 1
	// S1's in-process cache still avoids re-reading a loaded source.
	os.rm(os.join_path(dir, 'vertex.glsl'))!
	assert disk.get(key.module, key.dialect, defs)!.vertex.source == variant.vertex.source
	mut missing := false
	disk.get(key.module, key.dialect, [def('NOT_LISTED')]) or {
		assert err.msg().contains('NOT_LISTED')
		missing = true
	}
	assert missing
}

fn test_variant_cache_key_external_constructor_only_api() {
	dir := os.join_path(os.temp_dir(), 'volery_variant_api_${rand.uuid_v4()}')
	defer {
		os.rmdir_all(dir) or {}
	}
	os.mkdir_all(dir)!
	path := os.join_path(dir, 'main.v')
	repo := os.real_path(os.join_path(os.dir(@FILE), '..', '..'))
	vpath := '@vlib|${os.dir(repo)}|@vmodules'
	source := "module main
import volery.pkg.shader
fn main() {
	key := shader.VariantCacheKey.new('test::shader', [shader.def('A')], .glsl410, 'source', 'compiler')
	store := shader.VariantStore.on_disk('unused')
	_ := store.get(key)
"
	os.write_file(path, source + '}\n')!
	valid := os.exec([@VEXE, '-nocache', '-W', '-path', vpath, '-check', path])
	assert valid.exit_code == 0, valid.output
	os.write_file(path, source + '\tprintln(key.defs)\n}\n')!
	private_field := os.exec([@VEXE, '-nocache', '-W', '-path', vpath, '-check', path])
	assert private_field.exit_code != 0
	assert private_field.output.contains('not public'), private_field.output
}

// The codec reads back exactly what it wrote; a cut or extended text fails.
fn test_variant_codec_round_trip_and_damage() {
	key := store_test_key()
	variant := ShaderVariant{
		...store_test_variant(key)
		workgroup_size: [8, 8, 1]
	}
	text := encode_variant(variant)
	assert decode_variant(text)! == variant
	for n in 0 .. text.len {
		mut failed := false
		decode_variant(text[..n]) or { failed = true }
		assert failed, 'a payload cut to ${n} bytes decoded'
	}
	for damaged in [text + ';', text + '0;', '99999999999999999999999;', '-1;', '7;abc'] {
		mut failed := false
		decode_variant(damaged) or { failed = true }
		assert failed
	}
}
