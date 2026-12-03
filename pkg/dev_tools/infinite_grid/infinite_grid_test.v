module infinite_grid

import math as stdmath
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.render
import volery.pkg.transform

fn close(a f32, b f32) bool {
	return stdmath.abs(a - b) < 1e-5
}

fn test_default_settings_match_bevy() {
	s := InfiniteGridSettings{}
	assert s.fadeout_distance == 100
	assert s.dot_fadeout_strength == 0.25
	assert s.scale == 1
	assert s.major_line_interval == 10
	minor := s.minor_line_color.to_srgba()
	assert close(minor.red, 0.2) && close(minor.green, 0.2) && close(minor.blue, 0.2)
	major := s.major_line_color.to_srgba()
	assert close(major.red, 0.25)
}

fn test_settings_uniform_reciprocals_and_linear_colors() {
	s := InfiniteGridSettings{
		fadeout_distance:     50
		dot_fadeout_strength: 0.5
		scale:                2
		major_line_interval:  4
		minor_line_color:     color.srgba(0.5, 0.5, 0.5, 0.25)
	}
	u := InfiniteGridSettingsUniform.from_settings(&s)
	assert u.scale == 2
	assert close(u.one_over_fadeout_distance, 0.02)
	assert close(u.one_over_dot_fadeout, 2)
	assert close(u.one_over_major_line_interval, 0.25)
	lin := color.srgba(0.5, 0.5, 0.5, 0.25).to_linear()
	assert close(u.minor_line_color.x, lin.red)
	assert close(u.minor_line_color.w, 0.25)
	x := s.x_axis_color.to_linear()
	assert close(u.x_axis_color.x, x.red) && close(u.x_axis_color.z, x.blue)
}

fn test_major_line_interval_zero_is_one() {
	u := InfiniteGridSettingsUniform.from_settings(&InfiniteGridSettings{
		major_line_interval: 0
	})
	assert u.one_over_major_line_interval == 1
}

fn test_settings_uniform_std140_layout() {
	u := InfiniteGridSettingsUniform.from_settings(&InfiniteGridSettings{
		scale: 3
	})
	f := u.floats()
	assert f.len * 4 == 80
	assert f[0] == 3
	// x_axis_color at 16, z_axis_color at 32, minor at 48, major at 64.
	assert f[4] == u.x_axis_color.x && f[7] == 0
	assert f[8] == u.z_axis_color.x && f[11] == 0
	assert f[15] == u.minor_line_color.w
	assert f[19] == u.major_line_color.w
	assert floats_bytes(f).len == 80
}

fn test_grid_uniform_identity() {
	g := transform.GlobalTransform.from(transform.from_xyz(1, 2, 3))
	u := InfiniteGridUniform.from_transform(&g)
	assert u.offset == math.Vec3{1, 2, 3}
	assert close(u.normal.y, 1)
	f := u.floats()
	assert f[0] == 1 && f[5] == 1 && f[10] == 1
	assert f[12] == 1 && f[13] == 2 && f[14] == 3
	assert f[17] == 1
}

fn test_grid_uniform_rotated_plane() {
	// A wall: the grid rotated a quarter turn about X has its normal along Z,
	// and the inverse rotation maps world points back into grid space.
	rot := math.quat_from_rotation_x(f32(stdmath.pi / 2))
	g := transform.GlobalTransform.from(transform.from_rotation(rot))
	u := InfiniteGridUniform.from_transform(&g)
	assert close(u.normal.z, 1) && close(u.normal.y, 0)
	p := rot.mul_vec3(math.Vec3{2, 0, 3})
	m := u.rot_matrix
	local := m.x_axis.mul_scalar(p.x) + m.y_axis.mul_scalar(p.y) + m.z_axis.mul_scalar(p.z)
	assert close(local.x, 2) && close(local.y, 0) && close(local.z, 3)
}

fn test_plane_check() {
	g := transform.GlobalTransform.from(transform.from_xyz(0, 1, 0))
	assert plane_check(&g, math.Vec3{0, 5, 0})
	assert plane_check(&g, math.Vec3{3, -5, 2})
	assert !plane_check(&g, math.Vec3{7, 1, -4})
}

fn test_pipeline_key_round_trip_and_descriptor() {
	k := GridPipelineKey{
		target_format: .rgba16_float
		depth_format:  .depth32_float
		sample_count:  4
	}
	assert GridPipelineKey.unpack(k.pack()) == k
	d := InfiniteGridPipeline{}.specialize(k.pack())!
	assert d.shader_module == shader_module
	assert d.vertex.buffers.len == 0
	assert d.primitive.cull_mode == none
	ds := d.depth_stencil or { panic('no depth state') }
	assert ds.format == .depth32_float
	assert !ds.depth_write_enabled
	assert ds.depth_compare == .greater
	assert d.multisample.count == 4
	frag := d.fragment or { panic('no fragment state') }
	assert frag.targets.len == 1
	assert frag.targets[0].format == render.TextureFormat.rgba16_float
	assert frag.targets[0].blend != none
}

fn test_grid_requires_components_and_visibility_class() {
	mut w := ecs.World.new()
	e := w.spawn(InfiniteGrid{})
	w.flush()
	assert w.get[InfiniteGridSettings](e) != none
	assert w.get[transform.Transform](e) != none
	assert w.get[camera.NoFrustumCulling](e) != none
	assert w.get[camera.Visibility](e) != none
	vc := w.get[camera.VisibilityClass](e) or { panic('no class') }
	assert camera.visibility_class_id[InfiniteGrid]() in vc.ids
}
