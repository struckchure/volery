module pbr

import math as stdmath
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.light
import volery.pkg.math
import volery.pkg.shader
import volery.pkg.transform
import volery.shaders.gen

fn rect_test_f32(bytes []u8, index int) f32 {
	return unsafe { *(&f32(&bytes[index * 4])) }
}

// A 2a x 2a rect light at height h over the origin, facing down (local -Z
// with the identity rotation).
fn rect_test_light(a f32, h f32) PhysicalLight {
	return PhysicalLight{
		kind:                  .rect
		position:              math.Vec3{0, 0, h}
		direction:             math.Vec3{1, 0, 0}
		up:                    math.Vec3{0, 1, 0}
		radiance:              math.Vec3{1, 1, 1}
		inverse_range_squared: 0.0001
		width:                 2 * a
		height:                2 * a
	}
}

// Point-to-rectangle form factor of a 2a x 2a square centred over the point
// at height h (four corner rectangles, the classic closed form).
fn rect_test_form_factor(a f64, h f64) f64 {
	x := a / h
	s := stdmath.sqrt(1 + x * x)
	return 4 * (2 * x / s * stdmath.atan(x / s)) / (2 * stdmath.pi)
}

fn test_ltc_tables_decode() ! {
	luts := area_light_luts()!
	assert luts.size == 64 && luts.texels.len == 64 * 64 * 2 * 4
	for t in luts.texels {
		assert !stdmath.is_nan(t) && !stdmath.is_inf(t, 0)
	}
	// Layer 1: BSDF magnitude and Fresnel term are fractions of 1.
	for y in [0.1, 0.5, 0.9] {
		for x in [0.1, 0.5, 0.9] {
			t2 := luts.sample(math.Vec2{f32(x), f32(y)}, 1)
			assert t2.x > 0 && t2.x <= 1.01 && t2.y >= 0 && t2.y <= 1.01
		}
	}
	assert half_to_f32(0x3c00) == 1 && half_to_f32(0xc000) == -2 && half_to_f32(0) == 0
}

// The identity-matrix integral (Bevy's Lambert term) is the form factor:
// the fitted edge integral carries the 1/(2*pi), whatever the view direction.
fn test_ltc_diffuse_is_the_form_factor() {
	n := math.Vec3{0, 0, 1}
	for h in [f32(0.5), 1, 3] {
		l := rect_test_light(1, h)
		corners := rect_light_corners(l)
		for v in [math.Vec3{1, 0, 1}.normalize(), math.Vec3{0, 0.3, 1}.normalize()] {
			diff := ltc_integrate_quad(n, v, math.Vec3{}, math.Vec4{1, 0, 0, 1}, corners)
			expected := rect_test_form_factor(1, h)
			assert stdmath.abs(f64(diff) - expected) < 0.01 * expected, 'h ${h}: ${diff} vs ${expected}'
		}
	}
	// Half below the horizon: the clipped half of a light centred at the
	// receiver's height.
	side := PhysicalLight{
		...rect_test_light(1, 0)
		position:  math.Vec3{0, 3, 0}
		direction: math.Vec3{1, 0, 0}
		up:        math.Vec3{0, 0, 1}
	}
	half := ltc_integrate_quad(n, math.Vec3{1, 0, 1}.normalize(), math.Vec3{}, math.Vec4{1, 0, 0, 1},
		rect_light_corners(side))
	full := ltc_integrate_quad(n, math.Vec3{1, 0, 1}.normalize(), math.Vec3{}, math.Vec4{1, 0, 0, 1},
		rect_light_corners(PhysicalLight{
			...side
			position: math.Vec3{0, 3, 1}
		}))
	assert stdmath.abs(half) > 0 && stdmath.abs(half) < stdmath.abs(full)
}

fn test_rect_light_reference_faces_and_falloff() {
	n := math.Vec3{0, 0, 1}
	v := math.Vec3{1, 0, 1}.normalize()
	white := math.Vec3{1, 1, 1}
	l := rect_test_light(1, 2)
	lit := rect_light_reference(l, math.Vec3{}, n, v, white, 0, 0.5, 0.5)
	assert lit.is_finite() && lit.min_element() > 0
	// The back of the light is dark (Bevy's backface test).
	above := rect_light_reference(l, math.Vec3{0, 0, 4}, n, v, white, 0, 0.5, 0.5)
	assert above == math.Vec3{}
	// Out of range: dark.
	far := rect_light_reference(PhysicalLight{
		...l
		inverse_range_squared: 1.0 / 4.0
	}, math.Vec3{0, 0, -0.5}, n, v, white, 0, 0.5, 0.5)
	assert far == math.Vec3{}
	// A rough black metal has no diffuse term: smaller than white plastic.
	metal := rect_light_reference(l, math.Vec3{}, n, v, math.Vec3{}, 1, 0.5, 0.5)
	assert metal.max_element() < lit.max_element()
	// physical_lighting_reference sums it with the other lights.
	sum := physical_lighting_reference(PhysicalLighting{ lights: [l] }, math.Vec3{}, n, v, white,
		0, 0.5, 0.5)
	assert sum == lit
}

