module render

import volery.internal.sokol_gfx as sg

fn test_fractional_bias_is_preserved_in_native_state_and_cache_key() ! {
	integer := DepthBiasState{ constant: 2 }
	assert integer.effective_constant() == 2
	fractional := DepthBiasState{ constant: 2, constant_f32: f32(0.1) }
	assert fractional.effective_constant() == f32(0.1)
	first := RenderPipelineDescriptor{
		depth_stencil: DepthStencilState{ bias: fractional }
	}
	second := RenderPipelineDescriptor{
		depth_stencil: DepthStencilState{
			bias: DepthBiasState{ constant_f32: f32(0.10000001) }
		}
	}
	assert first.key() != second.key()
	native := first.to_sg(sg.Shader{})!
	assert native.depth.bias == f32(0.1)
	integer_pipeline := RenderPipelineDescriptor{
		depth_stencil: DepthStencilState{ bias: DepthBiasState{ constant: 2 } }
	}
	same_native_state := RenderPipelineDescriptor{
		depth_stencil: DepthStencilState{
			bias: DepthBiasState{ constant: 999, constant_f32: f32(2) }
		}
	}
	assert integer_pipeline.key() == same_native_state.key()
}
