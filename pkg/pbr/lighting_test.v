module pbr

import math as stdmath
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.light
import volery.pkg.math
import volery.pkg.transform

fn physical_test_f32(bytes []u8, index int) f32 {
	return unsafe { *(&f32(&bytes[index * 4])) }
}

fn physical_test_point() PhysicalLight {
	return PhysicalLight{
		kind:                  .point
		radiance:              math.Vec3{1, 1, 1}
		inverse_range_squared: 0.01
	}
}

fn test_physical_brdf_normal_incidence_and_ambient() {
	n := math.Vec3{0, 0, 1}
	white := math.Vec3{1, 1, 1}
	// At pr=1,nv=1: a=.015, fab=(.4524,.00005), D=1/pi,
	// Smith=.25, Schlick=f0. Independent closed form for a pure metal.
	metal := lighting_direct_brdf(n, n, n, white, 1, 1, 0.5, n, 0)
	expected := f32(0.25 / (stdmath.pi * 0.45245))
	assert stdmath.abs(metal.x - expected) < 0.000001
	assert metal.x == metal.y && metal.y == metal.z
	// Ambient includes both additive polynomial terms, not Lambert alone.
	ambient := lighting_ambient_brdf(1, white, 1, 1, 0.5)
	assert stdmath.abs(ambient.x - 0.4525) < 0.000001
	back := lighting_direct_brdf(n, n, n.neg(), white, 0, 0.5, 0.5, n, 0)
	assert back == math.Vec3{}
	// The perceptual roughness floor is shared by CPU and GPU functions.
	assert lighting_direct_brdf(n, n, n, white, 0, 0, 0.5, n, 0) ==
		lighting_direct_brdf(n, n, n, white, 0, 0.089, 0.5, n, 0)
	area := lighting_direct_brdf(n, n, n, white, 1, 0.3, 0.5, n.mul_scalar(2), 0.5)
	assert area.is_finite() && area.min_element() >= 0
}

fn test_physical_point_spot_range_and_reference() {
	point := physical_test_point()
	direction, attenuation := physical_light_at(point, math.Vec3{0, 0, -2})
	assert direction == math.Vec3{0, 0, 1}
	assert stdmath.abs(attenuation - 0.24920064) < 0.000001
	_, at_range := physical_light_at(point, math.Vec3{0, 0, -10})
	assert at_range == 0
	cone := light.SpotLight{}.cone()!
	spot := PhysicalLight{
		...point
		kind:        .spot
		direction:   math.Vec3{0, 0, -1}
		spot_scale:  cone.scale
		spot_offset: cone.offset
	}
	_, on_axis := physical_light_at(spot, math.Vec3{0, 0, -2})
	_, behind := physical_light_at(spot, math.Vec3{0, 0, 2})
	assert stdmath.abs(on_axis - attenuation) < 0.000001
	assert behind == 0
	n := math.Vec3{0, 0, 1}
	base := math.Vec3{0.5, 0.25, 0.1}
	unexposed := physical_lighting_reference(PhysicalLighting{ lights: [point] },
		math.Vec3{0, 0, -2}, n, n, base, 0, 0.5, 0.5)
	direct := lighting_direct_brdf(n, n, direction, base, 0, 0.5, 0.5, n.mul_scalar(2), 0)
	assert (unexposed - direct.mul_scalar(attenuation)).length() < 0.000001
}

fn test_physical_texture_empty_and_last_light_mask() ! {
	empty := pack_physical_lighting(PhysicalLighting{})!
	assert empty.texture.width == 1024 && empty.texture.height == 1
	assert empty.texture.format == .rgba32_float
	assert empty.texture.data.len == 16384 && empty.uniform_bytes().len == 64
	for byte in empty.texture.data {
		assert byte == 0
	}
	mut lights := []PhysicalLight{}
	mut ids := []int{}
	for i in 0 .. 256 {
		lights << physical_test_point()
		ids << i
	}
	packed := pack_physical_lighting(PhysicalLighting{
		lights:   lights
		clusters: PhysicalClusters{
			dimensions:  light.ClusterDimensions{1, 1, 1}
			near:        0.1
			far:         10
			perspective: true
			local_ids:   ids
			assignment:  light.ClusterAssignment{ light_indices: [[0, 15, 16, 255]] }
		}
	})!
	assert packed.texture.height == 2 && packed.uniform[3] == 256
	assert physical_test_f32(packed.texture.data, 255 * 16 + 3) == 1
	assert physical_test_f32(packed.texture.data, 255 * 16 + 8) == 1
	// Row1 word0 has bits0/15, word1 bit0, word15 bit15.
	assert physical_test_f32(packed.texture.data, 4096) == 32769
	assert physical_test_f32(packed.texture.data, 4097) == 1
	assert physical_test_f32(packed.texture.data, 4111) == 32768
	assert packed.uniform[7] == 1 && packed.uniform[11] == 1
}

