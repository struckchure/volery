module pbr

import math as stdmath
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.light
import volery.pkg.math
import volery.pkg.transform

fn probe_test_f32(values []f32, i int) f32 {
	return values[i]
}

// Bevy's shader ramp, saturate((1 - 2|p|) / (2 falloff)) per axis, the
// minimum over the axes; no falloff is a sharp box.
fn test_light_probe_weight_matches_bevy() {
	half := math.Vec3{0.5, 0.5, 0.5}
	assert light.light_probe_weight(math.Vec3{}, half) == 1
	assert stdmath.abs(light.light_probe_weight(math.Vec3{0.2, 0, 0}, half) - 0.6) < 0.00001
	assert light.light_probe_weight(math.Vec3{0.375, 0, 0}, half) == 0.25
	assert stdmath.abs(light.light_probe_weight(math.Vec3{0.375, 0.45, 0}, half) - 0.1) < 0.00001
	assert light.light_probe_weight(math.Vec3{0.6, 0, 0}, half) == 0
	assert light.light_probe_weight(math.Vec3{0.25, 0, 0}, math.Vec3{0.25, 0.25, 0.25}) == 1
	assert light.light_probe_weight(math.Vec3{0.49, 0.49, 0.49}, math.Vec3{}) == 1
	assert light.light_probe_weight(math.Vec3{0.51, 0, 0}, math.Vec3{}) == 0
	assert light.ParallaxCorrection{}.half_extents()? == half
	if _ := (light.ParallaxCorrection{
		kind: .none
	}).half_extents()
	{
		assert false
	}
	assert (light.ParallaxCorrection{ kind: .custom, bounds: math.Vec3{1, 2, 3} }).half_extents()? == math.Vec3{1, 2, 3}
}

// Records: light_from_world rows, falloff and intensity, parallax bounds
// and flag, the first layer (12 per map, the view's map first).
fn test_reflection_probe_records() ! {
	world_from_light := math.affine3a_from_translation(math.Vec3{1, 2, 3})
	probes := [
		ReflectionProbeRecord{
			light_from_world: math.mat4_from_affine3a(world_from_light.inverse())
			falloff:          math.Vec3{0.25, 0.5, 0.75}
			intensity:        2000
			parallax:         math.Vec3{0.5, 0.5, 0.5}
		},
		ReflectionProbeRecord{
			light_from_world: math.mat4_identity
			intensity:        1
		},
	]
	row := pack_reflection_probes(probes)!
	assert row.len == 4096
	// Row 0 of light_from_world: (1, 0, 0, -1).
	assert row[0] == 1 && row[3] == -1 && row[7] == -2 && row[11] == -3
	assert row[12] == 0.25 && row[13] == 0.5 && row[14] == 0.75 && row[15] == 2000
	assert row[16] == 0.5 && row[19] == 1
	assert row[20] == 12
	o := reflection_probe_texels * 4
	assert row[o + 19] == 0 // no parallax correction
	assert row[o + 20] == 24
	// At the centre the 0.75 falloff on z caps the weight at 1 / 1.5.
	assert stdmath.abs(reflection_probe_weight_at(probes[0], math.Vec3{1, 2, 3}) - f32(2.0 / 3.0)) < 0.00001
	assert reflection_probe_weight_at(probes[0], math.Vec3{1.6, 2, 3}) == 0
	mut too_many := []ReflectionProbeRecord{len: max_view_reflection_probes + 1, init: ReflectionProbeRecord{
		light_from_world: math.mat4_identity
	}}
	if _ := pack_reflection_probes(too_many) {
		assert false
	}
	// The packed light texture ends with the probe row.
	packed := pack_physical_lighting(PhysicalLighting{
		probes: probes
	})!
	assert packed.texture.height == 2
}

// Extraction: probes need an environment map, are sorted nearest first and
// capped at 8 (Bevy's MAX_VIEW_LIGHT_PROBES); hidden probes are skipped.
fn test_reflection_probe_extraction() ! {
	mut world := ecs.World.new()
	ids := register_physical_lighting_ids(mut world)
	handle := asset.Handle[environment.EnvironmentMap]{}
	for i in 0 .. 10 {
		e := world.spawn(light.LightProbe{})
		world.insert(e, environment.EnvironmentMapLight{
			environment_map: handle
			intensity:       f32(i)
		})!
		world.insert(e, transform.GlobalTransform{
			affine: math.affine3a_from_translation(math.Vec3{f32(10 - i), 0, 0})
		})!
	}
	bare := world.spawn(light.LightProbe{})
	world.insert(bare, transform.GlobalTransform{})!
	hidden := world.spawn(light.LightProbe{})
	world.insert(hidden, environment.EnvironmentMapLight{
		environment_map: handle
	})!
	world.insert(hidden, camera.Visibility.hidden)!
	world.insert(hidden, light.ParallaxCorrection{ kind: .none })!
	probes := snapshot_reflection_probes(world, ids, camera.RenderLayers{}, math.Vec3{})
	assert probes.len == max_view_reflection_probes
	// Nearest first: intensity 9 sits at x = 1.
	assert probes[0].intensity == 9 && probes[7].intensity == 2
	assert probes[0].parallax? == math.Vec3{0.5, 0.5, 0.5}
	assert probes[0].light_from_world.transform_point3(math.Vec3{1, 0, 0}).abs_diff_eq(math.Vec3{},
		0.00001)
}
