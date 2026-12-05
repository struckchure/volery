module environment_render

import volery.pkg.environment
import volery.pkg.shader
import volery.shaders.gen

// The source chain averages 2x2 texels per face down to 1x1.
fn test_generated_mip_chain() ! {
	size := 4
	mut data := []f32{len: size * size * 24}
	for face in 0 .. 6 {
		for i in 0 .. size * size {
			data[(face * size * size + i) * 4] = f32(face)
			data[(face * size * size + i) * 4 + 1] = f32(i % 2)
			data[(face * size * size + i) * 4 + 3] = 1
		}
	}
	chain := generated_mip_chain(environment.CubeLevel{ size: size, data: data })!
	assert chain.len == 3
	assert chain[1].len == 2 * 2 * 24 && chain[2].len == 24
	// Face 5's red is 5 at every mip; green averages to 0.5.
	assert chain[2][5 * 4] == 5
	assert chain[2][5 * 4 + 1] == 0.5
	assert chain[1][(3 * 4 + 1) * 4 + 1] == 0.5
	if _ := generated_mip_chain(environment.CubeLevel{ size: 2, data: []f32{len: 3} }) {
		assert false
	}
	assert generated_mips_for(256) == 9
}

// Bevy's radiance sample counts: 32 × 2^⌊4 roughness⌋.
fn test_generated_radiance_samples() {
	assert generated_radiance_samples(0) == 32
	assert generated_radiance_samples(0.25) == 64
	assert generated_radiance_samples(0.5) == 128
	assert generated_radiance_samples(0.99) == 256
	assert generated_radiance_samples(1) == 512
}

// The two filters compile on every compute dialect: the source array at
// view 0, the rgba16f output array as a storage image at view 1, the
// constants in uniform block 0, 8x8 workgroups.
fn test_generated_filter_programs_compile() {
	t := gen.table()
	for d in [shader.Dialect.metal_macos, .glsl430, .hlsl5] {
		for module_name in ['pbr::light_probe::environment_radiance',
			'pbr::light_probe::environment_irradiance'] {
			v := t.get(module_name, d, []) or { panic('${d} ${module_name}: ${err}') }
			assert v.workgroup_size == [8, 8, 1]
			assert v.views.filter(it.kind == .storage_image).map('${it.slot}:${it.access_format}') == [
				'1:rgba16f',
			]
			assert v.views.any(it.slot == 0 && it.kind == .texture)
			assert v.uniform_blocks.any(it.slot == 0)
		}
	}
}

// Without compute (D15) the two filters are fullscreen fragment programs on
// every dialect: the source array at view 0, the constants in uniform
// block 0, no storage images.
fn test_generated_filter_raster_programs_compile() {
	t := gen.table()
	for d in [shader.Dialect.glsl410, .metal_macos, .glsl430, .hlsl5] {
		for module_name in ['pbr::light_probe::environment_radiance_raster',
			'pbr::light_probe::environment_irradiance_raster'] {
			v := t.get(module_name, d, []) or { panic('${d} ${module_name}: ${err}') }
			assert !v.views.any(it.kind == .storage_image), '${d} ${module_name}'
			assert v.views.any(it.slot == 0 && it.kind == .texture && it.stage == .fragment), '${d} ${module_name}'
			assert v.uniform_blocks.any(it.slot == 0 && it.size == 16), '${d} ${module_name}'
		}
	}
}