fn test_rect_light_packs_its_record_and_clusters() ! {
	l := PhysicalLight{
		...rect_test_light(0.5, 2)
		position:  math.Vec3{0, 0, -5}
		radiance:  math.Vec3{1, 2, 3}
		up:        math.Vec3{0, 0, 1}
		direction: math.Vec3{1, 0, 0}
		width:     3
		height:    4
	}
	packed := pack_physical_lighting(PhysicalLighting{ lights: [l] })!
	values := packed.texture.data
	got := []f32{len: 16, init: rect_test_f32(values, index)}
	assert got == [f32(0), 0, -5, 3, 1, 0, 0, 0.0001, 1, 2, 3, 0, 0, 1, 3, 4]
	clusters := physical_clusters(camera.Projection{}, math.mat4_identity, [l], light.ClusterDimensions{})!
	assert clusters.local_ids == [0]
	if _ := pack_physical_lighting(PhysicalLighting{
		lights: [PhysicalLight{
			...l
			width: 0
		}]
	})
	{
		assert false
	}
}

fn test_rect_light_extraction_scales_and_spreads_flux() ! {
	mut world := ecs.World.new()
	view := world.spawn_empty()
	rect := world.spawn(light.RectLight{
		color:     color.color_white
		intensity: f32(6 * stdmath.pi)
		width:     1
		height:    1
	})
	world.insert(rect, transform.GlobalTransform{
		affine: math.affine3a_from_scale_rotation_translation(math.Vec3{2, 3, 1}, math.quat_from_xyzw(0, 0, 0, 1),
			math.Vec3{0, 0, -3})
	})!
	data := extract_physical_lighting(mut world, view, camera.Projection{}, math.mat4_identity)!
	assert data.lights.len == 1
	r := data.lights[0]
	assert r.kind == .rect && r.width == 2 && r.height == 3
	assert r.direction == math.Vec3{1, 0, 0} && r.up == math.Vec3{0, 1, 0}
	// 6*pi lumens over a 2 x 3 rectangle: luminance 6*pi / (6 * pi) = 1.
	assert stdmath.abs(r.radiance.x - 1) < 0.000001
	clusters := data.clusters or { panic('expected CPU clusters') }
	assert clusters.local_ids == [0]
}

// AREA_LIGHT_LUTS declares the tables in view 8 (a 2D array, sampled with
// sampler 2). On GL 4.1 a plain material has room for them; one using all
// three extension-image defs does not and fails to compile, which the
// material pipeline turns into a rect-light-free variant.
fn test_area_light_luts_variant_and_gl41_budget() {
	t := gen.table()
	base := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS', true),
		shader.def_bool('VERTEX_UVS_A', true), shader.def_bool('VERTEX_TANGENTS', true),
		shader.def_bool('AREA_LIGHT_LUTS', true)]
	for d in shader.all_dialects() {
		mut defs := base.clone()
		if d == .glsl410 {
			defs << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
		}
		v := t.get('pbr::render::standard_material', d, defs) or { panic('${d}: ${err}') }
		luts := v.views.filter(it.slot == area_light_luts_view_slot)
		assert luts.len == 1 && luts[0].stage == .fragment
		assert v.views.filter(it.kind == .texture && it.stage == .fragment).len == 12
		if d == .glsl410 {
			assert v.pairs.filter(it.stage == .fragment).len <= 16
		}
	}
	mut full := base.clone()
	full << ['PBR_ANISOTROPY_TEXTURE_SUPPORTED', 'PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED',
		'PBR_SPECULAR_TEXTURES_SUPPORTED'].map(shader.def_bool(it, true))
	metal := t.get('pbr::render::standard_material', .metal_macos, full) or { panic(err) }
	assert metal.views.filter(it.kind == .texture && it.stage == .fragment).len == 17
	full << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
	if _ := t.get('pbr::render::standard_material', .glsl410, full) {
		assert false
	}
	// Without rect lights the view key leaves the def out.
	assert area_light_luts_view_key(12345) == mesh_key_none
}
