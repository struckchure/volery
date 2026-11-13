// Module material is the type-erased material plumbing (Bevy's
// `bevy_material` and `AsBindGroup`): field attributes say how a material
// struct binds, `MaterialProperties` holds a material type's packers as
// function values, and `AlphaMode` routes it to a render phase.
module material

// Uniform puts a field in uniform block `binding` (Bevy's
// `#[uniform(N)]`); fields with the same binding share one std140 block,
// in declaration order. Use as `@[material.Uniform(0)]`.
@[attribute]
pub struct Uniform {
pub:
	binding int
}

// Texture binds an image handle field (Bevy's `#[texture(N)]`). Use as
// `@[material.Texture(1)]`; the dimension is 2D unless the field also has
// `material.Dimension`.
@[attribute]
pub struct Texture {
pub:
	binding int
}

// Dimension is a texture field's dimension (Bevy's `#[texture(N,
// dimension = "...")]`), one of Bevy's names: `1d`, `2d`, `2d_array`,
// `cube`, `cube_array`, `3d`. Use as `@[material.Dimension: 'cube']`.
@[attribute]
pub struct Dimension {
pub:
	dimension string
}

// TextureDimension is a texture binding's dimension (Bevy's
// `TextureViewDimension`).
pub enum TextureDimension {
	d1
	d2
	d2_array
	cube
	cube_array
	d3
}

// texture_dimension_from returns the dimension of a Bevy dimension name.
pub fn texture_dimension_from(name string) !TextureDimension {
	return match name.trim('\'"') {
		'1d' { .d1 }
		'2d' { .d2 }
		'2d_array' { .d2_array }
		'cube' { .cube }
		'cube_array' { .cube_array }
		'3d' { .d3 }
		else { error('material: unknown texture dimension `${name}`') }
	}
}

// Sampler binds the sampler of the image in the same field (Bevy's
// `#[sampler(N)]`). Use as `@[material.Sampler(2)]`.
@[attribute]
pub struct Sampler {
pub:
	binding int
}

// Key puts a field into the material's pipeline key (Bevy's
// `#[bind_group_data]` key). Use as `@[material.Key]`.
@[attribute]
pub struct Key {}

// AlphaMode is how a material blends (Bevy's `AlphaMode`), which also
// picks its render phase.
pub enum AlphaMode {
	opaque
	mask // with `alpha_cutoff`
	blend
	premultiplied
	add
	multiply
	alpha_to_coverage
}

// RenderPhaseType is the phase a material's items go to (Bevy's
// `RenderPhaseType`).
pub enum RenderPhaseType {
	opaque
	alpha_mask
	transmissive
	transparent
}

// phase returns the phase for an alpha mode.
pub fn (a AlphaMode) phase() RenderPhaseType {
	return match a {
		.opaque, .alpha_to_coverage { .opaque }
		.mask { .alpha_mask }
		.blend, .premultiplied, .add, .multiply { .transparent }
	}
}

// UniformBlock is one packed uniform block.
pub struct UniformBlock {
pub:
	binding int
	bytes   []u8
}

// TextureBinding is one texture field: its binding, its sampler binding
// (-1 if none), its dimension and the image's asset key (empty when the
// field is none, which binds the fallback image).
pub struct TextureBinding {
pub:
	binding         int
	sampler_binding int              = -1
	dimension       TextureDimension = .d2
	image_key       string
}

// layout_of returns `M`'s uniform bindings and texture bindings from its
// field attributes, in declaration order.
pub fn layout_of[M]() ([]int, []TextureBinding) {
	mut uniforms := []int{}
	mut textures := []TextureBinding{}
	$for f in M.fields {
		mut tex := -1
		mut smp := -1
		mut dim := TextureDimension.d2
		$for a in f.attributes {
			$if a.name == 'Uniform' || a.name == 'material.Uniform' {
				b := a.arg.int()
				if b !in uniforms {
					uniforms << b
				}
			} $else $if a.name == 'Texture' || a.name == 'material.Texture' {
				tex = a.arg.int()
			} $else $if a.name == 'Sampler' || a.name == 'material.Sampler' {
				smp = a.arg.int()
			} $else $if a.name == 'Dimension' || a.name == 'material.Dimension' {
				dim = texture_dimension_from(a.arg) or { panic(err) }
			}
		}
		if tex >= 0 {
			textures << TextureBinding{
				binding:         tex
				sampler_binding: smp
				dimension:       dim
			}
		}
	}
	return uniforms, textures
}

// pack_uniforms packs `m`'s uniform fields into std140 blocks, one per
// binding (Bevy's `AsBindGroup::as_bind_group` uniform part).
pub fn pack_uniforms[M](m &M) []UniformBlock {
	bindings, _ := layout_of[M]()
	mut out := []UniformBlock{cap: bindings.len}
	for b in bindings {
		mut w := Std140{}
		$for f in M.fields {
			mut in_block := false
			$for a in f.attributes {
				$if a.name == 'Uniform' || a.name == 'material.Uniform' {
					in_block = a.arg.int() == b
				}
			}
			if in_block {
				w.put(m.$(f.name))
			}
		}
		out << UniformBlock{
			binding: b
			bytes:   w.finish()
		}
	}
	return out
}

// material_key hashes `m`'s `@[Key]` fields (ints, u32, bools and enums)
// into a pipeline key with FNV-1a; equal keys share a specialised
// pipeline. Other field types are not read: copying a field of an aliased
// generic type (`math.Vec3`) into a local miscompiles on the pinned V.
pub fn material_key[M](m &M) u64 {
	mut h := u64(0xcbf29ce484222325)
	$for f in M.fields {
		mut is_key := false
		$for a in f.attributes {
			$if a.name == 'Key' || a.name == 'material.Key' {
				is_key = true
			}
		}
		if is_key {
			$if f.typ is int {
				h = fnv_mix(h, u64(m.$(f.name)))
			} $else $if f.typ is u32 {
				h = fnv_mix(h, u64(m.$(f.name)))
			} $else $if f.typ is bool {
				h = fnv_mix(h, if m.$(f.name) { u64(1) } else { u64(0) })
			} $else $if f.is_enum {
				h = fnv_mix(h, u64(int(m.$(f.name))))
			}
		}
	}
	return h
}

fn fnv_mix(h u64, v u64) u64 {
	mut x := h
	for i in 0 .. 8 {
		x = (x ^ ((v >> (8 * i)) & 0xff)) * 0x100000001b3
	}
	return x
}
