module post_process

import encoding.binary
import math as stdmath
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.shader
import volery.shaders.gen

// Bevy's defaults (dof/mod.rs, PhysicalCameraParameters).
fn test_depth_of_field_defaults_match_bevy() {
	d := DepthOfField{}
	assert d.mode == .gaussian && d.focal_distance == 10 && d.aperture_f_stops == 1
	assert d.sensor_height == f32(0.01866) && d.max_circle_of_confusion_diameter == 64
	assert stdmath.is_inf(d.max_depth, 1)
	p := camera.PhysicalCameraParameters{
		aperture_f_stops: 2.8
		sensor_height:    0.024
	}
	from := DepthOfField.from_physical_camera(p)
	assert from.aperture_f_stops == f32(2.8) && from.sensor_height == f32(0.024)
	assert from.focal_distance == 10
	// log2(1 * 100 / (1/125 * 100)) = log2(125)
	assert stdmath.abs(camera.PhysicalCameraParameters{}.ev100() - f32(stdmath.log2(125))) < 1e-4
}

fn test_focal_length_and_uniform() {
	fov := f32(stdmath.pi / 4)
	f := calculate_focal_length(0.01866, fov)
	assert stdmath.abs(f - f32(0.5 * 0.01866 / stdmath.tan(stdmath.pi / 8))) < 1e-7
	u := depth_of_field_uniform(DepthOfField{
		focal_distance:   7
		aperture_f_stops: 0.125
	}, fov)
	assert u.len == 32
	assert dof_f32_at(u, 0) == 7 && dof_f32_at(u, 4) == f
	assert stdmath.abs(dof_f32_at(u, 8) - f * f / (0.01866 * 0.125)) < 1e-6
	assert dof_f32_at(u, 12) == 64 && stdmath.is_inf(dof_f32_at(u, 16), 1)
}

fn test_view_fov_only_for_perspective() {
	p := camera.PerspectiveProjection{
		fov: 0.9
	}
	fov := view_vertical_fov(p.get_clip_from_view()) or { panic('perspective') }
	assert stdmath.abs(fov - 0.9) < 1e-5
	o := camera.OrthographicProjection{}
	if _ := view_vertical_fov(o.get_clip_from_view()) {
		assert false, 'orthographic'
	}
	if _ := view_vertical_fov(math.Mat4{}) {
		assert false
	}
}

fn test_extraction_requests_view_depth() {
	mut world := ecs.World.new()
	mut state := DepthOfFieldState{
		component: world.register_component[DepthOfField]()
	}
	e := world.spawn(DepthOfField{ mode: .bokeh })
	extract_depth_of_field(world, mut state)
	assert state.settings[e.to_bits()].mode == .bokeh
	world.remove[DepthOfField](e) or { panic(err) }
	extract_depth_of_field(world, mut state)
	assert state.settings.len == 0
}

// Every pass compiles on every dialect with the 32-byte parameter block;
// the bokeh A pass writes two targets.
fn test_dof_program_compiles_for_every_pass() {
	t := gen.table()
	for d in shader.all_dialects() {
		for pass in ['GAUSSIAN_HORIZONTAL', 'GAUSSIAN_VERTICAL', 'BOKEH_PASS_A', 'BOKEH_PASS_B'] {
			for ms in [false, true] {
				v := t.get('post_process::dof::dof', d, dof_pass_defs(pass, ms)) or {
					panic('${d} ${pass} ms=${ms}: ${err}')
				}
				params := v.uniform_blocks.filter(it.slot == 0)
				assert params.len == 1 && params[0].size == 32
			}
		}
	}
}

fn test_pass_defs() {
	assert dof_pass_defs('BOKEH_PASS_B', true).map(it.name) == ['BOKEH_PASS_B', 'DUAL_INPUT',
		'MULTISAMPLED']
	assert dof_pass_defs('GAUSSIAN_VERTICAL', false).map(it.name) == ['GAUSSIAN_VERTICAL']
}

fn dof_f32_at(buf []u8, offset int) f32 {
	return stdmath.f32_from_bits(binary.little_endian_u32_at(buf, offset))
}
