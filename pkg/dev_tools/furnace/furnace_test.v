module furnace

import volery.pkg.camera
import volery.pkg.image

fn test_authored_hdr_maps_and_independent_energy_budget() ! {
	environment_map(false).validate()!
	environment := environment_map(true)
	environment.validate()!
	assert environment.diffuse.len == 4 && environment.specular[3].size == 1
	assert environment.diffuse[0].data[0] == 500
	accept(500, camera.Exposure{})!
	for bad in [f64(0), 250, 480, 520, 1000] {
		if _ := accept(bad, camera.Exposure{}) {
			assert false
		}
	}
	if _ := accept(500, camera.Exposure{ ev100: 0 }) {
		assert false, 'clipped exposure cannot prove energy conservation'
	}
}

fn test_measurement_decodes_display_codes_and_divides_exposure() ! {
	img := image.Image.new_fill(2, 2, [u8(188), 188, 188, 255], .rgba8_unorm)
	mean := mean_radiance(&img, 0, 0, 2, camera.Exposure{})!
	accept(mean, camera.Exposure{})!
	if _ := mean_radiance(&img, 1, 1, 2, camera.Exposure{}) {
		assert false
	}
}
