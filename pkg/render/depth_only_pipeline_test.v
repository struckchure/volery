module render

import volery.internal.sokol_gfx as sg

fn test_depth_only_pipeline_has_explicitly_no_color_format() ! {
	for descriptor in [
		RenderPipelineDescriptor{
			depth_stencil: DepthStencilState{ format: .depth32_float }
		},
		RenderPipelineDescriptor{
			depth_stencil: DepthStencilState{ format: .depth32_float }
			fragment:      FragmentState{ targets: []ColorTargetState{} }
		},
	] {
		native := descriptor.to_sg(sg.Shader{})!
		assert native.color_count == 0
		assert native.colors[0].pixel_format == .none
	}
}
