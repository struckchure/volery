module pbr

import math as stdmath
import volery.pkg.material
import volery.pkg.render
import volery.pkg.shader
import volery.shaders.gen

// Bevy's defaults (`OrderIndependentTransparencySettings::default`).
fn test_oit_settings_defaults_match_bevy() {
	s := OrderIndependentTransparencySettings{}
	assert s.sorted_fragment_max_count == 8
	assert s.fragments_per_pixel_average == 4
	assert s.alpha_threshold == 0
}

// The buffer holds Bevy's heads (one per pixel) and nodes (pixels × the
// average), after an eight-word header written at creation.
fn test_oit_buffer_layout_and_header() {
	l := oit_buffer_layout(4, 3, OrderIndependentTransparencySettings{
		fragments_per_pixel_average: 2.5
		alpha_threshold:             0.25
	})
	assert l.capacity == 30
	assert l.words() == oit_header_words + 12 + 30 * oit_node_words
	data := l.initial_data()
	assert data.len == l.words() * 4
	word := fn [data] (i int) u32 {
		return u32(data[i * 4]) | (u32(data[i * 4 + 1]) << 8) | (u32(data[i * 4 + 2]) << 16) | (u32(data[i * 4 + 3]) << 24)
	}
	assert word(0) == 0 // node counter
	assert word(1) == 30 // capacity
	assert word(2) == stdmath.f32_bits(0.25)
	assert word(3) == 4 && word(4) == 3
	for i in oit_header_words .. l.words() {
		assert word(i) == 0 // empty heads (0 ends a list) and nodes
	}
	// A layout change (resize, average, threshold) makes a new buffer.
	assert l != oit_buffer_layout(4, 3, OrderIndependentTransparencySettings{
		fragments_per_pixel_average: 2.5
	})
	assert oit_buffer_layout(4, 3, OrderIndependentTransparencySettings{
		fragments_per_pixel_average: -1
	}).capacity == 0
}

// Bevy's OIT alpha modes: blend, premultiplied and add.
fn test_oit_alpha_modes() {
	assert oit_alpha_mode(.blend)
	assert oit_alpha_mode(.premultiplied)
	assert oit_alpha_mode(.add)
	for m in [material.AlphaMode.opaque, .mask, .multiply, .alpha_to_coverage] {
		assert !oit_alpha_mode(m)
	}
}

struct OitOptOutExtension {}

fn (e OitOptOutExtension) enable_oit() bool {
	return false
}

struct OitDefaultExtension {}

// `enable_oit()` is true unless the material or extension says otherwise
// (Bevy's default method; forward decals opt out, as in Bevy).
fn test_material_enable_oit() {
	assert material_enable_oit[OitDefaultExtension]()
	assert !material_enable_oit[OitOptOutExtension]()
	assert material_enable_oit[StandardMaterial]()
	assert !material_enable_oit[ForwardDecalMaterialExt]()
}

fn oit_test_defs(d shader.Dialect) []shader.ShaderDefVal {
	mut defs := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS', true),
		shader.def_bool('MATERIAL_OIT_ENABLED', true), shader.def_bool('DEPTH_PREPASS', true)]
	if d == .glsl410 {
		defs << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
	}
	return defs
}

// The OIT material variant compiles on the storage dialects: the word
// buffer is a read-write fragment storage buffer at view 7, written with
// atomics, and the fragment stage runs early depth tests (spike evidence,
// spec §3.8: SPIRV-Cross translates GLSL's atomicAdd / atomicExchange to
// MSL's atomic_*_explicit on device atomic_uint, HLSL 5's RWByteAddressBuffer
// Interlocked*, and keeps GLSL 4.3's).
fn test_oit_material_variants_on_storage_dialects() {
	t := gen.table()
	for d in [shader.Dialect.metal_macos, .glsl430, .hlsl5] {
		v := t.get('pbr::render::standard_material', d, oit_test_defs(d)) or {
			panic('${d}: ${err}')
		}
		views := v.views.filter(it.slot == oit_buffer_view_slot)
		assert views.len == 1
		assert views[0].kind == .storage_buffer && views[0].stage == .fragment
		assert !views[0].readonly
		src := v.fragment.source
		match d {
			.metal_macos {
				assert src.contains('[[ early_fragment_tests ]]')
				assert src.contains('atomic_fetch_add_explicit')
				assert src.contains('atomic_exchange_explicit')
				assert views[0].msl_buffer_n >= 8 // after the uniform buffers
			}
			.hlsl5 {
				assert src.contains('[earlydepthstencil]')
				assert src.contains('RWByteAddressBuffer')
				assert src.contains('InterlockedAdd') && src.contains('InterlockedExchange')
				// UAVs follow the one colour target (sokol's rule).
				assert views[0].hlsl_register_u_n >= 1
			}
			else {
				assert src.contains('layout(early_fragment_tests) in;')
				assert src.contains('atomicAdd') && src.contains('atomicExchange')
			}
		}
		// Without the def the buffer is not bound and tests stay late.
		mut plain := oit_test_defs(d)
		plain = plain.filter(it.name != 'MATERIAL_OIT_ENABLED')
		pv := t.get('pbr::render::standard_material', d, plain) or { panic('${d}: ${err}') }
		assert !pv.views.any(it.slot == oit_buffer_view_slot)
	}
}

// The resolve compiles on the storage dialects with Bevy's sort size as a
// def, reading and clearing the lists at view 7.
fn test_oit_resolve_program_compiles() {
	t := gen.table()
	for d in [shader.Dialect.metal_macos, .glsl430, .hlsl5] {
		for count in [u32(8), 4] {
			v := t.get(oit_resolve_module, d, [
				shader.def_uint('SORTED_FRAGMENT_MAX_COUNT', count),
			]) or { panic('${d}: ${err}') }
			views := v.views.filter(it.slot == oit_buffer_view_slot)
			assert views.len == 1 && views[0].kind == .storage_buffer
			assert views[0].stage == .fragment && !views[0].readonly
		}
	}
}

// Bevy's resolve pipeline: premultiplied OVER into the view's target, the
// depth untouched, the sort size a def.
fn test_oit_resolve_pipeline_descriptor() {
	format := render.ViewTargetFormat{
		color: .rgba16_float
		depth: .depth32_float
	}
	d := oit_resolve_pipeline_descriptor(format, 6)
	assert d.shader_module == oit_resolve_module
	assert d.shader_defs.any(it.name == 'SORTED_FRAGMENT_MAX_COUNT')
	ds := d.depth_stencil or { panic('no depth state') }
	assert !ds.depth_write_enabled && ds.depth_compare == .always
	fragment := d.fragment or { panic('no fragment state') }
	blend := fragment.targets[0].blend or { panic('no blend') }
	assert blend.color.src_factor == .one && blend.color.dst_factor == .one_minus_src_alpha
	assert blend.alpha.src_factor == .one && blend.alpha.dst_factor == .one_minus_src_alpha
}
