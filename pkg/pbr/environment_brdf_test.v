module pbr

import volery.pkg.math

fn test_environment_white_furnace_energy_across_roughness_view_and_metallic() {
	white := math.Vec3{1, 1, 1}
	// Includes clamped roughness zero, grazing views, and both mixed endpoints.
	// This is authored energy conservation, not a relaxed screenshot threshold.
	for pr in [f32(0), 0.089, 0.25, 0.5, 0.75, 1] {
		for nv in [f32(0), 0.0001, 0.05, 0.25, 0.5, 0.75, 1] {
			for metallic in [f32(0), 0.1, 0.25, 0.5, 0.75, 0.9, 1] {
				for reflectance in [f32(0), 0.05, 0.5, 1] {
					energy := environment_energy(white, metallic, pr, nv, reflectance)
					total := energy.diffuse + energy.specular
					assert total.is_finite()
					assert total.distance(white) < 0.00001, 'white furnace energy: rough=${pr} nv=${nv} metal=${metallic} reflectance=${reflectance}, total=${total}'
				}
			}
		}
	}
}

fn test_environment_archived_nonwhite_multiscatter_fixture() {
	// Independently evaluated f64 archived equations, not lighting_ambient_brdf.
	energy := environment_energy(math.Vec3{0.2, 0.5, 0.8}, 0.35, 0.6, 0.3, 0.4)
	assert energy.diffuse.distance(math.Vec3{0.1265009346, 0.3275463256, 0.5505290893}) < 0.000001
	assert energy.specular.distance(math.Vec3{0.1134335384, 0.1774165007, 0.2413994630}) < 0.000001
	// Distinct irradiance/radiance prove the weights are not interchangeable.
	combined := energy.diffuse.mul_scalar(20) + energy.specular.mul_scalar(3)
	want := math.Vec3{0.1265009346, 0.3275463256, 0.5505290893}.mul_scalar(20) +
		math.Vec3{0.1134335384, 0.1774165007, 0.2413994630}.mul_scalar(3)
	assert combined.distance(want) < 0.00001
}

fn test_environment_preserves_low_f0_specular_occlusion() {
	energy := environment_energy(math.Vec3{0.2, 0.5, 0.8}, 0, 1, 1, 0.05)
	// spec_occ = 16.5 * 3 * (.16 * .05^2) = .0198, not unity.
	assert energy.diffuse.distance(math.Vec3{0.1999991841, 0.4999977752, 0.7999963663}) < 0.000001
	assert energy.specular.distance(math.Vec3{0.000004573008, 0.000004573008, 0.000004573008}) < 0.000000001
	black := environment_energy(math.Vec3{}, 1, 0.5, 0.5, 0.5)
	assert black.diffuse == math.Vec3{} && black.specular == math.Vec3{}
}

fn test_environment_colored_metal_grazing_fixture_and_clamps() {
	base := math.Vec3{0.2, 0.5, 0.8}
	energy := environment_energy(base, 1, 0.089, 0.0001, 0.5)
	assert energy.diffuse.distance(math.Vec3{0.0096948412, 0.0229069035, 0.0379117367}) < 0.000001
	assert energy.specular.distance(math.Vec3{0.8221403618, 0.8704814761, 0.9188225904}) < 0.000001
	clamped := environment_energy(base, 2, 0, 0, 0.5)
	assert clamped.diffuse == energy.diffuse && clamped.specular == energy.specular
}
