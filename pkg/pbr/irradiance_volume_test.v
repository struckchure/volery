module pbr

import volery.pkg.image
import volery.pkg.math
import volery.pkg.shader
import volery.shaders.gen

fn irradiance_test_volume(x u32, y u32, z u32, value f32) image.Image {
	mut img := image.Image.new_3d(x, 2 * y, 3 * z, .rgba32_float)
	for i in 0 .. int(x * 2 * y * 3 * z) {
		unsafe {
			p := &f32(&img.data[i * 16])
			p[0], p[1], p[2], p[3] = value, value * 2, f32(i), 1
		}
	}
	return img
}

fn irradiance_test_f32(bytes []u8, index int) f32 {
	return unsafe { *(&f32(&bytes[index * 4])) }
}

// Bevy's layout is validated: x wide, 2y high, 3z deep, 3D.
fn test_irradiance_volume_resolution() ! {
	assert irradiance_volume_resolution(irradiance_test_volume(4, 3, 2, 1))! == [4, 3, 2]!
	if _ := irradiance_volume_resolution(image.Image.new(4, 6, .rgba32_float)) {
		assert false // 2D
	}
	if _ := irradiance_volume_resolution(image.Image.new_3d(4, 5, 6, .rgba32_float)) {
		assert false // odd height
	}
	if _ := irradiance_volume_resolution(image.Image.new_3d(4, 6, 4, .rgba32_float)) {
		assert false // depth not a multiple of 3
	}
}

// Volumes sit side by side along X; the atlas takes the largest height and
// depth; voxels keep their values and order.
fn test_irradiance_atlas_packs_along_x() ! {
	a := irradiance_test_volume(2, 1, 1, 0.5)
	b := irradiance_test_volume(3, 2, 2, 0.25)
	atlas := build_irradiance_atlas([&a, &b], 'k')!
	assert atlas.width == 5 && atlas.height == 4 && atlas.depth == 6
	assert atlas.data.len == 5 * 4 * 6 * 16
	// a's voxel (1, 1, 2) is its index (2 * 2 + 1) * 2 + 1 = 11.
	o := ((2 * 4 + 1) * 5 + 1) * 4
	assert irradiance_test_f32(atlas.data, o) == 0.5
	assert irradiance_test_f32(atlas.data, o + 2) == 11
	// b's voxel (0, 0, 0) at column 2.
	assert irradiance_test_f32(atlas.data, 2 * 4) == 0.25
	assert irradiance_test_f32(atlas.data, 2 * 4 + 1) == 0.5
}

// Records go from texel 512 of the probe row; unpacked volumes are skipped.
fn test_irradiance_volume_records() ! {
	mut row := []f32{len: 4096}
	n := pack_irradiance_volumes([
		IrradianceVolumeRecord{
			light_from_world:    math.mat4_identity
			falloff:             math.Vec3{0.1, 0.2, 0.3}
			intensity:           300
			affects_lightmapped: true
			offset:              7
			resolution:          [4, 3, 2]!
		},
		IrradianceVolumeRecord{
			light_from_world: math.mat4_identity
		},
	], mut row)!
	assert n == 1
	o := irradiance_volume_first_texel * 4
	assert row[o] == 1 && row[o + 5] == 1 && row[o + 10] == 1
	assert row[o + 15] == 300
	assert row[o + 16] == 7 && row[o + 17] == 4 && row[o + 18] == 3 && row[o + 19] == 2
	assert row[o + 20] == 1
	assert row[o + reflection_probe_texels * 4 + 16] == 0
	// The light texture gets the probe row for volumes alone.
	packed := pack_physical_lighting(PhysicalLighting{
		volumes: [
			IrradianceVolumeRecord{
				light_from_world: math.mat4_identity
				offset:           0
				resolution:       [1, 1, 1]!
			},
		]
	})!
	assert packed.texture.height == 2
}

// The IRRADIANCE_VOLUME variant samples the 3D atlas at view 11 on every
// backend that keeps it (Bevy's WebGL2 rule turns it off on GL 4.1).
fn test_irradiance_volume_variants() {
	t := gen.table()
	defs := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS', true),
		shader.def_bool('IRRADIANCE_VOLUME', true)]
	for d in shader.all_dialects() {
		if d == .glsl410 {
			continue
		}
		v := t.get('pbr::render::standard_material', d, defs) or { panic('${d}: ${err}') }
		views := v.views.filter(it.slot == irradiance_volume_view_slot)
		assert views.len == 1 && views[0].stage == .fragment
	}
}
