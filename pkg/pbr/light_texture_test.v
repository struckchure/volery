module pbr

import math as stdmath
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.light
import volery.pkg.math
import volery.pkg.shader
import volery.pkg.transform
import volery.shaders.gen

fn light_texture_test_f32(bytes []u8, index int) f32 {
	return unsafe { *(&f32(&bytes[index * 4])) }
}

// The masks become layers of the largest mask's size; R is kept sRGB-encoded.
fn test_light_texture_layers_resample_to_one_size() ! {
	mut small := image.Image.new(2, 2, .rgba8_unorm_srgb)
	small.data[0] = 200 // texel (0, 0) red
	mut linear := image.Image.new(4, 4, .rgba8_unorm)
	for i in 0 .. 16 {
		linear.data[i * 4] = 255
	}
	layers := build_light_texture_layers([&small, &linear], 'k')!
	assert layers.size == 4 && layers.layers == 2
	assert layers.data.len == 2 * 4 * 4 * 4
	// Layer 0: the 2x2 mask scaled up, texel (0,0) covers (0..1, 0..1).
	assert layers.data[0] == 200 && layers.data[4] == 200 && layers.data[8] == 0
	// Layer 1: linear 1.0 stays 255 in sRGB.
	assert layers.data[4 * 4 * 4] == 255
	assert srgb_encode(0.5) == 188
	if _ := build_light_texture_layers([&image.Image{
		width:  2
		height: 2
	}], 'x')
	{
		assert false
	}
}

fn test_light_texture_records_extract_and_pack() ! {
	mut world := ecs.World.new()
	view := world.spawn_empty()
	handle := asset.Handle[image.Image]{}
	spot := world.spawn(light.SpotLight{
		range:       10
		outer_angle: 0.25
		inner_angle: 0.25
	})
	world.insert(spot, light.SpotLightTexture{ image: handle })!
	world.insert(spot, transform.GlobalTransform{
		affine: math.affine3a_from_translation(math.Vec3{0, 0, -3})
	})!
	point := world.spawn(light.PointLight{ range: 10 })
	world.insert(point, light.PointLightTexture{
		image:          handle
		cubemap_layout: .sequence_horizontal
	})!
	world.insert(point, transform.GlobalTransform{
		affine: math.affine3a_from_translation(math.Vec3{1, 0, -3})
	})!
	sun := world.spawn(light.DirectionalLight{})
	world.insert(sun, light.DirectionalLightTexture{ image: handle, tiled: true })!
	plain := world.spawn(light.PointLight{ range: 10 })
	world.insert(plain, transform.GlobalTransform{
		affine: math.affine3a_from_translation(math.Vec3{2, 0, -3})
	})!
	mut data := extract_physical_lighting(mut world, view, camera.Projection{}, math.mat4_identity)!
	assert data.lights.len == 4
	assert data.textures.len == 3
	// Snapshot order: directional, points, spots.
	assert data.lights.map(it.texture) == [0, 1, -1, 2]
	assert data.textures[0].tag == 1
	assert data.textures[1].tag == 3
	assert stdmath.abs(data.textures[2].tan_angle - f32(stdmath.tan(0.25))) < 0.000001
	assert data.textures[2].local_from_world.transform_point3(math.Vec3{0, 0, -3}).abs_diff_eq(math.Vec3{},
		0.00001)
	// Unloaded masks (layer -1) do not texture their lights.
	unloaded := pack_physical_lighting(data)!
	unloaded_start := 1 + (int(unloaded.uniform[11]) * 16 + 4095) / 4096
	assert int(unloaded.texture.height) == unloaded_start
	assert light_texture_test_f32(unloaded.texture.data, 14) == 0
	data.textures[0].layer = 0
	data.textures[2].layer = 1
	packed := pack_physical_lighting(data)!
	// The records start after the cluster masks, at 1 + ceil(cells * 16 /
	// 4096), as the shader derives it.
	start := 1 + (int(packed.uniform[11]) * 16 + 4095) / 4096
	assert start == int(packed.texture.height) - 1
	assert packed.uniform[13] == 0 // block 6 reserved.y stays contact shadows'
	// Light 0 (directional) -> record 1, light 3 (spot) -> record 3; the
	// point's mask is unloaded.
	assert light_texture_test_f32(packed.texture.data, 14) == 1
	assert light_texture_test_f32(packed.texture.data, 16 + 14) == 0
	assert light_texture_test_f32(packed.texture.data, 3 * 16 + 14) == 3
	row := start * 4096
	// Spot record: translation row 2 holds +3 (local z of the origin).
	assert light_texture_test_f32(packed.texture.data, row + 2 * 16 + 11) == 3
	assert light_texture_test_f32(packed.texture.data, row + 2 * 16 + 12) == 1
	assert stdmath.abs(light_texture_test_f32(packed.texture.data, row + 2 * 16 + 14) - f32(stdmath.tan(0.25))) < 0.000001
}

// LIGHT_TEXTURES declares the array in view 9 (sampler 2): one more image
// unit, which a plain material has on GL 4.1 together with the LTC tables.
fn test_light_textures_variant_and_gl41_budget() {
	t := gen.table()
	base := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS', true),
		shader.def_bool('LIGHT_TEXTURES', true)]
	for d in shader.all_dialects() {
		mut defs := base.clone()
		if d == .glsl410 {
			defs << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
		}
		v := t.get('pbr::render::standard_material', d, defs) or { panic('${d}: ${err}') }
		views := v.views.filter(it.slot == light_textures_view_slot)
		assert views.len == 1 && views[0].stage == .fragment
		assert v.views.filter(it.kind == .texture && it.stage == .fragment).len == 12
	}
	mut both := base.clone()
	both << shader.def_bool('AREA_LIGHT_LUTS', true)
	both << shader.def_bool('PCSS_SAMPLERS_AVAILABLE', true)
	both << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
	v := t.get('pbr::render::standard_material', .glsl410, both) or { panic(err) }
	assert v.pairs.filter(it.stage == .fragment).len == 13
	assert light_textures_view_key(12345) == mesh_key_none
}
