module pbr

import volery.pkg.ecs
import volery.pkg.light
import volery.pkg.math
import volery.pkg.render
import volery.pkg.shader
import volery.shaders.gen

// Bevy's light sizes: a directional light's soft_shadow_size, a point or spot
// light's radius when soft_shadows_enabled.
fn test_pcss_requests_carry_bevys_light_sizes() ! {
	mut world := ecs.World.new()
	ids := register_shadow_ids(mut world)
	view := world.spawn_empty()
	sun := world.spawn(light.DirectionalLight{
		shadow_maps_enabled: true
		soft_shadow_size:    2.5
	})
	hard_sun := world.spawn(light.DirectionalLight{
		shadow_maps_enabled: true
	})
	point := world.spawn(light.PointLight{
		shadow_maps_enabled:  true
		soft_shadows_enabled: true
		radius:               0.75
	})
	hard_spot := world.spawn(light.SpotLight{
		shadow_maps_enabled: true
		radius:              0.5
	})
	physical := [
		PhysicalLight{
			entity: sun
		},
		PhysicalLight{
			entity: hard_sun
		},
		PhysicalLight{
			entity: point
			kind:   .point
		},
		PhysicalLight{
			entity:    hard_spot
			kind:      .spot
			direction: math.Vec3{0, 0, -1}
		},
	]
	requests := snapshot_shadow_requests(world, ids, view, physical)!
	assert requests.map(it.soft_size) == [f32(2.5), 0, 0.75, 0]
	if _ := light.DirectionalLight{}.soft_shadow_size {
		assert false
	}
}

// The light size rides in the layer allocation's w; directional cascades
// also carry their world texel size for the blocker search.
fn test_pcss_plan_packs_light_size_and_cascade_texel_size() ! {
	view := render.ExtractedView{
		clip_from_view:  math.mat4_perspective_infinite_reverse_rh(1, 1.5, 0.1)
		world_from_view: math.mat4_identity
	}
	plan := plan_shadows(&view, [
		ShadowRequest{
			light_index: 3
			direction:   math.Vec3{0, -1, 0}
			soft_size:   2
		},
		ShadowRequest{
			light_index: 4
			kind:        2
			direction:   math.Vec3{0, 0, -1}
			soft_size:   0.5
		},
	])!
	assert plan.uniform.layers[3] == [f32(0), 4, 0, 2]!
	assert plan.uniform.layers[4] == [f32(4), 1, 2, 0.5]!
	for i in 0 .. 4 {
		assert plan.uniform.extra[i][1] > 0
	}
	assert plan.uniform.extra[4][1] == 0 // spot: Bevy's constant in the shader
	if _ := plan_shadows(&view, [ShadowRequest{
		light_index: 0
		soft_size:   -1
	}])
	{
		assert false
	}
}

// PCSS_SAMPLERS_AVAILABLE reads the shadow array as unfilterable with the
// nearest sampler 0 and drops the comparison sampler: no more image units
// than the plain variant, so it fits GL 4.1 even with every extension image.
fn test_pcss_variant_bindings_and_gl41_budget() {
	t := gen.table()
	base := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS', true)]
	for d in shader.all_dialects() {
		mut plain := base.clone()
		if d == .glsl410 {
			plain << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
		}
		mut soft := plain.clone()
		soft << shader.def_bool('PCSS_SAMPLERS_AVAILABLE', true)
		p := t.get('pbr::render::standard_material', d, plain) or { panic('${d}: ${err}') }
		v := t.get('pbr::render::standard_material', d, soft) or { panic('${d}: ${err}') }
		shadow := v.views.filter(it.slot == shadow_view_slot)
		assert shadow.len == 1 && shadow[0].sample_type == .unfilterable_float
		assert !v.samplers.any(it.slot == shadow_sampler_slot)
		assert p.samplers.any(it.slot == shadow_sampler_slot && it.sampler_type == .comparison)
		assert v.pairs.filter(it.stage == .fragment).len == p.pairs.filter(it.stage == .fragment).len
	}
	mut full := base.clone()
	full << ['PBR_ANISOTROPY_TEXTURE_SUPPORTED', 'PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED',
		'PBR_SPECULAR_TEXTURES_SUPPORTED', 'PCSS_SAMPLERS_AVAILABLE'].map(shader.def_bool(it,
		true))
	full << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
	v := t.get('pbr::render::standard_material', .glsl410, full) or { panic(err) }
	assert v.pairs.filter(it.stage == .fragment).len <= 16
	// Without soft shadows the view key leaves the def out.
	assert pcss_view_key(12345) == mesh_key_none
}
