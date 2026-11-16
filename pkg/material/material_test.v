module material

import volery.pkg.color
import volery.pkg.math

struct Simple {
	tint  color.LinearRgba @[material.Uniform: 0]
	scale f32              @[material.Uniform: 0]
	pos   math.Vec3        @[material.Uniform: 0]
	flag  bool             @[material.Uniform: 0]
	other math.Vec2        @[material.Uniform: 1]
	mode  int              @[material.Key]
	name  string
}

fn f32_at(b []u8, off int) f32 {
	return unsafe { *(&f32(&b[off])) }
}

fn u32_at(b []u8, off int) u32 {
	return unsafe { *(&u32(&b[off])) }
}

fn test_std140_layout_of_mixed_block() {
	m := Simple{
		tint:  color.LinearRgba{0.25, 0.5, 0.75, 1}
		scale: 2
		pos:   math.Vec3{1, 2, 3}
		flag:  true
		other: math.Vec2{7, 8}
	}
	blocks := pack_uniforms(&m)
	assert blocks.len == 2
	b0 := blocks[0].bytes
	assert blocks[0].binding == 0
	// vec4 at 0, f32 at 16, vec3 aligned to 32, bool fills the vec3's last
	// 4 bytes at 44, block rounded to 48.
	assert f32_at(b0, 0) == 0.25
	assert f32_at(b0, 12) == 1
	assert f32_at(b0, 16) == 2
	assert f32_at(b0, 32) == 1
	assert f32_at(b0, 40) == 3
	assert u32_at(b0, 44) == 1
	assert b0.len == 48
	assert blocks[1].binding == 1
	assert f32_at(blocks[1].bytes, 4) == 8
	assert blocks[1].bytes.len == 16
}

fn test_std140_matrices_and_arrays() {
	mut w := Std140{}
	w.put(f32(1))
	w.put(math.mat4_identity)
	w.put([f32(5), 6]!)
	b := w.finish()
	assert f32_at(b, 16) == 1 // mat4 starts at 16
	assert f32_at(b, 16 + 20) == 1 // y_axis.y
	assert f32_at(b, 80) == 5 // array after the mat4, stride 16
	assert f32_at(b, 96) == 6
	assert b.len == 112
}

fn test_layout_and_key() {
	uniforms, textures := layout_of[Simple]()
	assert uniforms == [0, 1]
	assert textures.len == 0
	a := Simple{
		mode: 1
		name: 'a'
	}
	b := Simple{
		mode: 1
		name: 'b'
	}
	c := Simple{
		mode: 2
	}
	assert material_key(&a) == material_key(&b) // name is not a key field
	assert material_key(&a) != material_key(&c)
}

fn test_alpha_mode_phases() {
	assert AlphaMode.opaque.phase() == .opaque
	assert AlphaMode.mask.phase() == .alpha_mask
	assert AlphaMode.blend.phase() == .transparent
}

struct Dims {
	a ?int @[material.Texture: 0; material.Sampler: 0; material.Dimension: '1d']
	b ?int @[material.Texture: 1]
	c ?int @[material.Texture: 2; material.Dimension: 'cube_array']
}

fn test_texture_dimensions() {
	_, textures := layout_of[Dims]()
	assert textures.map(it.dimension) == [TextureDimension.d1, .d2, .cube_array]
	assert textures.map(it.sampler_binding) == [0, -1, -1]
}
