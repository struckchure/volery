module gizmos_render

import volery.pkg.render

fn test_line_and_joint_pipeline_follow_canonical_target() {
	for hdr in [false, true] {
		for samples in [1, 4] {
			format := render.ViewTargetFormat{
				color:        if hdr { .rgba16_float } else { .rgba8_unorm_srgb }
				depth:        .depth32_float
				sample_count: samples
				hdr:          hdr
			}
			for joints in [false, true] {
				d := line_pipeline(format, joints)
				depth := d.depth_stencil or { panic('missing gizmo depth state') }
				fragment := d.fragment or { panic('missing gizmo fragment') }
				assert depth.format == format.depth
				assert depth.depth_compare == .greater_equal
				assert !depth.depth_write_enabled
				assert d.multisample.count == samples
				assert fragment.targets[0].format == format.color
				assert fragment.targets[0].blend != none
				if !joints {
					assert d.vertex.buffers.len == 2
					assert d.vertex.buffers[1].step_mode == .instance
				}
			}
		}
	}
}