fn test_physical_texture_rejects_invalid_counts_and_indices() {
	if _ := pack_physical_lighting(PhysicalLighting{
		lights: []PhysicalLight{len: 257, init: physical_test_point()}
	}) {
		assert false
	}
	for ids in [[-1], [1]] {
		if _ := pack_physical_lighting(PhysicalLighting{
			lights:   [physical_test_point()]
			clusters: PhysicalClusters{
				dimensions: light.ClusterDimensions{1, 1, 1}
				near:       0.1
				far:        1
				local_ids:  [0]
				assignment: light.ClusterAssignment{ light_indices: [ids] }
			}
		}) {
			assert false
		}
	}
	for mapping in [[-1], [1], [0, 0], []int{}] {
		if _ := pack_physical_lighting(PhysicalLighting{
			lights:   [physical_test_point()]
			clusters: PhysicalClusters{
				dimensions: light.ClusterDimensions{1, 1, 1}
				near:       0.1
				far:        1
				local_ids:  mapping
				assignment: light.ClusterAssignment{ light_indices: [[]int{}] }
			}
		}) {
			assert false
		}
	}
	if _ := pack_physical_lighting(PhysicalLighting{ clusters: PhysicalClusters{} }) {
		assert false, 'default cluster dimensions require a matching assignment'
	}
}

fn test_physical_ecs_extraction_units_layers_ambient_and_clusters() ! {
	mut world := ecs.World.new()
	view := world.spawn_empty()
	world.insert_resource(light.GlobalAmbientLight{ brightness: 9 })
	world.insert(view, light.AmbientLight{ brightness: 3, color: color.color_white })!
	directional := world.spawn(light.DirectionalLight{ illuminance: 7 })
	point := world.spawn(light.PointLight{ intensity: f32(4 * stdmath.pi), range: 2 })
	world.insert(point, transform.GlobalTransform{
		affine: math.affine3a_from_translation(math.Vec3{0, 0, -3})
	})!
	spot := world.spawn(light.SpotLight{ intensity: f32(8 * stdmath.pi), range: 2 })
	world.insert(spot, transform.GlobalTransform{
		affine: math.affine3a_from_translation(math.Vec3{0, 0, -3})
	})!
	hidden := world.spawn(light.DirectionalLight{ illuminance: 999 })
	world.insert(hidden, camera.InheritedVisibility{ visible: false })!
	other_layer := world.spawn(light.DirectionalLight{ illuminance: 888 })
	world.insert(other_layer, camera.RenderLayers.layer(1))!
	data := extract_physical_lighting(mut world, view, camera.Projection{}, math.mat4_identity)!
	assert data.ambient == math.Vec3{3, 3, 3}
	assert data.lights.len == 3
	assert data.lights[0].entity == directional
	assert data.lights[1].entity == point && data.lights[2].entity == spot
	assert data.lights[0].kind == .directional && data.lights[0].radiance.x == 7
	assert data.lights[0].direction == math.Vec3{0, 0, 1}
	assert stdmath.abs(data.lights[1].radiance.x - 1) < 0.000001
	assert stdmath.abs(data.lights[2].radiance.x - 2) < 0.000001
	clusters := data.clusters or { panic('expected CPU clusters') }
	assert clusters.local_ids == [1, 2]
	assert clusters.assignment.light_indices.len == 16 * 9 * 24
	packed := pack_physical_lighting(data)!
	assert packed.uniform[3] == 3
	assert packed.texture.height == 1 + (16 * 9 * 24 * 16 + 4095) / 4096
}
