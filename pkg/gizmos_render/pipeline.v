module gizmos_render

import volery.pkg.mesh
import volery.pkg.render

// line_pipeline describes instanced bodies or CPU joint triangles for the
// canonical pass formats and sample count. Both camera cores use reverse Z;
// gizmos test depth but never write depth or occlude later geometry.
pub fn line_pipeline(format render.ViewTargetFormat, joints bool) render.RenderPipelineDescriptor {
	return render.RenderPipelineDescriptor{
		label:         if joints { 'gizmo joints' } else { 'gizmo lines' }
		shader_module: if joints {
			'gizmos_render::joint'
		} else {
			'gizmos_render::line'
		}
		vertex:        render.VertexState{
			buffers: if joints {
				[mesh.VertexBufferLayout{
					array_stride: 32
					attributes:   [
						mesh.VertexAttribute{ format: .float32x4, offset: 0, shader_location: 0 },
						mesh.VertexAttribute{ format: .float32x4, offset: 16, shader_location: 1 },
					]
				}]
			} else {
				[
					mesh.VertexBufferLayout{
						array_stride: 8
						attributes:   [mesh.VertexAttribute{ format: .float32x2, offset: 0, shader_location: 0 }]
					},
					mesh.VertexBufferLayout{
						array_stride: 48
						step_mode:    .instance
						attributes:   [
							mesh.VertexAttribute{ format: .float32x4, offset: 0, shader_location: 1 },
							mesh.VertexAttribute{ format: .float32x4, offset: 16, shader_location: 2 },
							mesh.VertexAttribute{ format: .float32x4, offset: 32, shader_location: 3 },
						]
					},
				]
			}
		}
		depth_stencil: render.DepthStencilState{
			format:        format.depth
			depth_compare: .greater_equal
		}
		multisample:   render.MultisampleState{ count: format.sample_count }
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{
				format: format.color
				blend:  render.BlendState.alpha_blending()
			}]
		}
	}
}
