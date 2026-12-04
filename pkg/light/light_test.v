module light

import math as stdmath
import volery.pkg.color
import volery.pkg.math

fn test_physical_defaults() {
	p := PointLight{}
	s := SpotLight{}
	d := DirectionalLight{}
	assert p.intensity == 1000000 && s.intensity == p.intensity
	assert p.range == 20 && s.range == 20
	assert p.radius == 0 && s.radius == 0
	assert p.color == color.color_white && d.color == p.color
	assert d.illuminance == 10000
	assert GlobalAmbientLight{}.brightness == 80
	assert AmbientLight{}.brightness == 80
	assert GlobalAmbientLight{}.affects_lightmapped_meshes
	assert !p.shadow_maps_enabled && !s.shadow_maps_enabled && !d.shadow_maps_enabled
	assert !p.contact_shadows_enabled && !p.soft_shadows_enabled
	assert p.shadow_depth_bias == 0.08 && p.shadow_normal_bias == 0.6
	assert s.shadow_depth_bias == 0.02 && s.shadow_normal_bias == 1.8
	assert d.shadow_depth_bias == 0.02 && d.shadow_normal_bias == 1.8
	assert p.shadow_map_near_z == 0.1
	assert s.inner_angle == 0 && s.outer_angle == f32(stdmath.pi / 4)
}

fn test_units_and_spot_cone() {
	assert stdmath.abs(lumens_to_candela(f32(4 * stdmath.pi))! - 1) < 1e-6
	assert lumens_to_candela(0)! == 0
	assert PointLight{}.luminous_intensity()! == SpotLight{}.luminous_intensity()!
	assert SpotLight{ outer_angle: 0.1 }.luminous_intensity()! == SpotLight{}.luminous_intensity()!
	for value in [f32(-1), math.f32_nan, math.f32_infinity] {
		if _ := lumens_to_candela(value) {
			assert false
		}
	}
	s := SpotLight{ inner_angle: 0.2, outer_angle: 0.7 }
	c := s.cone()!
	assert stdmath.abs(stdmath.cos(f64(s.inner_angle)) * c.scale + c.offset - 1) < 1e-6
	assert stdmath.abs(stdmath.cos(f64(s.outer_angle)) * c.scale + c.offset) < 1e-6
	equal := SpotLight{ inner_angle: 0.5, outer_angle: 0.5 }.cone()!
	assert finite(equal.scale) && finite(equal.offset)
	for invalid in [
		SpotLight{ inner_angle: -0.1 },
		SpotLight{ inner_angle: 1, outer_angle: 0.5 },
		SpotLight{ outer_angle: f32(stdmath.pi / 2) },
		SpotLight{ outer_angle: math.f32_nan },
	] {
		if _ := invalid.cone() {
			assert false
		}
	}
}

fn test_influence_spheres_use_range_not_emitter_radius() {
	center := math.vec3a(1, 2, -3)
	p := PointLight{ range: 7, radius: 2 }.cluster_bounds(center)!
	s := SpotLight{ range: 7 }.cluster_bounds(center)!
	assert p.center == center && p.radius == 7
	assert s == p
	if _ := (PointLight{ range: -1 }).cluster_bounds(center) {
		assert false
	}
	if _ := PointLight{}.cluster_bounds(math.vec3a(math.f32_nan, 0, 0)) {
		assert false
	}
}

fn test_rect_light_defaults_and_bounds() {
	r := RectLight{}
	assert r.intensity == 1000000 && r.range == 20
	assert r.width == 1 && r.height == 1 && r.color == color.color_white
	s := r.cluster_bounds(math.Vec3{1, 2, 3}.to_vec3a())!
	assert s.radius == 20 && s.center.x == 1
	if _ := RectLight{
		width: 0
	}.cluster_bounds(math.Vec3A{}) {
		assert false
	}
}
